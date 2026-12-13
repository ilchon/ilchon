@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _at = 1700000000000;
const _id = '0123456789abcdef0123456789abcdef';
const _room = RoomId('a1');
final _sender = PeerId('a' * 64);

String _offer({int n = 1, int amountMinor = 150000}) => jsonEncode({
  't': 'offer',
  'id': _id,
  'n': n,
  'side': 'sell',
  'currency': 'KRW',
  'amountMinor': amountMinor,
  'feePct': 1.5,
  'methods': ['lightning'],
  'createdAt': _at,
});

String _withdraw(int n) => jsonEncode({'t': 'withdraw', 'id': _id, 'n': n});

InboundMessage _inbound(String messageId, String content) =>
    InboundMessage(room: _room, sender: _sender, content: content, claimedAtS: 0, messageId: messageId, seq: 0);

OfferBoardChanged _changed(int n) => OfferBoardChanged(room: _room, sender: _sender, offerNumber: n);

InboundMessageIgnored _ignored(String id, InboundIgnoreReason reason) =>
    InboundMessageIgnored(room: _room, messageId: id, reason: reason);

Matcher _seen(List<String> ids) => isA<Ok<List<String>, StorageFailure>>().having((ok) => ok.value, 'value', ids);

void main() {
  late MemorySecureKv kv;
  late TypedStore store;
  late MemoryMessagingNetwork network;
  late InboxDispatcher dispatcher;
  late VirtualClock clock;

  setUp(() async {
    kv = MemorySecureKv();
    store = TypedStore(kv);
    clock = VirtualClock(const Instant(_at));
    network = MemoryRelay(clock).endpoint(PeerId('b' * 64));
    expect(await network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    dispatcher = InboxDispatcher(store: store, network: network, clock: clock, maxSeenIds: 2);
  });

  tearDown(() async {
    await dispatcher.dispose();
    await network.close();
  });

  test('offers and withdrawals persist alongside their IDs before emitting changes', () async {
    final events = expectLater(dispatcher.events, emitsInOrder([_changed(1), _changed(2), emitsDone]));
    dispatcher.start();
    dispatcher.start();
    await network.deliverVerified(_inbound('posted', _offer()));
    final shown = await store.readContactOffer(_sender.hex) as ShownOffer;
    expect(shown.receivedAt, const Instant(_at));
    expect(await store.readSeenInbox(), _seen(['posted']));

    await network.deliverVerified(_inbound('withdrawn', _withdraw(2)));
    expect(
      await store.readContactOffer(_sender.hex),
      GoneOffer(room: _room.value, seenN: 2, id: _id, lastNotice: shown.notice),
    );
    expect(await store.readSeenInbox(), _seen(['posted', 'withdrawn']));
    expect(kv.writeLog, [
      ['in:seen', 'of:in:${_sender.hex}'],
      ['in:seen', 'of:in:${_sender.hex}'],
    ]);
    await dispatcher.dispose();
    await events;
  });

  test('overlapping deliveries deduplicate and preserve write order', () async {
    final events = expectLater(
      dispatcher.events,
      emitsInOrder([_changed(1), _changed(2), _ignored('posted', InboundIgnoreReason.duplicate), emitsDone]),
    );
    await Future.wait([
      dispatcher.handleInbound(_inbound('posted', _offer())),
      dispatcher.handleInbound(_inbound('withdrawn', _withdraw(2))),
      dispatcher.handleInbound(_inbound('posted', _offer(n: 3))),
    ]);

    expect(await store.readSeenInbox(), _seen(['posted', 'withdrawn']));
    expect(await store.readContactOffer(_sender.hex), isA<GoneOffer>());
    expect(kv.writeLog, hasLength(2));
    await dispatcher.dispose();
    await events;
  });

  test('poison messages are recorded once and bounded history evicts the oldest ID', () async {
    final events = expectLater(
      dispatcher.events,
      emitsInOrder([
        _ignored('broken', InboundIgnoreReason.malformed),
        _ignored('broken', InboundIgnoreReason.duplicate),
        _ignored('invalid', InboundIgnoreReason.invalidDomain),
        _ignored('unknown', InboundIgnoreReason.unsupportedWire),
        _changed(1),
        emitsDone,
      ]),
    );
    await dispatcher.handleInbound(_inbound('broken', 'invalid JSON'));
    await dispatcher.handleInbound(_inbound('broken', _offer()));
    await dispatcher.handleInbound(_inbound('invalid', _offer(amountMinor: 0)));
    await dispatcher.handleInbound(_inbound('unknown', '{"t":"unhandled"}'));
    expect(await store.readSeenInbox(), _seen(['invalid', 'unknown']));
    expect(await store.readContactOffer(_sender.hex), isNull);

    await dispatcher.handleInbound(_inbound('broken', _offer()));
    expect(await store.readSeenInbox(), _seen(['unknown', 'broken']));
    expect(kv.writeLog.take(3), [
      ['in:seen'],
      ['in:seen'],
      ['in:seen'],
    ]);
    await dispatcher.dispose();
    await events;
  });

  test('a failed transaction rejects delivery and leaves no writes for the retry to skip', () async {
    final events = expectLater(
      dispatcher.events,
      emitsInOrder([const StorageReloadRequiredEvent(), _changed(1), emitsDone]),
    );
    dispatcher.start();
    final message = _inbound('posted', _offer());
    kv.failNextWrite(afterOps: 1, failure: StorageFailure.reloadRequired);
    await expectLater(
      network.deliverVerified(message),
      throwsA(isA<StorageException>().having((error) => error.failure, 'failure', StorageFailure.reloadRequired)),
    );
    expect(kv.writeLog, isEmpty);
    expect(await store.readSeenInbox(), _seen([]));
    expect(await store.readContactOffer(_sender.hex), isNull);

    await network.deliverVerified(message);
    expect(await store.readSeenInbox(), _seen(['posted']));
    await dispatcher.dispose();
    await events;
  });

  test('a damaged seen record defaults to empty and is repaired by the next delivery', () async {
    kv.damage('in:seen');
    final events = expectLater(dispatcher.events, emits(_changed(1)));
    await dispatcher.handleInbound(_inbound('posted', _offer()));
    expect(await store.readSeenInbox(), _seen(['posted']));
    await events;
  });

  for (final failure in [StorageFailure.reloadRequired, StorageFailure.unavailable]) {
    test('a seen-ID read failure reports ${failure.code} without acknowledging delivery', () async {
      await dispatcher.dispose();
      dispatcher = InboxDispatcher(store: TypedStore(_ReadFailureKv(kv, failure)), network: network, clock: clock);
      final expected = failure == StorageFailure.reloadRequired
          ? const StorageReloadRequiredEvent()
          : _ignored('posted', InboundIgnoreReason.storageError);
      final events = expectLater(dispatcher.events, emitsInOrder([expected, emitsDone]));

      await expectLater(
        dispatcher.handleInbound(_inbound('posted', _offer())),
        throwsA(isA<StorageException>().having((error) => error.failure, 'failure', failure)),
      );
      expect(kv.writeLog, isEmpty);
      await dispatcher.dispose();
      await events;
    });
  }
}

final class _ReadFailureKv implements SecureKv {
  const _ReadFailureKv(this._kv, this._failure);

  final MemorySecureKv _kv;
  final StorageFailure _failure;

  @override
  Future<Uint8List?> get(String key) async {
    if (key == 'in:seen') throw StorageException(_failure);
    return _kv.get(key);
  }

  @override
  Future<List<String>> keys({String prefix = ''}) => _kv.keys(prefix: prefix);

  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) => _kv.write(ops, expect: expect);
}
