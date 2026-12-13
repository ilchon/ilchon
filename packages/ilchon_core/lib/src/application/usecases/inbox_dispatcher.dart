import 'dart:async';
import 'dart:convert';

import '../../domain/offer/offer.dart';
import '../../domain/shared/ids.dart';
import '../../domain/wire/wire.dart';
import '../ports/clock.dart';
import '../ports/messaging_network.dart';
import '../ports/result.dart';
import '../ports/secure_kv.dart';
import '../storage/typed_store.dart';
import '../storage/unit_of_work.dart';
import 'events.dart';

/// Processes inbound messages in arrival order and persists their outcomes before acknowledging delivery.
final class InboxDispatcher {
  /// Creates a dispatcher retaining up to [maxSeenIds] handled delivery IDs.
  InboxDispatcher({required this._store, required this._network, required this._clock, int maxSeenIds = 512})
    : _maxSeenIds = RangeError.checkNotNegative(maxSeenIds, 'maxSeenIds');

  final TypedStore _store;
  final MessagingNetwork _network;
  final Clock _clock;
  final int _maxSeenIds;
  final _events = StreamController<CoreEvent>.broadcast();
  Future<void> _tail = Future<void>.value();
  Future<void>? _closing;
  bool _started = false;

  /// Outcomes emitted after processing, including storage errors that require redelivery.
  Stream<CoreEvent> get events => _events.stream;

  /// Attaches the inbound consumer once.
  void start() {
    if (_started || _closing != null) return;
    _network.attachInbox(handleInbound);
    _started = true;
  }

  /// Queues one delivery. A storage failure completes with [StorageException] so it can be redelivered.
  Future<void> handleInbound(InboundMessage message) {
    if (_closing != null) return Future<void>.error(StateError('InboxDispatcher is disposed'));
    final result = _tail.then((_) => _dispatch(message));
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Drains accepted deliveries and closes the event stream.
  Future<void> dispose() => _closing ??= _tail.then((_) async {
    await _events.close();
  });

  Future<void> _dispatch(InboundMessage message) async {
    final result = await _store.runBatch<CoreEvent>((batch) async {
      final seen = switch (await _store.readSeenInbox()) {
        Ok(:final value) => value,
        Err(:final error) => throw StorageException(error),
      };
      if (seen.contains(message.messageId)) return _ignored(message, InboundIgnoreReason.duplicate);

      final nextSeen = [...seen, message.messageId];
      if (nextSeen.length > _maxSeenIds) nextSeen.removeRange(0, nextSeen.length - _maxSeenIds);
      batch.add(_store.putSeenInboxOp(nextSeen));

      return switch (decodeWire(message.content)) {
        null => _ignored(message, InboundIgnoreReason.malformed),
        OfferMsg() || Withdraw() => await _applyNotice(message, batch),
        _ => _ignored(message, InboundIgnoreReason.unsupportedWire),
      };
    });

    switch (result) {
      case Ok(:final value):
        _events.add(value);
      case Err(:final error):
        _events.add(
          error == StorageFailure.reloadRequired
              ? const StorageReloadRequiredEvent()
              : _ignored(message, InboundIgnoreReason.storageError),
        );
        throw StorageException(error);
    }
  }

  Future<CoreEvent> _applyNotice(InboundMessage message, StorageBatch batch) async {
    // The wire decoder has already established that the content is a JSON object.
    final notice = parseOfferNotice(jsonDecode(message.content) as Map<String, Object?>);
    final sender = message.sender.hex;
    if (notice == null || !isHex64(sender)) return _ignored(message, InboundIgnoreReason.invalidDomain);

    final room = message.room.value;
    final stored = await _store.readContactOffer(sender);
    final arrived = ArrivedNotice(room: room, receivedAt: _clock.now(), notice: notice);
    final next = contactOfferForRoom(stored, room).apply(arrived);
    batch.add(_store.putContactOfferOp(sender, next));
    return OfferBoardChanged(room: message.room, sender: message.sender, offerNumber: next.seenN);
  }
}

InboundMessageIgnored _ignored(InboundMessage message, InboundIgnoreReason reason) =>
    InboundMessageIgnored(room: message.room, messageId: message.messageId, reason: reason);
