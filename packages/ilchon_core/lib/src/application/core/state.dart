import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../../domain/offer/offer.dart';
import '../../domain/shared/instant.dart';
import '../facade/ilchon_core.dart';
import '../ports/clock.dart';
import '../ports/entropy.dart';
import '../ports/secure_kv.dart';
import '../storage/records.dart';
import '../storage/stored_key.dart';
import '../storage/unit_of_work.dart';
import 'history.dart';

/// A frozen-format application record, separate from immutable screen values.
typedef Record = Map<String, Object?>;

/// How long the channel refuses untagged remote moves and requests.
const channelPinMs = 604800000;

/// Mutable transaction workspace; committed values are replaced only after an atomic store write.
final class CoreState {
  /// Creates an empty workspace with injected time and entropy.
  CoreState(this.clock, this.entropy);

  /// The sole source of wall time and scheduled callbacks.
  final Clock clock;

  /// The sole source of unpredictable identifiers and mnemonic entropy.
  final Entropy entropy;

  /// The currently authenticated encrypted store handle.
  SecureKv? kv;

  /// A timed-out write has made further writes unsafe until restart.
  bool stopped = false;

  /// The last successfully committed record set.
  Map<String, Object?> data = {};

  /// Rooms whose pending keys must be read from the transport after storage damage.
  final damagedOutboxRooms = <String>{};
  final _repairedKeys = <String>{};

  /// Called after committed state becomes visible to queries.
  void Function() changed = () {};

  /// Current Unix milliseconds from the injected clock.
  int get now => clock.now().epochMs;

  /// The installed public key, or an empty value before installation.
  String get me => record('id:record')?['pubkey'] as String? ?? '';

  /// Allocates a fresh lowercase 128-bit identifier.
  String id() => entropy.bytes(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// Reads an object-shaped committed record.
  Record? record(String key) => data[key] as Record?;

  /// Whether the peer is currently a live contact.
  bool live(String peer) => data.containsKey('rel:c:$peer');

  /// The peer channel currently bound by the application.
  String? room(String peer) => record('ch:$peer')?['room'] as String?;

  /// The persisted local history for one peer.
  List<Record> history(String peer) => (data['tr:room:$peer'] as List<Object?>? ?? []).cast<Record>();

  /// Public keys of currently live contacts.
  Iterable<String> get peers => data.keys.where((k) => k.startsWith('rel:c:')).map((k) => k.substring(6));

  /// Creates an isolated staging copy for an atomic transaction.
  Map<String, Object?> copy() => (jsonDecode(jsonEncode(data)) as Map<String, dynamic>).cast<String, Object?>();

  /// Reads frozen-format records with their configured damage policies.
  Future<void> load() async {
    final loaded = <String, Object?>{};
    final damagedOfferOutputs = <String>{};
    final damagedAudience = <String>[];
    var damagedSequence = false;
    final loadedAt = now;
    damagedOutboxRooms.clear();
    _repairedKeys.clear();
    for (final key in await kv!.keys()) {
      final kind = StoredKey.of(key);
      if (kind == null || key.startsWith('meta:')) continue;
      try {
        final bytes = await kv!.get(key);
        if (bytes != null) loaded[key] = decodeRecord(key, bytes);
      } on StorageException catch (error) {
        if (error.failure != StorageFailure.damaged || kind.onDamage == DamagePolicy.bootError) rethrow;
        if (kind == StoredKey.offerExcluded) loaded[key] = true;
        if (kind == StoredKey.offerSeq) damagedSequence = true;
        if (kind == StoredKey.offerOut) damagedOfferOutputs.add(key);
        if (kind == StoredKey.offerAudience) damagedAudience.add(key);
        if (kind == StoredKey.outboxPending) damagedOutboxRooms.add(key.substring(11));
        if (kind == StoredKey.channel) {
          loaded[key] = {
            'moves': [loadedAt, loadedAt],
            'answered': [loadedAt, loadedAt],
            'pinnedUntil': loadedAt + channelPinMs,
          };
          _repairedKeys.add(key);
        }
      }
    }
    if (damagedSequence) {
      var number = now;
      for (final entry in loaded.entries) {
        final field = switch (StoredKey.of(entry.key)) {
          StoredKey.offerOut => 'lastN',
          StoredKey.offerAudience => 'handedN',
          _ => null,
        };
        if (field == null) continue;
        final record = entry.value! as Record;
        number = math.max(number, (record[field] as num?)?.toInt() ?? 0);
      }
      loaded['of:seq'] = number;
    }
    for (final key in damagedOfferOutputs) {
      final room = (loaded['ch:${key.substring(7)}'] as Record?)?['room'];
      if (room != null) loaded[key] = {'room': room, 'lastN': loaded['of:seq'] ?? 0};
    }
    for (final key in damagedAudience) {
      final parts = key.split(':');
      final id = parts[2], peer = parts[3];
      final room = (loaded['ch:$peer'] as Record?)?['room'];
      final output = loaded['of:out:$peer'] as Record?;
      final handed = room != null && output?['room'] == room && output?['lastId'] == id;
      loaded[key] = {'state': 'revoked', if (handed) 'room': room, if (handed) 'handedN': output!['lastN']};
      loaded['of:ex:$peer'] = true;
      _repairedKeys.addAll([key, 'of:ex:$peer']);
    }
    data = loaded;
    if (record('id:record') == null) throw const StorageException(StorageFailure.damaged);
  }

  /// Writes a staged transaction atomically before changing observable state.
  Future<void> commit(Map<String, Object?> next) async {
    if (stopped) throw const StorageException(StorageFailure.unavailable);
    for (final key in next.keys.where((k) => k.startsWith('tr:room:')).toList()) {
      next[key] = capHistory(next, key.substring(8), (next[key]! as List<Object?>).cast<Record>());
    }
    final batch = StorageBatch();
    for (final key in data.keys) {
      if (!next.containsKey(key)) batch.delete(key);
    }
    for (final e in next.entries) {
      if (_repairedKeys.contains(e.key) || !data.containsKey(e.key) || jsonEncode(data[e.key]) != jsonEncode(e.value)) {
        batch.add(Put(e.key, encodeRecord(e.key, e.value)));
      }
    }
    final ops = batch.toOps();
    if (ops.isNotEmpty) {
      final complete = Completer<void>();
      final timer = clock.after(const Duration(seconds: 10), () {
        stopped = true;
        changed();
        if (!complete.isCompleted) complete.completeError(const StorageException(StorageFailure.unavailable));
      });
      unawaited(
        kv!
            .write(ops)
            .then(
              (_) {
                if (!complete.isCompleted) complete.complete();
              },
              onError: (Object error, StackTrace stack) {
                if (!complete.isCompleted) complete.completeError(error, stack);
              },
            ),
      );
      try {
        await complete.future;
      } finally {
        timer.cancel();
      }
    }
    _repairedKeys.clear();
    data = next;
    changed();
  }

  /// Creates the common fields of a local room record.
  Record line(String peer, String kind, {bool mine = true, int? at}) => {
    'id': id(),
    'contactId': peer,
    'mine': mine,
    'at': at ?? now,
    'kind': kind,
  };
}

/// A current immutable snapshot followed by future committed snapshots.
final class CoreView<T> implements ViewStream<T> {
  /// Creates a query with an initial snapshot and no replay on subscription.
  CoreView(this._value);
  T _value;
  final _controller = StreamController<T>.broadcast(sync: true);
  @override
  T get current => _value;
  @override
  Stream<T> get changes => _controller.stream;

  /// Replaces the current snapshot and synchronously publishes its change.
  void set(T value) {
    if (jsonEncode(_screenValue(_value)) == jsonEncode(_screenValue(value))) return;
    _value = value;
    if (!_controller.isClosed) _controller.add(value);
  }

  /// Stops future notifications while retaining the final current value.
  Future<void> close() => _controller.close();
}

/// Additional failures for identity and lifecycle commands absent from the release facade.
enum CoreFailure {
  /// The profile is not open.
  notReady,

  /// The command is not permitted in this lifecycle state.
  notAllowed,

  /// The mnemonic has invalid words or checksum.
  badWords,

  /// No list server answered the recovery lookup.
  network,

  /// The recovered list could not be decoded.
  corrupt,

  /// A newer contact-list format must not be overwritten.
  newerVersion,

  /// The atomic profile write failed.
  notSaved,

  /// No explicit valid offer selection supports the trade.
  noTradeBasis,
}

/// The profile lifecycle exposed by the concrete core.
enum CoreBoot {
  /// No identity has been installed.
  setup,

  /// The existing vault needs authentication.
  locked,

  /// Restoring state and starting transport.
  starting,

  /// Commands may operate on the open profile.
  ready,

  /// Startup or storage failed; the existing vault is retained.
  error,
}

/// Reads an already validated stored millisecond value.
Instant instant(Object? value) => Instant((value! as num).toInt());

Object? _screenValue(Object? value) => switch (value) {
  null || String() || num() || bool() => value,
  Enum() => [value.runtimeType.toString(), value.name],
  MeView() => [value.pubkey.hex, value.npub],
  ContactView() => [value.peer.hex, value.name, value.since.epochMs, value.restored, value.channel.name],
  OfferNotice() => [
    value.id,
    value.n,
    value.side.name,
    value.unit.name,
    value.currency.code,
    value.amount.minor,
    value.feePct,
    value.createdAt,
    value.methods.map((m) => m.name).toList()..sort(),
  ],
  MyOfferView() => [_screenValue(value.offer), value.postedAt.epochMs],
  ContactOfferView() => [value.peer.hex, _screenValue(value.offer), value.receivedAt.epochMs],
  OfferSent() => ['offerSent'],
  OfferSending() => ['offerSending', value.pendingRooms],
  ConnectIdle() => ['idle'],
  ConnectShowing() => ['showing', value.payload, value.expiresAt.epochMs, value.scanned],
  ConnectLinking() => ['linking', value.waitingPeer],
  ConnectDone() => ['done', _screenValue(value.contact)],
  ConnectAlready() => ['already', _screenValue(value.contact)],
  ConnectFailed() => ['failed', value.reason.name],
  ChatLine() => [value.id, value.at.epochMs, value.mine, value.text, value.delivery?.name],
  DoneLine() => [
    value.id,
    value.at.epochMs,
    value.mine,
    value.amount.minor,
    value.unit.name,
    value.currency.code,
    value.isForCurrentTrade,
  ],
  TradeView() => [
    _screenValue(value.peer),
    _screenValue(value.entries),
    _screenValue(value.myOffer),
    _screenValue(value.theirOffer),
    if (value.basis case final basis?) [_screenValue(basis.offer), basis.mySide.name, basis.paymentAvailable],
    if (value.paymentCard case final card?) [card.lineId, card.part],
  ],
  Map() => [
    for (final e in value.entries) [_screenValue(e.key), _screenValue(e.value)],
  ],
  Iterable() => [for (final item in value) _screenValue(item)],
  _ => [value.runtimeType.toString(), identityHashCode(value)],
};
