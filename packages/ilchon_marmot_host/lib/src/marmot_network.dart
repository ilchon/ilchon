import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'boundary.dart' hide RoomId;
import 'host_ports.dart';

JsonMap _copy(JsonMap m) => jsonDecode(jsonEncode(m)) as JsonMap;
Uint8List _encode(JsonMap m) => Uint8List.fromList(utf8.encode(jsonEncode(m)));
JsonMap _decode(Uint8List bytes) => jsonDecode(utf8.decode(bytes)) as JsonMap;
List<JsonMap> _maps(Object? v) => (v as List? ?? const []).cast<JsonMap>();

const _localTestRelays = String.fromEnvironment('ILCHON_TEST_RELAYS') != '';

String? _testMessageType(String content) {
  try {
    final type = (jsonDecode(content) as JsonMap)['t'];
    return const {'hello', 'reads', 'offer', 'withdraw', 'chat', 'done', 'push'}.contains(type) ? type as String : null;
  } on Object {
    return null;
  }
}

const _retryLimit = 8;
// A shift at this width evaluates to zero under dart2js.
const _maxDurationMs = 0x4000000000000;
// Browsers use a signed 32-bit millisecond delay for setTimeout.
const _maxWakeDelayMs = 0x7fffffff;
const _queuedIntentWakeMs = 400;
const _retainedCommitRecheck = Duration(hours: 1);
int _retryDelayMs(int tries) => (1000 * (1 << (tries - 1))).clamp(1000, 120000);
const _terminalInputCodes = {'bad_input', 'duplicate', 'kp_gone', 'kp_expired', 'kp_incompatible', 'not_supported'};

int? _stallRefetchAt(JsonMap stall) {
  if ((stall['refetches']! as int) >= 3) return null;
  final first = (stall['count']! as int) >= 8 ? 0 : (stall['first_ms']! as int) + 60000;
  final last = stall['last_refetch_ms'] as int?;
  final cooldown = last == null ? 0 : last + 3600000;
  return first > cooldown ? first : cooldown;
}

bool _awaitsFirstAcceptance(JsonMap obligation) =>
    {'commit', 'app', 'proposal'}.contains(obligation['kind']) &&
    !_maps(obligation['targets']).any((target) => target['status'] == 'accepted');

final class _FacadeFailure implements Exception {
  const _FacadeFailure(this.code);
  final String code;
}

final class _RetryWelcomeJoin implements Exception {
  const _RetryWelcomeJoin();
}

final class _Pending {
  _Pending(this.obligation, this.index, this.relay, this.event, this.timer);
  final String obligation;
  final int index;
  final String relay;
  final String event;
  final Cancelable timer;
}

typedef _RelaySubscriptionId = ({String relay, String name});

final class _Subscription {
  _Subscription(this.room, this.since, {this.until});
  final String room;
  final int since;
  final int? until;
  final events = <String, NostrEvent>{};
  bool eose = false;
  bool caughtUp = false;
  bool blocked = false;
}

String _canonicalRelay(String url) {
  final uri = Uri.parse(url).normalizePath();
  final path = uri.path == '/' ? '' : uri.path;
  return uri.replace(scheme: uri.scheme.toLowerCase(), host: uri.host.toLowerCase(), path: path).toString();
}

/// Durable host orchestration. The shell supplies an already-held profile lock,
/// gzip, a socket pool and identity operations; this class owns no browser APIs.
final class MarmotNetwork implements MessagingNetwork, PublishedOutbox {
  /// [resetChannelsOnStart] simulates existing room loss once for a local test build.
  MarmotNetwork({
    required this.factory,
    required this.relays,
    required this.store,
    required this.clock,
    required this.entropy,
    required this.identity,
    required this.codec,
    required this.digest,
    required this.profileLock,
    required this.lifecycle,
    required List<String> writeRelays,
    required List<String> lookupRelays,
    this.pageLimit = 500,
    this.observer,
    this.verifyEvent,
    bool resetChannelsOnStart = false,
  }) : writeRelays = List.unmodifiable(writeRelays),
       lookupRelays = List.unmodifiable(lookupRelays),
       _resetChannelsPending = resetChannelsOnStart {
    Hex32(identity.pubkey);
    for (final r in [...writeRelays, ...lookupRelays]) {
      RelayUrl(r);
    }
  }
  final FacadeFactory factory;
  final RelayPool relays;
  final SecureKv store;
  final Clock clock;
  final Entropy entropy;
  final HostIdentity identity;
  final StateCodec codec;
  final HostDigest digest;
  final ProfileLock profileLock;
  final HostLifecycle lifecycle;
  bool _resetChannelsPending;
  final List<String> writeRelays;
  final List<String> lookupRelays;
  late final Map<String, String> _allowedWriteByCanonical = {
    for (final relay in writeRelays) _canonicalRelay(relay): relay,
  };
  late final Map<String, String> _allowedAllByCanonical = {
    for (final relay in [...writeRelays, ...lookupRelays]) _canonicalRelay(relay): relay,
  };
  final int pageLimit;
  final HostObserver? observer;
  final EventVerifier? verifyEvent;

  FacadeEngine? _engine;
  Future<void> _tail = Future<void>.value();
  bool _running = false;
  bool _stopping = false;
  bool _reloadRequired = false;
  int _generation = 0;
  Uint8List? _snapshot;
  Uint8List? _pendingPrevious;
  Uint8List? _token;
  JsonMap _meta = _emptyMeta();
  Map<String, JsonMap> _rows = {};
  List<JsonMap> _rooms = [];
  List<RoomEntry> _committedRooms = const [];
  Set<String> _quarantined = {};
  List<JsonMap> _obligations = [];
  final _pending = <String, _Pending>{};
  final _retryAfter = <String, int>{};
  final _due = <String, int>{};
  final _retainedCommitRecheckAt = <String, int>{};
  bool _retainedCommitQueryRunning = false;
  bool? _supportsRetainedCommits;
  final _subscriptions = <_RelaySubscriptionId, _Subscription>{};
  final _subscriptionFailures = <String, Set<String>>{};
  final _subscriptionRetryAt = <String, int>{};
  final _blockedSubscriptions = <String>{};
  final _healthCache = <String, RoomHealth>{};
  final _stuckSent = <String>{};
  final _pageCatchup = <String, int>{};
  // RoomOpTicket has no serializable identity. The same live ticket can be
  // replayed against a reopened host, using the operation saved with the room.
  static final _roomOpIds = Expando<String>();
  final _openingRooms = <RoomOpTicket, Future<Result<RoomId, NetFailure>>>{};
  final _reinviting = <(int, String)>{};
  Cancelable? _wakeTimer;
  int? _wakeAt;
  bool _wakeQueued = false;
  Cancelable? _storageRetry;
  int _storageFailures = 0;
  int _committedSteps = 0;
  int _dbBytes = 0;
  bool _exportOwed = false;
  StreamSubscription<RelaySignal>? _relaySub;
  final _pendingSignals = <RelaySignal>[];
  bool _drainingSignals = false;
  StreamSubscription<LifecycleSignal>? _lifeSub;
  Future<void> Function(InboundMessage)? _consumer;
  bool _delivering = false;
  bool _deliveryFailed = false;
  int _subscriptionSerial = 0;
  int _snapshotBytes = 0;
  final _statusChanges = StreamController<NetworkStatus>.broadcast(sync: true);
  final _healthChanges = StreamController<RoomId>.broadcast(sync: true);
  final _inviteChanges = StreamController<void>.broadcast(sync: true);
  final _invites = StreamController<RoomInvite>.broadcast(sync: true);
  final _sendUpdates = StreamController<SendUpdate>.broadcast(sync: true);
  NetworkStatus _status = NetworkStatus(myOpen: 0, roomOpen: {});
  InviteRef? _inviteRef;

  static JsonMap _emptyMeta() => {
    'revision': 0,
    'effect_seq': 0,
    'catchup': <String, Object?>{},
    'epoch_since': <String, Object?>{},
    'sub_since': <String, Object?>{},
    'relay_gap_since': <String, Object?>{},
    'refetch': <String, Object?>{},
    'stall': <String, Object?>{},
    'unreadable': <Object?>[],
    'self_update_owed': <Object?>[],
    'accepted_welcome': <String, Object?>{},
    'forgotten_groups': <Object?>[],
    'opened_rooms': <String, Object?>{},
    'own_epoch': <String, Object?>{},
    'own_stable_since': <String, Object?>{},
    'handled_reinvites': <Object?>[],
    'reinvite_failed': <Object?>[],
  };
  int get _now => clock.now().epochMs;
  JsonMap _map(String key) => _meta[key]! as JsonMap;
  Iterable<MapEntry<String, JsonMap>> _of(String prefix) =>
      _rows.entries.where((e) => e.key.startsWith('mdk/$prefix/'));
  String _targetKey(String id, int i) => '$id:$i';

  /// Waits for already queued work without advancing the injected clock.
  Future<void> get idle => _tail;

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final task = _tail.then((_) => action());
    _tail = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  void _background(Future<void> Function() action) => unawaited(_backgroundStep(action));

  Future<void> _backgroundStep(Future<void> Function() action) => _enqueue(() async {
    if (!_running || _stopping) return;
    // A failed transactional step can already have reopened the saved state.
    final originalEngine = _engine;
    try {
      await action();
    } on StorageException {
      if (identical(_engine, originalEngine)) await _recover();
    } on _FacadeFailure catch (e) {
      if (identical(_engine, originalEngine) && (e.code == 'internal' || e.code == 'closed')) await _recover();
    } on Object {
      _running = false;
      await relays.close();
      await _disposeEngine();
    }
  });

  Future<Object?> _call(String method, [JsonMap input = const {}]) async {
    final engine = _engine;
    if (engine == null) throw const _FacadeFailure('closed');
    FacadeBoundary.validateInput(method, input);
    final encoded = jsonEncode(input);
    final output = FacadeBoundary.parseOutput(method, await engine.call(method, encoded));
    if (!output.ok) {
      // A facade call can mutate persisted engine state before returning an error without bumping revision.
      _exportOwed = true;
      if (output.code == 'not_ready') _diagnose(HostDiagnostic.facadeNotReady);
      throw _FacadeFailure(output.code!);
    }
    return output.value;
  }

  NetFailure _failure(Object e, {bool exactInviteRef = false}) => switch (e) {
    StorageException(failure: StorageFailure.quota) => NetFailure.storageFull,
    StorageException(failure: StorageFailure.reloadRequired) => NetFailure.reloadRequired,
    StorageException(failure: StorageFailure.damaged) => NetFailure.storageCorrupt,
    StorageException() => NetFailure.storageUnavailable,
    _FacadeFailure(code: 'unknown_room') => NetFailure.roomMissing,
    _FacadeFailure(code: 'room_busy') => NetFailure.roomBusy,
    _FacadeFailure(code: 'state_format') => NetFailure.storageFormat,
    _FacadeFailure(code: 'state_corrupt') => NetFailure.storageCorrupt,
    _FacadeFailure(code: 'kp_gone' || 'kp_expired') => NetFailure.inviteExpired,
    _FacadeFailure(code: 'kp_incompatible') => NetFailure.peerInviteRefInvalid,
    // Generic input errors do not identify the scanned reference as the cause.
    _FacadeFailure(code: 'bad_input') when !exactInviteRef => NetFailure.peerInviteRefInvalid,
    _ => NetFailure.storageUnavailable,
  };

  void _diagnose(HostDiagnostic code) {
    try {
      observer?.diagnostic(code);
    } on Object {
      return;
    }
  }

  void _measure(HostMeasurement measurement) {
    try {
      observer?.measured(measurement);
    } on Object {
      return;
    }
  }

  Future<void> _prepareWrite() async {
    if (_running && !_stopping && _storageFailures > 0) await _pruneStorage();
  }

  Future<T> _writeCommand<T>(Future<T> Function() action) => _enqueue(() async {
    await _prepareWrite();
    return action();
  });
  Future<void> _pruneStorage() => _step((s) async {
    for (final e in s.of('seen').toList()) {
      if ((e.value['created_at']! as int) < _now ~/ 1000 - 9 * 86400 ~/ 2) s.rows.remove(e.key);
    }
    for (final e in s.of('park').toList()) {
      if (_now - (e.value['parked_ms']! as int) >= 7 * 86400000 ~/ 2) {
        s.rows.remove(e.key);
        s.parkedDropped++;
      }
    }
  }, export: false);
  Future<void> _load() async {
    final loaded = await Future.wait<Object?>([
      store.get('mdk/state'),
      store.get(wtokenKey),
      store.get('mdk/meta'),
      for (final prefix in ['in', 'park', 'fx', 'own', 'inv', 'seen']) store.keys(prefix: 'mdk/$prefix/'),
    ]);
    _snapshot = loaded[0] as Uint8List?;
    _snapshotBytes = _snapshot?.length ?? 0;
    _token = loaded[1] as Uint8List?;
    final meta = loaded[2] as Uint8List?;
    _meta = {..._emptyMeta(), if (meta != null) ..._decode(meta)};
    final rows = <String, JsonMap>{};
    final keys = loaded.skip(3).cast<List<String>>().expand((list) => list).toList();
    for (var offset = 0; offset < keys.length; offset += 16) {
      final batch = await Future.wait(keys.skip(offset).take(16).map(store.get));
      for (final (index, bytes) in batch.indexed) {
        if (bytes != null) rows[keys[offset + index]] = _decode(bytes);
      }
    }
    _rows = rows;
    _exportOwed = false;
    _refreshInviteRef();
  }

  Future<void> _disposeEngine() async {
    if (_engine != null) {
      try {
        await _call('close');
      } on Object {
        /* A broken engine must still be discarded. */
      }
      _engine = null;
    }
  }

  Future<void> _recover() async {
    await _disposeEngine();
    if (_reloadRequired || _stopping) return;
    try {
      await _load();
      _engine = await factory.create();
      await _open(_snapshot == null ? null : await codec.decompress(_snapshot!), recovering: true);
    } on Object {
      _running = false;
      await _cancelRuntime();
      await _closeRuntime();
      rethrow;
    }
  }

  Future<void> _open(Uint8List? state, {bool recovering = false}) async {
    var opened = await _call('open', {'state': state, 'now_ms': _now, 'identity_pubkey': identity.pubkey}) as JsonMap;
    final needsProof = opened['status'] == 'needs_signature';
    if (needsProof) opened = await _completeOpenProof(opened);
    _quarantined = (opened['quarantined']! as List).cast<String>().toSet();
    if (_running) _updateRoomInventory();
    if ((opened['hydration_rollbacks']! as List).isNotEmpty) {
      await _markOrphan(opened);
    } else if (needsProof ||
        (!recovering && opened['dirty'] == true) ||
        _maps(opened['sign_requests']).isNotEmpty ||
        _maps(opened['effects']).isNotEmpty) {
      await _step((s) => s.absorb(opened), opening: true);
    } else {
      await _refresh();
      _updateRoomInventory();
    }
  }

  List<SignRequest> _openProofRequests(JsonMap view) =>
      _maps(view['sign_requests'])
          .where((r) => r['purpose'] == 'event' && (r['unsigned']! as JsonMap)['kind'] == 450)
          .map(SignRequest.fromJson)
          .toList();

  Future<JsonMap> _completeOpenProof(JsonMap opened) async {
    final proof = _openProofRequests(opened);
    if (proof.length != 1) return _deferOpen(opened, failed: true);
    if (!identity.unlocked) return _deferOpen(opened, failed: false);

    final List<JsonMap> signed;
    try {
      signed = await identity.sign(proof);
    } on Object {
      return _deferOpen(opened, failed: identity.unlocked);
    }
    if (signed.isEmpty) return _deferOpen(opened, failed: identity.unlocked);
    if (signed.length != 1 || signed.single['request_id'] != proof.single.fields['request_id']) {
      return _deferOpen(opened, failed: true);
    }

    final JsonMap completed;
    try {
      completed = await _call('sign_complete', {'results': signed}) as JsonMap;
    } on _FacadeFailure catch (e) {
      if (e.code == 'bad_input') return _deferOpen(opened, failed: true);
      _diagnose(HostDiagnostic.openSignatureFailed);
      throw const _FacadeFailure('open_signature_failed');
    } on FormatException {
      _diagnose(HostDiagnostic.openSignatureFailed);
      throw const _FacadeFailure('open_signature_failed');
    }
    if (completed['status'] == 'needs_signature' || _openProofRequests(completed).isNotEmpty) {
      return _deferOpen(completed, failed: true);
    }
    if (completed.containsKey('rooms')) return completed;
    // The released facade can return the ordinary F35 bundle after opening.
    return {
      ...opened,
      ...completed,
      'status': 'ready',
      'effects': [..._maps(opened['effects']), ..._maps(completed['effects'])],
    };
  }

  Future<Never> _deferOpen(JsonMap opened, {required bool failed}) async {
    _running = false;
    if (failed) _diagnose(HostDiagnostic.openSignatureFailed);
    await _step((_) async {}, opening: true, pendingOpenRevision: opened['revision']! as int);
    if (failed) throw const _FacadeFailure('open_signature_failed');
    throw const StorageException(StorageFailure.locked);
  }

  @override
  Future<Result<void, NetFailure>> start({
    required bool lockHeld,
    Set<PeerId> recallBeforePublish = const {},
    Set<RoomId> recallRoomsBeforePublish = const {},
  }) {
    if (_reloadRequired) return Future.value(const Err(NetFailure.reloadRequired));
    if (!lockHeld) return Future.value(const Err(NetFailure.profileOpenElsewhere));
    if (!profileLock.supported) return Future.value(const Err(NetFailure.lockUnsupported));
    if (!profileLock.held || profileLock.lost) return Future.value(const Err(NetFailure.profileOpenElsewhere));
    return _enqueue(() async {
      if (_running) return const Ok(null);
      _stopping = false;
      _generation++;
      _supportsRetainedCommits = null;
      _deliveryFailed = false;
      try {
        await identity.waitUntilUnlocked();
        await _load();
        _engine = await factory.create();
        final info = await _call('info') as JsonMap;
        if ((info['facade_api']! as String).split('.').first != '1') {
          await _disposeEngine();
          return const Err(NetFailure.versionMismatch);
        }
        final state = _snapshot == null ? null : await codec.decompress(_snapshot!);
        if (state != null) {
          _dbBytes = state.length;
          final format = StateBlob.fromBytes(state).format;
          if (format > (info['state_format']! as int)) {
            await _disposeEngine();
            return const Err(NetFailure.storageFormat);
          }
          final commit = state.sublist(6, 26).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
          if (commit != info['mdk_commit'] || format != info['state_format']) {
            _pendingPrevious = _snapshot;
          }
        }
        await _open(state);
        await _recallBeforePublish(recallBeforePublish, recallRoomsBeforePublish);
        if (_resetChannelsPending) {
          for (final room in _rooms.toList()) {
            await _forgetRoom(RoomId(room['room_id']! as String));
          }
          _resetChannelsPending = false;
        }
        await _settleInterruptedAttempts();
        _running = true;
        _pendingSignals.clear();
        _drainingSignals = false;
        _relaySub = relays.signals.listen(_onRelaySignal);
        _lifeSub = lifecycle.signals.listen((signal) => _background(() => _onLifecycle(signal)));
        _deliver();
        for (final inv in _of('inv')) {
          _announceInvite(inv.key, inv.value);
        }
        await relays.connect({...writeRelays, for (final room in _rooms) ..._relaysOf(room)});
        _updateStatus();
        if (_status.myOpen > 0 || _status.roomOpen.values.any((n) => n > 0)) {
          await _step((s) => s.call('connectivity_restored', {'now_ms': _now}));
        }
        _subscribeAll();
        await _flush();
        await _advanceAll();
        // A fresh, already persisted empty profile has nothing to resend. Keep the
        // startup commit for restores, including upgrades and outstanding exports.
        final freshAndEmpty =
            state == null &&
            _snapshot != null &&
            !_exportOwed &&
            _rooms.isEmpty &&
            _obligations.isEmpty &&
            _rows.isEmpty;
        if (!freshAndEmpty) {
          await _step((s) async {
            for (final own in s.of('own')) {
              if (own.value['status'] == 'resend_owed') s.resend(own.value);
            }
          });
        }
        await _processInbox();
        await _schedule();
        await _maintenance(info: info);
        _runReinvites();
        await _processInbox();
        await _schedule();
        return const Ok(null);
      } on Object catch (e) {
        if (_running) {
          _running = false;
          await _cancelRuntime();
          await _closeRuntime();
        } else {
          await _disposeEngine();
        }
        if (_failure(e) == NetFailure.storageCorrupt) _diagnose(HostDiagnostic.stateCorrupt);
        return Err(_failure(e));
      }
    });
  }

  Future<void> _markOrphan(JsonMap opened) async {
    final original = _snapshot;
    final previousOrphan = await store.get('mdk/state.orphan');
    await _step(
      (s) async {
        final unreadable = (s.meta['unreadable']! as List).cast<String>().toSet()
          ..addAll((opened['hydration_rollbacks']! as List).cast<String>());
        s.meta['unreadable'] = unreadable.toList();
        if (previousOrphan == null && original != null) s.extra.add(Put('mdk/state.orphan', original));
      },
      export: false,
      opening: true,
    );
    _diagnose(HostDiagnostic.orphanPending);
  }

  Future<void> _settleInterruptedAttempts() async {
    final interrupted = [
      for (final obligation in _obligations)
        for (final (index, target) in _maps(obligation['targets']).indexed)
          if (target['status'] == 'attempting') (obligation['id']! as String, index),
    ];
    if (interrupted.isEmpty) return;
    // Restored attempts have no live sender. Reporting ambiguity preserves
    // exposure and lets the facade wake them on the next relay connection.
    await _step((s) async {
      for (final (id, index) in interrupted) {
        await s.call('attempt_report', {
          'obligation_id': id,
          'target_index': index,
          'outcome': {'result': 'unknown'},
          'now_ms': _now,
        });
      }
    }, opening: true);
  }

  Future<void> _cancelRuntime() async {
    _wakeTimer?.cancel();
    _wakeTimer = null;
    _wakeAt = null;
    _wakeQueued = false;
    _retainedCommitQueryRunning = false;
    _retainedCommitRecheckAt.clear();
    _storageRetry?.cancel();
    _storageRetry = null;
    for (final pending in _pending.values) {
      pending.timer.cancel();
    }
    _pending.clear();
    _pendingSignals.clear();
    _drainingSignals = false;
    await _relaySub?.cancel();
    _relaySub = null;
    await _lifeSub?.cancel();
    _lifeSub = null;
  }

  Future<void> _closeRuntime() async {
    await relays.close();
    await _disposeEngine();
    _running = false;
    _subscriptions.clear();
    _subscriptionFailures.clear();
    _subscriptionRetryAt.clear();
    _blockedSubscriptions.clear();
    _pageCatchup.clear();
    _updateStatus();
  }

  @override
  Future<void> stop() async {
    _stopping = true;
    await _cancelRuntime();
    final done = Completer<void>();
    final timeout = clock.after(const Duration(seconds: 10), () {
      _reloadRequired = true;
      _running = false;
      _generation++;
      if (!done.isCompleted) done.complete();
    });
    final cleanup = _enqueue(() async {
      await _closeRuntime();
      if (!done.isCompleted) done.complete();
    });
    unawaited(
      cleanup.catchError((Object _) {
        if (!done.isCompleted) done.complete();
      }),
    );
    await done.future;
    timeout.cancel();
  }

  @override
  NetworkStatus get status => _status;
  @override
  Stream<NetworkStatus> get statusChanges => _statusChanges.stream;
  @override
  Stream<RoomId> get healthChanges => _healthChanges.stream;
  @override
  Stream<RoomInvite> get invites => _invites.stream;
  @override
  Stream<SendUpdate> get sendUpdates => _sendUpdates.stream;
  @override
  InviteRef? get myInviteRef => _inviteRef;
  @override
  Stream<void> get myInviteRefChanges => _inviteChanges.stream;

  String? _lookupAllowedRelay(Map<String, String> table, String raw) {
    try {
      RelayUrl(raw);
      return table[_canonicalRelay(raw)];
    } on FormatException {
      return null;
    }
  }

  String? _allowedWriteRelay(String raw) => _lookupAllowedRelay(_allowedWriteByCanonical, raw);

  String? _allowedTargetRelay(JsonMap obligation, String raw) =>
      _lookupAllowedRelay(obligation['kind'] == 'relay_list' ? _allowedAllByCanonical : _allowedWriteByCanonical, raw);

  List<String> _relaysOf(JsonMap room) => {
    for (final raw in (room['relays']! as List).cast<String>())
      if (_allowedWriteRelay(raw) case final String relay) relay,
  }.toList();
  void _updateStatus() {
    final next = NetworkStatus(
      myOpen: writeRelays.where(relays.isOpen).length,
      roomOpen: {
        for (final room in _rooms)
          RoomId(room['room_id']! as String): _relaysOf(room)
              .where(
                (relay) => relays.isOpen(relay) && !(_subscriptionFailures[room['room_id']]?.contains(relay) ?? false),
              )
              .length,
      },
    );
    if (_status != next) {
      _status = next;
      _statusChanges.add(next);
    }
    for (final room in _rooms) {
      final id = room['room_id']! as String;
      final next = health(RoomId(id));
      if (_healthCache[id] != next) {
        _healthCache[id] = next;
        _healthChanges.add(RoomId(id));
      }
    }
  }

  Instant? _firstAckDeadline(Iterable<JsonMap> unaccepted) {
    int? oldest;
    for (final obligation in unaccepted) {
      if (obligation['mls'] == 'rolled_back' ||
          !_maps(obligation['targets']).any((t) => t['status'] != 'failed' && t['status'] != 'accepted')) {
        continue;
      }
      final created = obligation['created_ms']! as int;
      if (oldest == null || created < oldest) oldest = created;
    }
    return oldest == null ? null : Instant(oldest + 600000);
  }

  @override
  RoomHealth health(RoomId r) {
    if ((_meta['unreadable']! as List).contains(r.value) || _quarantined.contains(r.value)) {
      return RoomHealth.unreadable;
    }
    final room = _rooms.where((v) => v['room_id'] == r.value).firstOrNull;
    if (room == null) return RoomHealth.missing;
    if ({'quarantined', 'unrecoverable'}.contains(room['lifecycle'])) return RoomHealth.unreadable;
    if ({'removed', 'disbanded'}.contains(room['lifecycle'])) return RoomHealth.removed;
    final unaccepted = _obligations.where((o) => o['room_id'] == r.value && _awaitsFirstAcceptance(o)).toList();
    if ({'parked', 'blocked'}.contains(room['lifecycle']) ||
        _relaysOf(room).isEmpty ||
        (_meta['reinvite_failed']! as List).contains(r.value) ||
        _blockedSubscriptions.contains(r.value) ||
        _subscriptions.values.any((sub) => sub.room == r.value && sub.blocked) ||
        _snapshotBytes > 8 * 1024 * 1024) {
      return RoomHealth.stuck;
    }
    final threshold = _firstAckDeadline(unaccepted);
    if (threshold != null && _now >= threshold.epochMs) return RoomHealth.publicationStuck;
    if (unaccepted.any((o) => _now - (o['created_ms']! as int) >= 600000)) return RoomHealth.stuck;
    if (unaccepted.isNotEmpty || {'pending_publish', 'converging'}.contains(room['lifecycle'])) {
      return RoomHealth.sending;
    }
    return RoomHealth.ok;
  }

  Future<void> _refresh() async {
    _rooms = _maps(await _call('rooms'));
    _obligations = _maps(await _call('obligations'));
    _due.clear();
    for (final o in _obligations) {
      for (final (i, t) in _maps(o['targets']).indexed) {
        if (t['due_in_ms'] != null) _due[_targetKey(o['id']! as String, i)] = _now + (t['due_in_ms']! as int);
      }
    }
  }

  Future<T> _step<T>(
    Future<T> Function(_Step) action, {
    bool export = true,
    bool opening = false,
    int? pendingOpenRevision,
  }) async {
    final step = _Step(this);
    final previousRooms = _rooms;
    late T result;
    Uint8List? snapshot;
    var dbBytes = _dbBytes;
    late Uint8List token;
    late int writeStarted;
    try {
      result = await action(step);
      assert(export || opening || step.effects.isEmpty, 'export: false steps must not collect facade effects');
      if (pendingOpenRevision == null && (export || opening)) {
        await step.finishEffects();
        await _refresh();
        step.linkQueued();
        step.cleanupOwn();
      }
      if (export) {
        final prevRevision = _meta['revision'] as int?;
        final nextRevision = pendingOpenRevision ?? await _call('state_revision') as int;
        step.meta['revision'] = nextRevision;
        if (_snapshot == null || _pendingPrevious != null || _exportOwed || nextRevision != prevRevision) {
          final bytes = await _call('export_state') as Uint8List;
          dbBytes = bytes.length;
          snapshot = await codec.compress(bytes);
        }
      }
      token = entropy.bytes(16);
      final ops = <KvOp>[
        if (snapshot != null && _pendingPrevious != null) Put('mdk/state.prev', _pendingPrevious!),
        if (snapshot != null) Put('mdk/state', snapshot),
        Put('mdk/meta', _encode(step.meta)),
        ...step.extra,
      ];
      for (final e in step.rows.entries) {
        if (identical(_rows[e.key], e.value)) continue;
        if (!_rows.containsKey(e.key) || jsonEncode(_rows[e.key]) != jsonEncode(e.value)) {
          ops.add(Put(e.key, _encode(e.value)));
        }
      }
      for (final key in _rows.keys) {
        if (!step.rows.containsKey(key)) ops.add(Del(key));
      }
      ops.add(Put(wtokenKey, token));
      writeStarted = _now;
      await store.write(ops, expect: _token);
    } on StorageException catch (e) {
      _rooms = previousRooms;
      if (e.failure == StorageFailure.reloadRequired) {
        _reloadRequired = true;
        _running = false;
      }
      if (opening) rethrow;
      if (e.failure == StorageFailure.quota) _storageFailures++;
      await _recover();
      if (e.failure == StorageFailure.quota) {
        _storageRetry?.cancel();
        if (_storageFailures >= 2) {
          _running = false;
          await relays.close();
          await _disposeEngine();
          _diagnose(HostDiagnostic.storageFull);
        } else {
          _storageRetry = clock.after(
            const Duration(seconds: 60),
            () => _background(() async {
              await _pruneStorage();
              await _wake();
            }),
          );
        }
      }
      rethrow;
    } on Object {
      _rooms = previousRooms;
      if (!opening) await _recover();
      rethrow;
    }
    final oldRefetch = _map('refetch');
    _token = token;
    _meta = step.meta;
    _rows = step.rows;
    _updateRoomInventory();
    _pageCatchup.addAll(step.pageCatchup);
    _blockedSubscriptions.removeAll(step.removedRooms);
    for (final e in _map('refetch').entries) {
      if (oldRefetch[e.key] != e.value) {
        final room = _rooms.where((r) => r['room_id'] == e.key).firstOrNull;
        if (room != null) _subscribeRoom(room);
      }
    }
    if (snapshot != null) {
      _snapshot = snapshot;
      _dbBytes = dbBytes;
      _snapshotBytes = snapshot.length;
      _pendingPrevious = null;
      _exportOwed = false;
    }
    if (export) {
      _storageFailures = 0;
      _storageRetry?.cancel();
      _storageRetry = null;
      _committedSteps++;
    }
    for (final update in step.updates) {
      _sendUpdates.add(update);
    }
    for (final invite in step.invites) {
      _announceInvite(invite.$1, invite.$2);
    }
    _measure(
      HostMeasurement(
        snapshotBytes: _snapshotBytes,
        dbBytes: _dbBytes,
        writeMs: (_now - writeStarted).clamp(0, _maxDurationMs),
        steps: _committedSteps,
        snapshotWarning: _snapshotBytes > 2 * 1024 * 1024,
        parkedDropped: step.parkedDropped,
      ),
    );
    if (step.parkedDropped > 0) _diagnose(HostDiagnostic.parkedDropped);
    _refreshInviteRef();
    _updateStatus();
    _deliver();
    return result;
  }

  void _refreshInviteRef() {
    final id = (_meta['kp'] as JsonMap?)?['current_event_id'] as String?;
    final next = id == null ? null : InviteRef(id);
    if (next != _inviteRef) {
      _inviteRef = next;
      _inviteChanges.add(null);
    }
  }

  void _announceInvite(String key, JsonMap row) => _invites.add(
    RoomInvite(
      id: InviteId(key.split('/').last),
      inviter: PeerId(row['inviter']! as String),
      receivedAt: Instant(row['received_ms']! as int),
    ),
  );

  final _testAppTypes = <String, String?>{};

  @override
  Set<OutboxKey> get publishedKeys => {
    for (final entry in _of('own'))
      if (entry.value['status'] == 'published') OutboxKey(entry.value['client_msg_id']! as String),
  };

  SendReceipt? _receiptFor(OutboxKey key) {
    final own = _of('own').where((e) => e.value['client_msg_id'] == key.value).firstOrNull;
    return own == null ? null : SendReceipt(own.value['receipt']! as String);
  }

  @override
  Future<SendReceipt?> lookupReceipt(OutboxKey key) =>
      _enqueue(() async => _running && !_stopping ? _receiptFor(key) : null);

  @override
  Future<Result<SendReceipt, NetFailure>> send(
    RoomId room,
    PeerPayload content,
    OutboxKey key, {
    required int kind,
    required List<List<String>> tags,
    required int createdAtS,
  }) => _enqueue(() async {
    if (!_running || _stopping) return const Err(NetFailure.offline);
    final same = _receiptFor(key);
    if (same != null) return Ok(same);
    if (health(room) == RoomHealth.missing) return const Err(NetFailure.roomMissing);
    if (health(room) == RoomHealth.unreadable) return const Err(NetFailure.roomUnreadable);
    try {
      await _prepareWrite();
      final receipt = await _step((s) async {
        final value = await s.call('app_send', {
          'room_id': room.value,
          'content': utf8.decode(content.bytes),
          'kind': kind,
          'tags': tags,
          'created_at': createdAtS,
        }) as JsonMap;
        final app = value['app_event_id']! as String;
        if (_localTestRelays) {
          final type = _testMessageType(utf8.decode(content.bytes));
          _testAppTypes[app] = type;
        }
        final o = _maps(value['obligations']).where((o) => o['app_event_id'] == app).firstOrNull;
        s.rows['mdk/own/$app'] = {
          'room_id': room.value,
          'receipt': app,
          'client_msg_id': key.value,
          'created_at': createdAtS,
          'status': 'accepted',
          'obligation_id': o?['id'],
          if (value['queued'] == true) 'queued': true,
        };
        (s.meta['own_epoch']! as JsonMap)[app] = _rooms.firstWhere((r) => r['room_id'] == room.value)['epoch'];
        return SendReceipt(app);
      });
      _background(() async {
        await _flush();
        await _schedule();
      });
      return Ok(receipt);
    } on Object catch (e) {
      return Err(_failure(e));
    }
  });

  Future<void> _flush() async {
    await relays.connect({
      for (final o in _obligations)
        for (final t in _maps(o['targets']))
          if (_allowedTargetRelay(o, t['relay']! as String) case final String relay) relay,
    });
    for (final original in List<JsonMap>.of(_obligations)) {
      if (!_running || _stopping) return;
      final id = original['id']! as String;
      final ready = <int, String>{};
      for (final (i, t) in _maps(original['targets']).indexed) {
        final targetRelay = _allowedTargetRelay(original, t['relay']! as String);
        if (targetRelay == null) continue;
        final key = _targetKey(id, i);
        if (_due.containsKey(key) &&
            _due[key]! <= _now &&
            (_retryAfter[key] ?? 0) <= _now &&
            !_pending.containsKey(key) &&
            relays.isOpen(targetRelay)) {
          ready[i] = targetRelay;
        }
      }
      if (ready.isEmpty) continue;
      JsonMap? begun;
      await _step((s) async {
        begun = await s.call('attempts_begin', {
          'obligation_id': id,
          'target_indexes': ready.keys.toList(),
          'now_ms': _now,
          if (original['kind'] == 'commit')
            'limits': [
              for (final MapEntry(:key, :value) in ready.entries)
                {'index': key, 'max_event_bytes': relays.maxEventBytes(value), 'reachable': true},
            ],
        }) as JsonMap;
      });
      final live = _obligations.where((o) => o['id'] == id).firstOrNull;
      if (live == null) continue;
      for (final target in _maps(begun!['targets'])) {
        if (target['refused'] == true || target['held'] == true) continue;
        final i = target['index']! as int;
        final relay = _allowedTargetRelay(live, _maps(live['targets'])[i]['relay']! as String);
        if (relay == null) continue;
        final event = NostrEvent.fromJson(live['event']! as JsonMap);
        final key = _targetKey(id, i);
        final timer = clock.after(
          const Duration(seconds: 12),
          () => _background(() async {
            if (_pending.remove(key) == null) return;
            await _report(id, i, {'result': 'unknown'});
            await _schedule();
          }),
        );
        _pending[key] = _Pending(id, i, relay, event.id, timer);
        if (_localTestRelays && event.kind == 445) {
          final type = live['kind'] == 'app' ? _testAppTypes[live['app_event_id']] : live['kind'];
          final evidence = {
            'id': event.id,
            'room': live['room_id'],
            'group': _groupFor(event.fields),
            'type': type,
            'appId': live['app_event_id'],
            'createdAtS': event.createdAt,
            'at': _now,
          };
          Zone.current.print('ILCHON_TEST_GROUP_FRAME ${jsonEncode(evidence)}');
        }
        if (!relays.publish(relay, event)) {
          _pending.remove(key)?.timer.cancel();
          await _report(id, i, {'result': 'not_sent'});
        }
      }
    }
  }

  Future<void> _report(String id, int index, JsonMap outcome) => _reportAll([(id, index, outcome)]);

  /// Reports target outcomes in order within one step.
  Future<void> _reportAll(List<(String, int, JsonMap)> reports) async {
    if (!reports.any((r) => _obligations.any((o) => o['id'] == r.$1))) return;
    await _step((s) async {
      for (final (n, (id, index, outcome)) in reports.indexed) {
        // An earlier report in this step can complete and drop a shared obligation.
        final live = n == 0 ? _obligations : _maps(await _call('obligations'));
        final original = live.where((o) => o['id'] == id).firstOrNull;
        if (original == null) continue;
        if (original['kind'] == 'welcome' && (outcome['result']! as String).startsWith('accepted')) {
          for (final creation in (s.meta['opened_rooms']! as JsonMap).values.cast<JsonMap>()) {
            if (creation['room_id'] == original['room_id']) creation['welcome_accepted'] = true;
          }
        }
        await s.call('attempt_report', {'obligation_id': id, 'target_index': index, 'outcome': outcome, 'now_ms': _now})
            as JsonMap;
        final kp = s.meta['kp'] as JsonMap?;
        if (original['kind'] == 'key_package' &&
            kp?['pending_event_id'] == id &&
            (outcome['result']! as String).startsWith('accepted')) {
          final current = kp?['current_event_id'] as String?;
          if (current != null) await s.call('key_package_retire', {'event_id': current, 'now_ms': _now});
          kp!['current_event_id'] = id;
          kp['pending_event_id'] = null;
          kp['rotation_owed'] = false;
          kp['next_refresh_ms'] = _now + _refreshDelay();
        }
        if (original['kind'] == 'commit' && original['room_id'] is String) {
          s.epochTimes[original['room_id']! as String] = (original['event']! as JsonMap)['created_at']! as int;
        }
      }
    });
    _runReinvites();
    await _flush();
  }

  void _onRelaySignal(RelaySignal signal) {
    _pendingSignals.add(signal);
    if (_drainingSignals) return;
    _drainingSignals = true;
    _background(_drainSignals);
  }

  Future<void> _drainSignals() async {
    try {
      while (_running && !_stopping && _pendingSignals.isNotEmpty) {
        await _onRelay(_pendingSignals.removeAt(0));
      }
    } finally {
      _drainingSignals = false;
      if (_running && !_stopping && _pendingSignals.isNotEmpty) {
        _drainingSignals = true;
        _background(_drainSignals);
      }
    }
  }

  /// Removes the queued signals of the same type that directly follow the one being handled.
  List<T> _takeRun<T extends RelaySignal>() {
    final run = <T>[];
    while (_pendingSignals.firstOrNull is T) {
      run.add(_pendingSignals.removeAt(0) as T);
    }
    return run;
  }

  Future<void> _onRelay(RelaySignal signal) async {
    switch (signal) {
      case RelayOpened():
        final opened = [signal, ..._takeRun<RelayOpened>()];
        await _step((s) => s.call('connectivity_restored', {'now_ms': _now}));
        _updateStatus();
        for (final RelayOpened(:relay) in opened) {
          _subscribeAll(only: relay);
        }
        await _flush();
      case RelayDisconnected(:final relay):
        for (final room in _subscriptionFailures.keys.toList()) {
          if (_clearSubscriptionFailure(room, relay)) _blockedSubscriptions.remove(room);
        }
        await _interruptSubscriptions(relay);
        _updateStatus();
        for (final e in _pending.entries.where((e) => e.value.relay == relay).toList()) {
          _pending.remove(e.key);
          e.value.timer.cancel();
          await _report(e.value.obligation, e.value.index, {'result': 'unknown'});
        }
      case RelayOk():
        final reports = <(String, int, JsonMap)>[];
        for (final RelayOk(:relay, :eventId, :accepted, :message, :retryAfterMs) in [signal, ..._takeRun<RelayOk>()]) {
          for (final e in _pending.entries.where((e) => e.value.relay == relay && e.value.event == eventId).toList()) {
            _pending.remove(e.key);
            e.value.timer.cancel();
            if (message.startsWith('rate-limited:') && retryAfterMs != null && retryAfterMs > 0) {
              _retryAfter[e.key] = _now + retryAfterMs;
            }
            reports.add((e.value.obligation, e.value.index, RelayPolicy.outcome(accepted, message)));
          }
        }
        await _reportAll(reports);
      case RelayReceived(:final relay, :final subscription, :final event):
        for (final o in List<JsonMap>.of(_obligations).where((o) => o['id'] == event.id)) {
          for (final (i, t) in _maps(o['targets']).indexed) {
            if (_allowedTargetRelay(o, t['relay']! as String) == relay && t['status'] != 'accepted') {
              _pending.remove(_targetKey(o['id']! as String, i))?.timer.cancel();
              await _report(o['id']! as String, i, {'result': 'accepted_readback'});
            }
          }
        }
        final sub = _subscriptions[(relay: relay, name: subscription)];
        if (sub != null && !sub.eose) sub.events[event.id] = event;
        await _admit(event, relay);
        await _processInbox();
      case RelayEose(:final relay, :final subscription):
        final id = (relay: relay, name: subscription);
        final sub = _subscriptions[id];
        if (sub == null || sub.eose) return;
        sub.eose = true;
        if (sub.until == null) {
          final wasRefused = _clearSubscriptionFailure(sub.room, relay);
          if (_blockedSubscriptions.remove(sub.room) || wasRefused) _updateStatus();
        }
        final hasEvents = sub.events.isNotEmpty;
        if (await _finishCatchup(id, sub)) {
          await _advanceAll();
        } else if (hasEvents) {
          await _advanceRoom(sub.room);
        }
        await _flush();
      case RelayClosed(:final relay, :final subscription):
        final sub = _subscriptions[(relay: relay, name: subscription)];
        if (sub != null) {
          (_subscriptionFailures[sub.room] ??= {}).add(relay);
          _subscriptionRetryAt.putIfAbsent(sub.room, () => _now + 5000);
          await _interruptSubscriptions(relay, room: sub.room);
        }
    }
    await _schedule();
  }

  bool _clearSubscriptionFailure(String room, String relay) {
    final failures = _subscriptionFailures[room];
    if (failures == null || !failures.remove(relay)) return false;
    if (failures.isEmpty) {
      _subscriptionFailures.remove(room);
      _subscriptionRetryAt.remove(room);
    }
    return true;
  }

  Future<void> _onLifecycle(LifecycleSignal signal) async {
    if (signal.kind == LifecycleKind.relock) {
      unawaited(stop());
      return;
    }
    if (signal.kind == LifecycleKind.hidden || signal.kind == LifecycleKind.pagehide) return;
    if (signal.kind == LifecycleKind.visible || signal.kind == LifecycleKind.pageshow) {
      final storedMeta = await store.get('mdk/meta');
      if (profileLock.lost ||
          !await profileLock.verifyHeld() ||
          (storedMeta != null && _decode(storedMeta)['revision'] != _meta['revision'])) {
        _reloadRequired = true;
        lifecycle.reload();
        return;
      }
    }
    if (signal.kind == LifecycleKind.online) {
      await _step((s) => s.call('connectivity_restored', {'now_ms': _now}));
      if (relays case final RelayReconnect pool) pool.wakeDisconnectedRelays();
    }
    await relays.connect({...writeRelays, for (final room in _rooms) ..._relaysOf(room)});
    await _wake();
  }

  void _subscribeAll({String? only}) {
    for (final relay in writeRelays.where(relays.isOpen)) {
      if (only != null && relay != only) continue;
      relays.subscribe(relay, 'welcome', {
        'kinds': [1059],
        '#p': [identity.pubkey],
        'since': _now ~/ 1000 - 8 * 86400,
      });
    }
    for (final room in _rooms) {
      if (only != null && !_relaysOf(room).contains(only)) continue;
      if (health(RoomId(room['room_id']! as String)) == RoomHealth.unreadable) continue;
      _subscribeRoom(room, only: only == null ? null : {only});
    }
  }

  Future<void> _connectNewRoom(String id) async {
    final room = _rooms.where((room) => room['room_id'] == id).firstOrNull;
    if (room == null) return;
    await relays.connect(_relaysOf(room).toSet());
    _subscribeRoom(room);
  }

  int _subscriptionSince(String id) {
    final epoch = _map('epoch_since')[id] as int? ?? _now ~/ 1000;
    final catchup = _map('catchup')[id] as int? ?? 0;
    final subSince = _map('sub_since')[id] as int? ?? epoch - 3600;
    return _map('refetch')[id] as int? ??
        (catchup == 0 ? epoch - 3600 : (catchup - 3600 < subSince ? catchup - 3600 : subSince));
  }

  void _subscribeRoom(JsonMap room, {Set<String>? only}) {
    final id = room['room_id']! as String;
    final connected = _relaysOf(room).where(relays.isOpen).where((relay) => only == null || only.contains(relay));
    final since = _subscriptionSince(id);
    final gaps = _map('relay_gap_since')[id] as JsonMap?;
    final name = 'group:$id:${_subscriptionSerial++}';
    for (final relay in connected) {
      final gap = gaps?[relay] as int?;
      _closeRoomSubscriptions(id, relay: relay);
      _subscribeGroup(room, (relay: relay, name: name), _Subscription(id, gap != null && gap < since ? gap : since));
    }
  }

  void _subscribeGroup(JsonMap room, _RelaySubscriptionId id, _Subscription sub) {
    _subscriptions[id] = sub;
    relays.subscribe(id.relay, id.name, {
      'kinds': [445],
      '#h': [room['nostr_group_id']],
      'since': sub.since,
      'limit': pageLimit,
      'until': ?sub.until,
    });
  }

  void _closeRoomSubscriptions(String room, {String? relay}) {
    final groups = _subscriptions.entries.where((e) => e.value.room == room && (relay == null || e.key.relay == relay));
    for (final entry in groups.toList()) {
      _closeGroup(entry.key);
    }
  }

  void _closeGroup(_RelaySubscriptionId id) {
    if (_subscriptions.remove(id) != null) relays.unsubscribe(id.relay, id.name);
  }

  void _retainRelayGap(_Step s, String room, String relay, int since) {
    final byRoom = s.meta['relay_gap_since']! as JsonMap;
    final gaps = byRoom.putIfAbsent(room, () => <String, Object?>{})! as JsonMap;
    final previous = gaps[relay] as int?;
    if (previous == null || since < previous) gaps[relay] = since;
  }

  bool _roomCatchupPending(String room, {_RelaySubscriptionId? except}) =>
      _subscriptions.entries.any((e) => e.key != except && e.value.room == room && !e.value.caughtUp);

  Future<void> _interruptSubscriptions(String relay, {String? room}) async {
    final interrupted = <String, int>{};
    final groups = _subscriptions.entries.where((e) => e.key.relay == relay && (room == null || e.value.room == room));
    for (final entry in groups.toList()) {
      final sub = entry.value;
      final since = sub.caughtUp ? _subscriptionSince(sub.room) : sub.since;
      final previous = interrupted[sub.room];
      if (previous == null || since < previous) interrupted[sub.room] = since;
      _closeGroup(entry.key);
    }
    if (interrupted.isEmpty) return;
    final completed = interrupted.keys
        .where(
          (room) => !_roomCatchupPending(room) && _subscriptions.values.any((sub) => sub.room == room && sub.caughtUp),
        )
        .toList();
    await _step((s) async {
      for (final entry in interrupted.entries) {
        _retainRelayGap(s, entry.key, relay, entry.value);
      }
      for (final room in completed) {
        _saveRoomCatchup(s, room);
      }
    }, export: false);
    for (final room in completed) {
      _pageCatchup.remove(room);
    }
  }

  void _saveRoomCatchup(_Step s, String id) {
    final room = _rooms.where((r) => r['room_id'] == id).firstOrNull;
    if (room == null) return;
    final liveRelays = {
      for (final entry in _subscriptions.entries)
        if (entry.value.room == id && entry.value.until == null && relays.isOpen(entry.key.relay)) entry.key.relay,
    };
    // A returning relay may have events older than the room's new checkpoint.
    final since = _subscriptionSince(id);
    for (final relay in _relaysOf(room).where((relay) => !liveRelays.contains(relay))) {
      _retainRelayGap(s, id, relay, since);
    }
    (s.meta['refetch']! as JsonMap).remove(id);
    final stall = (s.meta['stall']! as JsonMap)[id] as JsonMap?;
    if (stall != null && (room['epoch']! as int) > (stall['epoch']! as int)) {
      (s.meta['stall']! as JsonMap).remove(id);
    }
    final previous = (s.meta['catchup']! as JsonMap)[id] as int? ?? 0;
    final paged = _pageCatchup[id] ?? 0;
    final catchup = previous > paged ? previous : paged;
    (s.meta['catchup']! as JsonMap)[id] = catchup;
    if (catchup != 0) (s.meta['sub_since']! as JsonMap)[id] = catchup - 3600;
  }

  Future<bool> _finishCatchup(_RelaySubscriptionId id, _Subscription sub) async {
    if (sub.events.length >= pageLimit) {
      final oldest = sub.events.values.map((e) => e.createdAt).reduce((a, b) => a < b ? a : b);
      if (oldest == sub.until) {
        sub.blocked = true;
        sub.events.clear();
        _updateStatus();
        return false;
      }
      final room = _rooms.where((r) => r['room_id'] == sub.room).firstOrNull;
      if (room != null && relays.isOpen(id.relay)) {
        // Keep the unbounded subscription live while older pages are fetched.
        if (sub.until != null) _closeGroup(id);
        sub.caughtUp = true;
        sub.events.clear();
        final name = 'group:${sub.room}:${_subscriptionSerial++}';
        _subscribeGroup(room, (relay: id.relay, name: name), _Subscription(sub.room, sub.since, until: oldest));
      }
      return false;
    }
    final complete = !_roomCatchupPending(sub.room, except: id);
    await _step((s) async {
      final byRoom = s.meta['relay_gap_since']! as JsonMap;
      final gaps = byRoom[sub.room] as JsonMap?;
      gaps?.remove(id.relay);
      if (gaps?.isEmpty == true) byRoom.remove(sub.room);
      if (complete) _saveRoomCatchup(s, sub.room);
    }, export: false);
    if (complete) _pageCatchup.remove(sub.room);
    if (sub.until != null) _closeGroup(id);
    sub.caughtUp = true;
    sub.events.clear();
    return complete;
  }

  Future<void> _admit(NostrEvent event, String relay) async {
    final key = 'mdk/in/${event.id}';
    if (_rows.containsKey(key) || _rows.containsKey('mdk/seen/${event.id}')) return;
    final room = _roomFor(event.fields);
    if (event.kind == 445 &&
        (_of('in').length >= 2048 ||
            (room != null && _of('in').where((e) => _roomFor(e.value['event']! as JsonMap) == room).length >= 512) ||
            _snapshotBytes > 8 * 1024 * 1024)) {
      if (room != null) {
        await _step((s) async {
          s.refetch(room, event.createdAt);
        }, export: false);
      }
      return;
    }
    await _step((s) async {
      s.rows[key] = {'event': event.fields, 'relay': relay, 'first_ms': _now, 'tries': 0, 'last_code': null};
    }, export: false);
  }

  Object? _groupFor(JsonMap event) {
    final tags = (event['tags']! as List).cast<List<Object?>>();
    return tags.where((t) => t.length > 1 && t[0] == 'h').firstOrNull?.elementAt(1);
  }

  String? _roomFor(JsonMap event) {
    final group = _groupFor(event);
    return _rooms.where((r) => r['nostr_group_id'] == group).firstOrNull?['room_id'] as String?;
  }

  Future<void> _processInbox() async {
    while (_running && !_stopping) {
      final rows = _of('in').where((e) => (e.value['retry_ms'] as int? ?? 0) <= _now).toList()
        ..sort((a, b) {
          final d = (a.value['first_ms']! as int).compareTo(b.value['first_ms']! as int);
          return d == 0 ? a.key.compareTo(b.key) : d;
        });
      if (rows.isEmpty) break;
      final batch = rows.first.value['last_code'] == 'internal'
          ? rows.take(1).toList()
          : rows.takeWhile((e) => e.value['last_code'] != 'internal').take(64).toList();
      try {
        await _step((s) async {
          for (final row in batch) {
            await _ingest(s, row.key, row.value);
          }
          s.checkStalls();
        });
      } on _FacadeFailure catch (e) {
        if (e.code != 'internal') rethrow;
        await _step((s) async {
          for (final row in batch) {
            if (batch.length == 1 && row.value['last_code'] == 'internal') {
              s.park(row.key, row.value, 'internal');
            } else {
              s.rows[row.key] = {...row.value, 'last_code': 'internal'};
            }
          }
        }, export: false);
      }
    }
    await _flush();
  }

  Future<void> _ingest(_Step s, String key, JsonMap row) async {
    final event = row['event']! as JsonMap;
    final room = _roomFor(event);
    if (room != null && (s.meta['unreadable']! as List).contains(room)) {
      s.park(key, row, 'unreadable');
      return;
    }
    if (event['kind'] == 1059) {
      if ((s.meta['accepted_welcome']! as JsonMap).containsKey(event['id'])) {
        s.seen(key, row, 'duplicate');
        return;
      }
      final inner = await identity.unwrap(NostrEvent.fromJson(event));
      if (inner == null) {
        s.seen(key, row, 'bad_input');
        return;
      }
      late JsonMap preview;
      try {
        preview = await _call('welcome_preview', inner) as JsonMap;
      } on _FacadeFailure catch (e) {
        s.handleInputFailure(key, row, e);
        return;
      }
      final inv = {'event': event, 'inviter': preview['inviter'], 'received_ms': _now};
      s.rows['mdk/inv/${event['id']}'] = inv;
      s.invites.add(('mdk/inv/${event['id']}', inv));
      s.seen(key, row, 'invite');
      s.trim('inv', 50, 'received_ms');
      return;
    }
    if (room == null && (s.meta['forgotten_groups']! as List).contains(_groupFor(event))) {
      s.seen(key, row, 'forgotten_room');
      return;
    }
    late JsonMap out;
    try {
      out = await _call('ingest', {'event': event}) as JsonMap;
    } on _FacadeFailure catch (e) {
      s.handleInputFailure(key, row, e);
      return;
    }
    await s.absorb(out);
    final disposition = out['disposition']! as String;
    if (disposition.startsWith('resource_refused:')) {
      s.rows.remove(key);
      if (room != null) s.refetch(room, event['created_at']! as int);
      return;
    }
    if (disposition == 'ignored:unknown_group') {
      s.retryUnknownRoom(key, row, 'unknown_group');
      return;
    }
    s.seen(key, row, disposition);
    if (room != null && disposition == 'processed') {
      final current = (s.meta['catchup']! as JsonMap)[room] as int? ?? 0;
      final at = event['created_at']! as int;
      final view = await _call('room', {'room_id': room}) as JsonMap;
      final oldEpoch = s.currentEpochs[room];
      final newEpoch = view['epoch']! as int;
      if (oldEpoch != null && newEpoch > oldEpoch) {
        s.epochTimes[room] = at;
        (s.meta['epoch_since']! as JsonMap)[room] = at;
      }
      s.currentEpochs[room] = newEpoch;
      if (_roomCatchupPending(room)) {
        final old = s.pageCatchup[room] ?? _pageCatchup[room] ?? 0;
        s.pageCatchup[room] = at > old ? at : old;
      } else {
        (s.meta['catchup']! as JsonMap)[room] = current == 0 || at > current ? at : current;
      }
    }
    if (room != null && disposition == 'deferred') {
      final epoch = _rooms.firstWhere((r) => r['room_id'] == room)['epoch'];
      final stalls = s.meta['stall']! as JsonMap;
      final old = stalls[room] as JsonMap?;
      stalls[room] = old == null || old['epoch'] != epoch
          ? {'epoch': epoch, 'count': 1, 'first_ms': _now, 'refetches': 0, 'last_refetch_ms': null}
          : {...old, 'count': (old['count']! as int) + 1};
    }
  }

  Future<void> _advanceRoom(String id) async {
    if (health(RoomId(id)) == RoomHealth.unreadable) return;
    await _step((s) => s.call('advance', {'room_id': id, 'now_ms': _now}));
  }

  Future<void> _advanceAll() async {
    for (final room in List<JsonMap>.of(_rooms)) {
      await _advanceRoom(room['room_id']! as String);
    }
    for (final id in (_meta['self_update_owed']! as List).cast<String>().toList()) {
      if ((_meta['unreadable']! as List).contains(id) || health(RoomId(id)) == RoomHealth.unreadable) continue;
      try {
        await _step((s) async {
          await s.call('room_self_update', {'room_id': id});
          (s.meta['self_update_owed']! as List).remove(id);
        });
      } on _FacadeFailure catch (e) {
        if ({'room_busy', 'transient'}.contains(e.code)) continue;
        if (!_terminalInputCodes.contains(e.code) && e.code != 'unknown_room') rethrow;
        await _step((s) async {
          (s.meta['self_update_owed']! as List).remove(id);
          s.meta['self_update_failure'] = e.code;
        }, export: false);
      }
    }
  }

  Future<void> _scheduleRetainedCommits(int now, List<int> times) async {
    if (_supportsRetainedCommits == false || _retainedCommitQueryRunning || _reloadRequired) return;
    final List<JsonMap> commits;
    try {
      commits = _maps(await _call('retained_commits', {'now_ms': now}));
    } on _FacadeFailure catch (e) {
      // Earlier 1.1 builds use bad_input for an unknown function.
      if (_supportsRetainedCommits != null || !{'bad_input', 'not_supported'}.contains(e.code)) rethrow;
      _supportsRetainedCommits = false;
      return;
    }
    _supportsRetainedCommits = true;
    if (!_running || _stopping) return;
    final retainedIds = commits.map((commit) => commit['event_id']).toSet();
    _retainedCommitRecheckAt.removeWhere((id, _) => !retainedIds.contains(id));
    final publishing = _obligations.map((obligation) => obligation['id']).toSet();
    for (final commit in commits) {
      final id = commit['event_id']! as String;
      final relay = _allowedWriteRelay(commit['acknowledged_relay']! as String);
      if (relay == null || !relays.isOpen(relay) || publishing.contains(id)) continue;
      final checkAt = commit['check_at_ms']! as int;
      final recheckAt = _retainedCommitRecheckAt[id] ?? checkAt;
      final due = checkAt > recheckAt ? checkAt : recheckAt;
      if (due > now) {
        times.add(due);
      } else {
        _retainedCommitQueryRunning = true;
        unawaited(_queryRetainedCommit(relay, id, _generation));
        return;
      }
    }
  }

  Future<void> _queryRetainedCommit(String relay, String id, int generation) async {
    // The relay can take up to the query timeout to send EOSE. Keep the host queue free.
    var missing = false;
    try {
      final read = await _query(
        [relay],
        {
          'ids': [id],
        },
      );
      missing = read.completed && read.events.isEmpty;
    } on Object {
      // A failed read leaves the relay copy's presence unknown until the next check.
    }
    _background(() async {
      if (generation != _generation || _reloadRequired) return;
      _retainedCommitQueryRunning = false;
      _retainedCommitRecheckAt[id] = _now + _retainedCommitRecheck.inMilliseconds;
      if (missing && !await profileLock.verifyHeld()) {
        _reloadRequired = true;
        lifecycle.reload();
        return;
      }
      if (_stopping) return;
      try {
        if (missing) {
          final result =
              await _step((s) => s.call('republish_same_bytes', {'event_id': id, 'now_ms': _now})) as JsonMap;
          if (result['staged'] == true) await _flush();
        }
      } finally {
        await _schedule();
      }
    });
  }

  Future<void> _schedule() async {
    if (!_running || _stopping) return;
    // F26 changes are included in the next durable engine step.
    final plannedAt = _now;
    final plan = _maps(await _call('wake_plan', {'now_ms': plannedAt}));
    if (!_running || _stopping) return;
    final times = <int>[];
    for (final o in _obligations) {
      for (final (i, t) in _maps(o['targets']).indexed) {
        final key = _targetKey(o['id']! as String, i);
        final due = _due[key];
        final relay = _allowedTargetRelay(o, t['relay']! as String);
        if (relay == null || due == null || _pending.containsKey(key) || !relays.isOpen(relay)) continue;
        final hold = _retryAfter[key] ?? due;
        times.add(hold > due ? hold : due);
      }
    }
    for (final p in plan) {
      final due = p['due_in_ms']! as int;
      final why = p['why'];
      final roomId = p['room_id'];
      final awaitingAcceptance = _obligations.any((o) => o['room_id'] == roomId && _awaitsFirstAcceptance(o));
      // The facade cannot drain queued intents behind a fanout that still
      // needs its first acceptance. Attempt outcomes recompute the wake plan.
      if (why == 'queued' && awaitingAcceptance) continue;
      // A zero-delay retry is a transport target. Its socket, in-flight attempt and
      // local rate limit determine whether it can send. F14's delivery hold is positive.
      if (why == 'retry' && due == 0) {
        // F26 reports just one deadline per room, so an overdue replica can
        // hide a queued intent or convergence that can still progress.
        final room = _rooms.where((r) => r['room_id'] == roomId).firstOrNull;
        if (!awaitingAcceptance && (room?['queued_intents'] == true || room?['lifecycle'] == 'converging')) {
          times.add(plannedAt + _queuedIntentWakeMs);
        }
        continue;
      }
      times.add(plannedAt + due);
    }
    for (final row in _of('in')) {
      final t = row.value['retry_ms'] as int?;
      if (t != null && t > _now) times.add(t);
    }
    final kp = _meta['kp'] as JsonMap?;
    if (kp != null && kp['pending_event_id'] == null) {
      // Joining a room can make rotation due before the periodic refresh.
      final due = kp['rotation_owed'] == true ? plannedAt : kp['next_refresh_ms'] as int?;
      final retry = kp['retry_ms'] as int?;
      if (due != null) times.add(retry != null && retry > due ? retry : due);
    }
    for (final stall in _map('stall').values.cast<JsonMap>()) {
      final due = _stallRefetchAt(stall);
      if (due != null) times.add(due);
    }
    for (final o in _obligations) {
      if (!_maps(o['targets']).any((t) => t['status'] == 'accepted')) {
        final at = (o['created_ms']! as int) + 600000;
        if (at > _now) times.add(at);
      }
    }
    times.addAll(_subscriptionRetryAt.values.where((t) => t > _now));
    for (final first in _map('own_stable_since').values.cast<int>()) {
      if (first + 3600000 > _now) times.add(first + 3600000);
    }
    await _scheduleRetainedCommits(plannedAt, times);
    if (!_running || _stopping) return;
    final now = _now;
    _armWake(times.isEmpty ? null : now + (times.reduce((a, b) => a < b ? a : b) - now).clamp(0, _maxWakeDelayMs));
  }

  void _armWake(int? at) {
    if (_wakeAt == at) return;
    _wakeAt = at;
    _wakeTimer?.cancel();
    _wakeTimer = null;
    if (at == null || _wakeQueued) return;
    _wakeTimer = clock.after(Duration(milliseconds: (at - _now).clamp(0, _maxWakeDelayMs)), () {
      _wakeTimer = null;
      _wakeQueued = true;
      // The deadline that fired this timer is due even if a later _schedule
      // dropped it as past while the job waited behind slow queue work.
      _background(() async {
        _wakeQueued = false;
        _wakeAt = null;
        await _wake();
      });
    });
  }

  Future<void> _wake() async {
    if (_map('stall').values.cast<JsonMap>().map(_stallRefetchAt).nonNulls.any((due) => due <= _now)) {
      await _step((s) async {
        s.checkStalls();
      });
    }
    for (final room in _rooms) {
      final id = room['room_id']! as String;
      final failures = _subscriptionFailures[id];
      final retryAt = _subscriptionRetryAt[id];
      if (failures == null || retryAt == null || retryAt > _now) continue;
      final connected = _relaysOf(room).where(relays.isOpen).toSet();
      if (connected.isNotEmpty && connected.every(failures.contains)) _blockedSubscriptions.add(id);
      _subscriptionRetryAt[id] = _now + 5000;
      _subscribeRoom(room, only: failures);
    }
    await _advanceAll();
    _runReinvites();
    await _processInbox();
    await _maintenance();
    await _flush();
    await _schedule();
    for (final own in _of('own')) {
      if (own.value['status'] == 'accepted' &&
          const {
            RoomHealth.stuck,
            RoomHealth.publicationStuck,
          }.contains(health(RoomId(own.value['room_id']! as String))) &&
          _stuckSent.add(own.key)) {
        _sendUpdates.add(SendUpdate(r: SendReceipt(own.value['receipt']! as String), s: SendState.stuck));
      }
    }
  }

  void _deliver() {
    if (_delivering || _deliveryFailed || !_running) return;
    _delivering = true;
    final generation = _generation;
    unawaited(() async {
      final acknowledged = <MapEntry<String, JsonMap>>[];
      try {
        final effects = _of('fx').toList()..sort((a, b) => a.key.compareTo(b.key));
        for (final e in effects) {
          if (generation != _generation || !_running || _stopping) break;
          if (e.value['type'] == 'resendNeeded') {
            final receipt = e.value['receipt']! as String;
            final key = _rows['mdk/own/$receipt']?['client_msg_id'] as String?;
            _sendUpdates.add(
              SendUpdate(r: SendReceipt(receipt), s: SendState.resendNeeded, key: key == null ? null : OutboxKey(key)),
            );
            continue;
          }
          if (e.value['type'] != 'delivered' || _consumer == null) continue;
          final f = e.value;
          final tags = (f['tags']! as List).cast<List<Object?>>();
          final seq = tags.where((t) => t.length > 1 && t[0] == 'seq').firstOrNull;
          await _consumer!(
            InboundMessage(
              room: RoomId(f['room_id']! as String),
              sender: PeerId(f['sender']! as String),
              content: f['content']! as String,
              claimedAtS: f['created_at']! as int,
              messageId: f['app_event_id']! as String,
              seq: seq == null ? 0 : int.tryParse(seq[1] as String) ?? 0,
            ),
          );
          acknowledged.add(e);
        }
      } on Object {
        _deliveryFailed = true;
      } finally {
        if (acknowledged.isNotEmpty && generation == _generation && _running && !_stopping) {
          try {
            await _enqueue(() async {
              if (generation != _generation || !_running || _stopping) return;
              await _step((s) async {
                for (final e in acknowledged) {
                  if (s.rows[e.key]?['id'] == e.value['id']) s.rows.remove(e.key);
                }
              }, export: false);
            });
          } on Object {
            _deliveryFailed = true;
          }
        }
        _delivering = false;
        if (_running &&
            !_stopping &&
            !_deliveryFailed &&
            _consumer != null &&
            _of('fx').any((e) => e.value['type'] == 'delivered')) {
          _deliver();
        }
      }
    }());
  }

  @override
  void attachInbox(Future<void> Function(InboundMessage) consumer) {
    _consumer = consumer;
    _deliver();
  }

  @override
  Future<List<RoomEntry>> rooms() async => _running ? _committedRooms : const [];

  void _updateRoomInventory() {
    _committedRooms = List.unmodifiable([
      for (final r in _rooms)
        RoomEntry(
          id: RoomId(r['room_id']! as String),
          peer: health(RoomId(r['room_id']! as String)) == RoomHealth.unreadable ? null : _peerOf(r),
        ),
    ]);
  }

  PeerId? _peerOf(JsonMap r) {
    final peer = (r['members']! as List).cast<String>().where((p) => p != identity.pubkey).firstOrNull;
    return peer == null ? null : PeerId(peer);
  }

  @override
  bool peerJoined(RoomId r) {
    final room = _rooms.where((v) => v['room_id'] == r.value).firstOrNull;
    return room != null && (_map('accepted_welcome').values.contains(r.value) || (room['epoch']! as int) > 1);
  }

  @override
  Future<Result<void, NetFailure>> retryParked(RoomId r) => _enqueue(() async {
    if (!_running) return const Err(NetFailure.offline);
    try {
      await _prepareWrite();
      await _step((s) => s.call('room_retry_parked', {'room_id': r.value, 'now_ms': _now}));
      _background(() async {
        await _flush();
        await _schedule();
      });
      return const Ok(null);
    } on Object catch (e) {
      return Err(_failure(e));
    }
  });
  @override
  Future<Set<OutboxKey>> pendingOutbox(RoomId room) => _enqueue(() async {
    final result = <OutboxKey>{};
    for (final key in await store.keys(prefix: 'mdk/own/')) {
      final bytes = await store.get(key);
      if (bytes == null) continue;
      final row = _decode(bytes);
      if (row['room_id'] == room.value && row['status'] == 'accepted') {
        result.add(OutboxKey(row['client_msg_id']! as String));
      }
    }
    return result;
  });

  Future<void> _recallBeforePublish(Set<PeerId> peers, Set<RoomId> rooms) async {
    if (peers.isEmpty && rooms.isEmpty) return;
    final affected = {
      ...rooms,
      for (final room in _rooms)
        if (peers.contains(_peerOf(room))) RoomId(room['room_id']! as String),
    };
    final pending = {
      for (final row in _of('own').map((e) => e.value))
        if (row['status'] == 'accepted' && !OutboxKey(row['client_msg_id']! as String).isHello)
          RoomId(row['room_id']! as String),
    }.intersection(affected);
    if (pending.isEmpty) return;
    await _step((s) async {
      for (final room in pending) {
        await _recallOwn(s, room, (key) => !key.isHello);
      }
    }, opening: true);
  }

  @override
  Future<Set<OutboxKey>> recall(RoomId room, Set<OutboxKey> keys, {bool allNonHello = false}) => _enqueue(() async {
    if (!_running) return {};
    await _prepareWrite();
    return _step((s) => _recallOwn(s, room, (key) => allNonHello ? !key.isHello : keys.contains(key)));
  });

  Future<Set<OutboxKey>> _recallOwn(_Step s, RoomId room, bool Function(OutboxKey) select) async {
    final selected = s
        .of('own')
        .where(
          (e) =>
              e.value['room_id'] == room.value &&
              e.value['status'] == 'accepted' &&
              select(OutboxKey(e.value['client_msg_id']! as String)),
        )
        .toList();
    if (selected.isEmpty) return {};
    final out = await s.call('recall', {
      'room_id': room.value,
      'keys': [for (final e in selected) e.value['receipt']],
    }) as JsonMap;
    final dropped = (out['dropped']! as List).cast<String>().toSet();
    final result = <OutboxKey>{};
    for (final e in selected) {
      if (dropped.contains(e.value['receipt'])) {
        s.rows.remove(e.key);
        (s.meta['own_epoch']! as JsonMap).remove(e.value['receipt']);
        (s.meta['own_stable_since']! as JsonMap).remove(e.value['receipt']);
        result.add(OutboxKey(e.value['client_msg_id']! as String));
      }
    }
    return result;
  }

  @override
  Future<void> dropResend(SendReceipt receipt) => _writeCommand(
    () => _step((s) async {
      s.rows.remove('mdk/own/${receipt.value}');
      s.rows.removeWhere(
        (k, v) => k.startsWith('mdk/fx/') && v['type'] == 'resendNeeded' && v['receipt'] == receipt.value,
      );
    }),
  );
  @override
  Future<void> forget(RoomId r, RoomOpTicket t) => _writeCommand(() => _forgetRoom(r));

  Future<void> _forgetRoom(RoomId r) async {
    final group = _rooms.where((room) => room['room_id'] == r.value).firstOrNull?['nostr_group_id'];
    await _step((s) async {
      if (group != null) {
        final forgotten = (s.meta['forgotten_groups']! as List).toSet()..add(group);
        s.meta['forgotten_groups'] = forgotten.toList();
      }
      await s.call('room_forget', {'room_id': r.value});
      await s.call('commit_refusals_ack', {'room_id': r.value});
      final receipts = s.of('own').where((e) => e.value['room_id'] == r.value).map((e) => e.value['receipt']).toSet();
      s.rows.removeWhere((key, row) {
        if (key.startsWith('mdk/fx/') && row['type'] == 'resendNeeded') return receipts.contains(row['receipt']);
        if (key.startsWith('mdk/in/') || key.startsWith('mdk/park/')) {
          final event = row['event']! as JsonMap;
          return event['kind'] == 445 && _roomFor(event) == r.value;
        }
        return row['room_id'] == r.value;
      });
      for (final key in ['catchup', 'refetch', 'stall', 'epoch_since', 'sub_since', 'relay_gap_since']) {
        (s.meta[key]! as JsonMap).remove(r.value);
      }
      for (final key in ['unreadable', 'self_update_owed', 'reinvite_failed']) {
        (s.meta[key]! as List).remove(r.value);
      }
      (s.meta['accepted_welcome']! as JsonMap).removeWhere((_, v) => v == r.value);
      (s.meta['opened_rooms']! as JsonMap).removeWhere((_, v) => (v as JsonMap)['room_id'] == r.value);
    });
    _closeRoomSubscriptions(r.value);
    _pageCatchup.remove(r.value);
    _subscriptionFailures.remove(r.value);
    _subscriptionRetryAt.remove(r.value);
    _blockedSubscriptions.remove(r.value);
    _quarantined.remove(r.value);
    _healthCache.remove(r.value);
    _updateRoomInventory();
    await _schedule();
  }

  @override
  Future<RoomTag?> peekInviteTag(InviteId id) => _enqueue(() async {
    final row = _rows['mdk/inv/${id.value}'];
    if (row == null) return null;
    final inner = await identity.unwrap(NostrEvent.fromJson(row['event']! as JsonMap));
    if (inner == null) return null;
    final preview = await _call('welcome_preview', inner) as JsonMap;
    return RoomTag(preview['description']! as String);
  });
  @override
  Future<Result<RoomId, NetFailure>> accept(InviteId id, RoomOpTicket t) async {
    final generation = _generation;
    for (var tries = 1; ; tries++) {
      try {
        return await _enqueue(() {
          if (_generation != generation || !_running || _stopping) {
            return Future.value(const Err<RoomId, NetFailure>(NetFailure.offline));
          }
          return _accept(id);
        });
      } on _RetryWelcomeJoin {
        if (tries >= _retryLimit) return const Err(NetFailure.storageUnavailable);
        final waiting = Completer<void>();
        clock.after(Duration(milliseconds: _retryDelayMs(tries)), waiting.complete);
        await waiting.future;
      }
    }
  }

  Future<Result<RoomId, NetFailure>> _accept(InviteId id) async {
    final row = _rows['mdk/inv/${id.value}'];
    if (row == null) {
      final accepted = _map('accepted_welcome')[id.value] as String?;
      if (accepted != null && _rooms.any((r) => r['room_id'] == accepted)) return Ok(RoomId(accepted));
      return const Err(NetFailure.inviteExpired);
    }
    try {
      await _prepareWrite();
      final inner = await identity.unwrap(NostrEvent.fromJson(row['event']! as JsonMap));
      if (inner == null) return const Err(NetFailure.inviteExpired);
      final preview = await _call('welcome_preview', inner) as JsonMap;
      final room = preview['room_id']! as String;
      final joining = !_rooms.any((r) => r['room_id'] == room);
      await _step((s) async {
        if (joining) {
          late JsonMap joined;
          try {
            joined = await _call('welcome_join', inner) as JsonMap;
          } on _FacadeFailure catch (e) {
            if (e.code == 'transient') throw const _RetryWelcomeJoin();
            rethrow;
          }
          await s.absorb(joined);
          s.newRoom(room);
          try {
            await s.call('room_self_update', {'room_id': room});
          } on _FacadeFailure catch (e) {
            if ({'room_busy', 'transient'}.contains(e.code)) {
              (s.meta['self_update_owed']! as List).add(room);
            } else if (_terminalInputCodes.contains(e.code) || e.code == 'unknown_room') {
              s.meta['self_update_failure'] = e.code;
            } else {
              rethrow;
            }
          }
          final kp = s.meta['kp'] as JsonMap?;
          if (kp != null) kp['rotation_owed'] = true;
        }
        s.rows.remove('mdk/inv/${id.value}');
        (s.meta['accepted_welcome']! as JsonMap)[id.value] = room;
        s.unpark();
      });
      _background(() async {
        if (joining) await _connectNewRoom(room);
        await _flush();
        await _schedule();
      });
      return Ok(RoomId(room));
    } on _RetryWelcomeJoin {
      rethrow;
    } on Object catch (e) {
      return Err(_failure(e));
    }
  }

  @override
  Future<void> ignore(InviteId id, RoomOpTicket t) => _writeCommand(() async {
    if (!_rows.containsKey('mdk/inv/${id.value}')) return;
    await _step((s) async {
      s.rows.remove('mdk/inv/${id.value}');
    }, export: false);
  });

  Future<RelayRead> _query(List<String> targets, JsonMap filter, {Duration timeout = const Duration(seconds: 15)}) =>
      relays.query(targets, filter, timeout: timeout);

  Future<List<NostrEvent>> _verifiedPeerEvents(
    List<NostrEvent> events, {
    required PeerId peer,
    required int kind,
  }) async {
    final maxCreatedAt = _now ~/ 1000 + 86400;
    final verified = <NostrEvent>[];
    for (final event in events) {
      if (event.kind != kind || event.pubkey != peer.hex || event.createdAt > maxCreatedAt) continue;
      if (verifyEvent != null && !await verifyEvent!(event, expectedPubkey: peer.hex, expectedKind: kind)) continue;
      verified.add(event);
    }
    return verified;
  }

  Future<({bool completed, List<String> targets})> _queryPeerRelays(
    PeerId peer, {
    required int kind,
    required String tag,
  }) async {
    Future<({bool completed, List<String> targets})> run(List<String> relaysToQuery, Duration timeout) async {
      if (relaysToQuery.isEmpty) return (completed: false, targets: const <String>[]);
      final read = await _query(relaysToQuery, {
        'kinds': [kind],
        'authors': [peer.hex],
      }, timeout: timeout);
      if (!read.completed) return (completed: false, targets: const <String>[]);
      final valid = await _verifiedPeerEvents(read.events, peer: peer, kind: kind);
      return (completed: true, targets: _listed(valid, tag));
    }

    // Query dedicated lookup relays first so write relays only learn of the lookup on fallback.
    final primary = await run(lookupRelays, const Duration(seconds: 8));
    if (primary.completed && primary.targets.isNotEmpty) return primary;

    final lookupSet = lookupRelays.map(_canonicalRelay).toSet();
    final fallbackRelays = [
      for (final relay in writeRelays)
        if (!lookupSet.contains(_canonicalRelay(relay))) relay,
    ];
    if (fallbackRelays.isEmpty) return primary;

    final fallback = await run(fallbackRelays, const Duration(seconds: 12));
    if (fallback.completed && fallback.targets.isNotEmpty) return fallback;
    return primary.completed ? primary : fallback;
  }

  List<String> _listed(List<NostrEvent> events, String tag) {
    if (events.isEmpty) return [];
    final sorted = List<NostrEvent>.of(events)..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final result = <String>[];
    for (final t in sorted.first.tags) {
      if (t.length < 2 || t[0] != tag) continue;
      final allowed = _allowedWriteRelay(t[1]);
      if (allowed != null && !result.contains(allowed)) result.add(allowed);
    }
    return result.take(4).toList();
  }

  @override
  Future<Result<RoomId, NetFailure>> openRoomWith(PeerId peer, RoomOpTicket t, {InviteRef? onlyRef, RoomTag? tag}) =>
      _openingRooms.putIfAbsent(
        t,
        () => _openRoom(peer, t, onlyRef: onlyRef, tag: tag).whenComplete(() {
          _openingRooms.remove(t);
        }),
      );

  Future<Result<RoomId, NetFailure>> _openRoom(
    PeerId peer,
    RoomOpTicket ticket, {
    InviteRef? onlyRef,
    RoomTag? tag,
  }) async {
    if (!_running || _stopping) return const Err(NetFailure.offline);
    final generation = _generation;
    try {
      final saved = _map('opened_rooms')[_roomOpIds[ticket]] as JsonMap?;
      if (saved != null) {
        final room = saved['room_id']! as String;
        if (saved['welcome_accepted'] != true) {
          await _enqueue(() async {
            if (_subscriptions.values.every((sub) => sub.room != room)) await _connectNewRoom(room);
            await _flush();
            await _schedule();
          });
        }
        return await _awaitWelcome(room);
      }
      await _enqueue(_prepareWrite);
      final list = await _queryPeerRelays(peer, kind: 10002, tag: 'r');
      if (!list.completed) return const Err(NetFailure.offline);
      final targets = list.targets;
      if (targets.isEmpty) return const Err(NetFailure.peerInviteRefNotFound);
      final packages = await _query(targets, {
        'kinds': [30443],
        'authors': [peer.hex],
        if (onlyRef != null) 'ids': [onlyRef.value],
      });
      if (!packages.completed) return const Err(NetFailure.offline);
      final candidates = packages.events.where((e) => onlyRef == null || e.id == onlyRef.value).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (candidates.isEmpty) return const Err(NetFailure.peerInviteRefNotFound);
      NostrEvent? chosen;
      for (final candidate in candidates) {
        final checked = await _enqueue(
          () => _call('key_package_check', {'event': candidate.fields, 'expected_pubkey': peer.hex}),
        ) as JsonMap;
        if (checked['ok'] == true) {
          chosen = candidate;
          break;
        }
        if (onlyRef != null) return const Err(NetFailure.peerInviteRefInvalid);
      }
      if (chosen == null) return const Err(NetFailure.peerInviteRefNotFound);
      final inbox = await _queryPeerRelays(peer, kind: 10050, tag: 'relay');
      if (!inbox.completed) return const Err(NetFailure.offline);
      final inboxTargets = inbox.targets;
      if (inboxTargets.isEmpty) return const Err(NetFailure.inviteNotDelivered);
      return await _createRoom(ticket, peer, chosen, inboxTargets, tag, generation);
    } on Object catch (e) {
      return Err(_failure(e, exactInviteRef: onlyRef != null));
    }
  }

  Future<Result<RoomId, NetFailure>> _createRoom(
    RoomOpTicket ticket,
    PeerId peer,
    NostrEvent keyPackage,
    List<String> inboxTargets,
    RoomTag? tag,
    int generation,
  ) async {
    final room = await _enqueue(() async {
      if (!_running || _stopping || _generation != generation) return null;
      final saved = _map('opened_rooms')[_roomOpIds[ticket]] as JsonMap?;
      if (saved != null) return saved['room_id']! as String;
      String operation;
      do {
        operation = base64UrlEncode(entropy.bytes(16));
      } while (_map('opened_rooms').containsKey(operation));
      _roomOpIds[ticket] = operation;
      final room = await _step((s) async {
        final out = await s.call('room_create', {
          'members_kp_events': [keyPackage.fields],
          'name': '',
          'description': tag?.value ?? '',
          'relays': writeRelays,
          'inbox_targets': {peer.hex: inboxTargets},
          'created_at': _now ~/ 1000,
        }) as JsonMap;
        final id = out['room_id']! as String;
        (s.meta['opened_rooms']! as JsonMap)[operation] = {'room_id': id, 'welcome_accepted': false};
        s.newRoom(id);
        s.unpark();
        return id;
      });
      await _connectNewRoom(room);
      await _flush();
      await _schedule();
      return room;
    });
    if (room == null) return const Err(NetFailure.offline);
    return _awaitWelcome(room);
  }

  Future<Result<RoomId, NetFailure>> _awaitWelcome(String room) async {
    final delivered = await _waitUntil(
      () =>
          _map('opened_rooms').values
              .cast<JsonMap>()
              .any((creation) => creation['room_id'] == room && creation['welcome_accepted'] == true) ||
          _obligations
              .where((o) => o['kind'] == 'welcome' && o['room_id'] == room)
              .any((o) => _maps(o['targets']).any((t) => t['status'] == 'accepted')) ||
          peerJoined(RoomId(room)),
      const Duration(seconds: 20),
    );
    return delivered ? Ok(RoomId(room)) : const Err(NetFailure.inviteNotDelivered);
  }

  Future<bool> _waitUntil(bool Function() condition, Duration timeout) async {
    if (condition()) return true;
    final done = Completer<bool>();
    final end = clock.after(timeout, () => done.complete(false));
    Cancelable? poll;
    void check() {
      if (done.isCompleted) return;
      if (condition()) {
        done.complete(true);
        return;
      }
      poll = clock.after(const Duration(milliseconds: 20), check);
    }

    check();
    final result = await done.future;
    end.cancel();
    poll?.cancel();
    return result;
  }

  @override
  Future<bool> identityUsedElsewhere({required Instant since}) async {
    if (!writeRelays.any(relays.isOpen)) return false;
    try {
      final read = await _query(writeRelays, {
        'kinds': [30443],
        'authors': [identity.pubkey],
        'limit': 20,
      });
      if (!read.completed) return false;
      final known = _maps(await _enqueue(() => _call('key_packages'))).map((k) => k['event_id']).toSet();
      final kp = _meta['kp'] as JsonMap?;
      final slot = kp?['slot_d'];
      final localCreated = kp?['latest_created_at'] as int?;
      for (final e in read.events.take(20)) {
        final d = e.tags.where((t) => t.length > 1 && t[0] == 'd').firstOrNull;
        if (e.kind == 30443 &&
            e.pubkey == identity.pubkey &&
            d != null &&
            e.createdAt > since.epochMs ~/ 1000 &&
            (d[1] != slot || (!known.contains(e.id) && localCreated != null && e.createdAt > localCreated))) {
          return true;
        }
      }
      return false;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> ensureMyInviteRefPublished(PeerPayloadToken t) async {
    final generation = _generation;
    bool active() => _running && !_stopping && _generation == generation;
    if (!active() || !writeRelays.any(relays.isOpen)) return;
    try {
      final read = await _query(writeRelays, {
        'kinds': [30443],
        'authors': [identity.pubkey],
      });
      final current = (_meta['kp'] as JsonMap?)?['current_event_id'];
      if (!active() || !read.completed || read.events.any((e) => e.id == current)) return;
      final pending = await _enqueue(() async {
        if (!active()) return null;
        await _prepareWrite();
        if (!active()) return null;
        await _rotateKeyPackage(force: true);
        final id = (_meta['kp'] as JsonMap?)?['pending_event_id'] as String?;
        await _flush();
        await _schedule();
        return id;
      });
      if (pending == null) return;
      await _waitUntil(() {
        if (!active() || _inviteRef?.value == pending) return true;
        final replacement = _obligations.where((o) => o['id'] == pending).firstOrNull;
        final targets = _maps(replacement?['targets']);
        return targets.any((t) => t['status'] == 'policy_prohibited') &&
            targets.every((t) => {'policy_prohibited', 'attempted_failed'}.contains(t['status']));
      }, const Duration(seconds: 60));
    } on Object {
      return;
    }
  }

  Future<void> _maintenance({JsonMap? info}) async {
    final previous = _meta['opened_facade'] as JsonMap?;
    final changed =
        info != null &&
        (previous?['facade_api'] != info['facade_api'] || previous?['state_format'] != info['state_format']);
    if (changed || _now - (_meta['maint_ms'] as int? ?? -86400000) >= 86400000) {
      await _step((s) async {
        if (changed) {
          s.unpark();
          s.meta['opened_facade'] = {'facade_api': info['facade_api'], 'state_format': info['state_format']};
        }
        final old = s.meta['maint_ms'] as int?;
        if (old == null || _now - old >= 86400000) {
          for (final e in s.of('seen').toList()) {
            if ((e.value['created_at']! as int) < _now ~/ 1000 - 9 * 86400) s.rows.remove(e.key);
          }
          for (final e in s.of('park').toList()) {
            if (_now - (e.value['parked_ms']! as int) >= 7 * 86400000) {
              s.rows.remove(e.key);
              s.parkedDropped++;
            } else {
              s.restorePark(e.key, e.value);
            }
          }
          s.meta['maint_ms'] = _now;
        }
        await s.call('key_package_sweep', {'now_ms': _now});
      });
    }
    await _prepareRelayLists();
    await _rotateKeyPackage();
  }

  void _runReinvites() {
    for (final entry in _of('fx')) {
      if (entry.value['type'] != 'pending_resolved' || entry.value['intent'] != 'reinvite_required') continue;
      final job = (_generation, entry.key);
      if (_reinviting.add(job)) unawaited(_reinvite(job, entry.value));
    }
  }

  Future<void> _reinvite((int, String) job, JsonMap effect) async {
    final (generation, key) = job;
    final id = effect['id']! as String;
    final room = effect['room_id']! as String;
    final view = _rooms.where((r) => r['room_id'] == room).firstOrNull;
    final recipient = view == null ? null : _peerOf(view);
    bool active() => _running && !_stopping && _generation == generation && _rows[key]?['id'] == id;

    try {
      final valid = <JsonMap>[];
      var inbox = <String>[];
      if (recipient != null) {
        final author = {
          'authors': [recipient.hex],
        };
        try {
          final lists = await _queryPeerRelays(recipient, kind: 10002, tag: 'r');
          final targets = lists.targets;
          if (active() && lists.completed && targets.isNotEmpty) {
            final packages = await _query(targets, {
              'kinds': [30443],
              ...author,
            });
            if (packages.completed) {
              await _enqueue(() async {
                if (!active()) return;
                for (final e in packages.events) {
                  final check = await _call('key_package_check', {
                    'event': e.fields,
                    'expected_pubkey': recipient.hex,
                  }) as JsonMap;
                  if (check['ok'] == true) valid.add(e.fields);
                }
              });
            }
            if (active() && valid.isNotEmpty) {
              final read = await _queryPeerRelays(recipient, kind: 10050, tag: 'relay');
              if (read.completed) inbox = read.targets;
            }
          }
        } on Object {
          // A failed lookup leaves no confirmed inbox targets for this attempt.
        }
      }
      await _backgroundStep(() async {
        if (!active()) return;
        await _step((s) async {
          var succeeded = false;
          if (valid.isNotEmpty && inbox.isNotEmpty && recipient != null) {
            try {
              await s.call('room_invite', {
                'room_id': room,
                'kp_events': valid,
                'inbox_targets': {recipient.hex: inbox},
              });
              succeeded = true;
            } on _FacadeFailure {
              succeeded = false;
            }
          }
          if (!succeeded && !(s.meta['reinvite_failed']! as List).contains(room)) {
            (s.meta['reinvite_failed']! as List).add(room);
          }
          (s.meta['handled_reinvites']! as List).add(id);
          s.rows.remove(key);
        });
        await _flush();
        await _schedule();
      });
    } finally {
      _reinviting.remove(job);
    }
  }

  Future<void> _prepareRelayLists() async {
    final writes = writeRelays.map((r) => Uri.parse(r).normalizePath().toString()).toSet().toList()..sort();
    final targets = {
      ...writeRelays,
      ...lookupRelays,
    }.map((r) => Uri.parse(r).normalizePath().toString()).toSet().toList()..sort();
    final text = [writes.join('\n'), writes.join('\n'), targets.join('\n')].join('\n\n');
    final hash = await digest.sha256(Uint8List.fromList(utf8.encode(text)));
    Hex32(hash);
    if (_meta['relay_lists_hash'] == hash) return;
    await _step((s) async {
      await s.call('relay_lists_prepare', {
        'write_relays': writes,
        'inbox_relays': writes,
        'targets': targets,
        'created_at': _now ~/ 1000,
      });
      s.meta['relay_lists_hash'] = hash;
    });
  }

  Future<void> _rotateKeyPackage({bool force = false}) async {
    final old = _meta['kp'] as JsonMap?;
    if (old != null && old['pending_event_id'] != null) return;
    if (!force && old != null && old['rotation_owed'] != true && (old['next_refresh_ms']! as int) > _now) return;
    final retry = old?['retry_ms'] as int?;
    if (retry != null && retry > _now) return;
    await _step((s) async {
      final slot =
          old?['slot_d'] as String? ?? entropy.bytes(32).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      try {
        final out = await s.call('key_package_publish', {
          'slot_d': slot,
          'targets': writeRelays,
          'created_at': _now ~/ 1000,
        }) as JsonMap;
        final pending = _maps(await _call('key_packages'))
            .where((k) => k['ref'] == out['key_package_ref'])
            .firstOrNull?['event_id'];
        s.meta['kp'] = {
          ...?(s.meta['kp'] as JsonMap?),
          'slot_d': slot,
          'current_event_id': old?['current_event_id'],
          'pending_event_id': pending,
          'rotation_owed': true,
          'latest_created_at': out['created_at'],
          'next_refresh_ms': _now + _refreshDelay(),
        };
      } on _FacadeFailure catch (e) {
        if (e.code != 'clock_skew') rethrow;
        s.meta['kp'] = {
          ...?old,
          'slot_d': slot,
          'rotation_owed': true,
          'retry_ms': _now + 6 * 3600000,
          'next_refresh_ms': _now + 6 * 3600000,
        };
      }
    });
  }

  int _refreshDelay() {
    const range = 86401;
    const limit = 4294967296 - (4294967296 % range);
    while (true) {
      final n = entropy.bytes(4).fold<int>(0, (a, b) => a * 256 + b);
      if (n < limit) return (6 * 86400 + n % range) * 1000;
    }
  }
}

final class _Step {
  _Step(this.host)
    : meta = _copy(host._meta),
      // Replace changed rows so unchanged rows can be shared until the write commits.
      rows = Map.of(host._rows),
      initialEpochs = {for (final r in host._rooms) r['room_id']! as String: r['epoch']! as int} {
    currentEpochs.addAll(initialEpochs);
  }
  final MarmotNetwork host;
  final JsonMap meta;
  final Map<String, JsonMap> rows;
  final Map<String, int> initialEpochs;
  final currentEpochs = <String, int>{};
  final epochTimes = <String, int>{};
  final pageCatchup = <String, int>{};
  final removedRooms = <String>{};
  int parkedDropped = 0;
  final extra = <KvOp>[];
  final effects = <JsonMap>[];
  final updates = <SendUpdate>[];
  final invites = <(String, JsonMap)>[];
  Iterable<MapEntry<String, JsonMap>> of(String prefix) => rows.entries.where((e) => e.key.startsWith('mdk/$prefix/'));
  Future<Object?> call(String method, [JsonMap input = const {}]) async {
    final value = await host._call(method, input);
    if (value is JsonMap) await absorb(value);
    return value;
  }

  Future<void> absorb(JsonMap value) async {
    effects.addAll(_maps(value['effects']));
    final requests = _maps(value['sign_requests']);
    if (requests.isNotEmpty && host.identity.unlocked) {
      final signed = await host.identity.sign(requests.map(SignRequest.fromJson).toList());
      if (signed.isNotEmpty) await call('sign_complete', {'results': signed});
    }
  }

  void addEffect(JsonMap effect) {
    if (of('fx').any((e) => e.value['id'] == effect['id'])) return;
    final seq = (meta['effect_seq']! as int) + 1;
    meta['effect_seq'] = seq;
    rows['mdk/fx/${seq.toRadixString(16).padLeft(16, '0')}'] = _copy(effect);
  }

  void resend(JsonMap own) {
    addEffect({'id': 'resend:${own['client_msg_id']}', 'type': 'resendNeeded', 'receipt': own['receipt']});
  }

  Future<void> finishEffects() async {
    final ack = <String>{};
    final latePublications = <(String, String)>{};
    for (final effect in effects) {
      final room = effect['room_id'] as String?;
      switch (effect['type']) {
        case 'delivered':
          addEffect(effect);
        case 'withdrawn':
          if (effect['own'] == true && effect['reason'] == 'losing_branch') {
            final key = 'mdk/own/${effect['app_event_id']}';
            final own = rows[key];
            if (own != null) {
              rows[key] = {...own, 'status': 'resend_owed'};
              resend(own);
            }
          }
        case 'own_published' || 'own_failed':
          final key = 'mdk/own/${effect['app_event_id']}';
          final own = rows[key];
          if (own != null) {
            final next = effect['type'] == 'own_published' ? 'published' : 'failed';
            if (own['status'] != next) {
              rows[key] = {...own, 'status': next};
              updates.add(
                SendUpdate(
                  r: SendReceipt(own['receipt']! as String),
                  key: OutboxKey(own['client_msg_id']! as String),
                  s: next == 'published' ? SendState.published : SendState.failed,
                ),
              );
            }
            if (next == 'published' && own['obligation_id'] is String) ack.add(own['obligation_id']! as String);
          } else if (effect['type'] == 'own_published' && room != null) {
            // Secondary replication can finish after the local receipt's retention window.
            latePublications.add((room, effect['app_event_id']! as String));
          }
        case 'room_changed':
          if (room != null) (meta['epoch_since']! as JsonMap)[room] = epochTimes[room] ?? host._now ~/ 1000;
        case 'pending_resolved':
          if (effect['intent'] == 'reinvite_required' &&
              room != null &&
              !(meta['handled_reinvites']! as List).contains(effect['id'])) {
            addEffect(effect);
          }
        case 'room_removed':
          if (room != null) removedRooms.add(room);
      }
    }
    if (latePublications.isNotEmpty) {
      for (final o in _maps(await host._call('obligations'))) {
        if (o['kind'] == 'app' &&
            o['complete'] == true &&
            latePublications.contains((o['room_id'], o['app_event_id'])) &&
            _maps(o['targets']).any((target) => target['status'] == 'accepted')) {
          ack.add(o['id']! as String);
        }
      }
    }
    if (ack.isNotEmpty) await host._call('app_published_ack', {'event_ids': ack.toList()});
  }

  void linkQueued() {
    for (final own in of('own')) {
      if (own.value['queued'] == true) {
        final o = host._obligations.where((o) => o['app_event_id'] == own.value['receipt']).firstOrNull;
        if (o != null) {
          rows[own.key] = {...own.value, 'obligation_id': o['id']}..remove('queued');
        }
      }
    }
    for (final r in host._rooms) {
      final id = r['room_id']! as String;
      if (initialEpochs[id] != null && (r['epoch']! as int) > initialEpochs[id]! && epochTimes[id] != null) {
        (meta['epoch_since']! as JsonMap)[id] = epochTimes[id];
      }
      (meta['catchup']! as JsonMap).putIfAbsent(id, () => 0);
      (meta['epoch_since']! as JsonMap).putIfAbsent(id, () => host._now ~/ 1000);
      (meta['sub_since']! as JsonMap).putIfAbsent(id, () => ((meta['epoch_since']! as JsonMap)[id]! as int) - 3600);
    }
  }

  void cleanupOwn() {
    final epochs = meta['own_epoch']! as JsonMap;
    final stable = meta['own_stable_since']! as JsonMap;
    for (final entry in of('own').toList()) {
      final own = entry.value;
      final receipt = own['receipt']! as String;
      final room = own['room_id']! as String;
      final view = host._rooms.where((r) => r['room_id'] == room).firstOrNull;
      final epoch = epochs[receipt] as int?;
      final settled =
          view?['lifecycle'] == 'stable' &&
          !(meta['stall']! as JsonMap).containsKey(room) &&
          !(meta['refetch']! as JsonMap).containsKey(room);
      if (own['status'] != 'published' || !settled || epoch == null) {
        stable.remove(receipt);
        continue;
      }
      stable.putIfAbsent(receipt, () => host._now);
      if (epoch < (view!['epoch']! as int) || host._now - (stable[receipt]! as int) >= 3600000) {
        rows.remove(entry.key);
        epochs.remove(receipt);
        stable.remove(receipt);
      }
    }
    epochs.removeWhere((key, _) => !rows.containsKey('mdk/own/$key'));
    stable.removeWhere((key, _) => !rows.containsKey('mdk/own/$key'));
  }

  void newRoom(String room) {
    (meta['catchup']! as JsonMap)[room] = 0;
    (meta['epoch_since']! as JsonMap)[room] = host._now ~/ 1000;
    (meta['sub_since']! as JsonMap)[room] = host._now ~/ 1000 - 3600;
  }

  void handleInputFailure(String key, JsonMap row, _FacadeFailure error) {
    final code = error.code;
    if (_terminalInputCodes.contains(code)) {
      seen(key, row, code);
    } else if (code == 'unknown_room' || code == 'unknown_group') {
      retryUnknownRoom(key, row, code);
    } else if (code == 'transient' || code == 'room_busy') {
      final tries = (row['tries']! as int) + 1;
      if (tries >= _retryLimit) {
        park(key, {...row, 'tries': tries}, code);
      } else {
        rows[key] = {...row, 'tries': tries, 'last_code': code, 'retry_ms': host._now + _retryDelayMs(tries)};
      }
    } else {
      throw error;
    }
  }

  void retryUnknownRoom(String key, JsonMap row, String code) {
    final tries = (row['tries']! as int) + 1;
    final retried = {...row, 'tries': tries, 'last_code': code};
    if (tries >= 20 || host._now - (row['first_ms']! as int) >= 600000) {
      park(key, retried, code);
    } else {
      rows[key] = retried;
    }
  }

  void seen(String key, JsonMap row, String code) {
    rows.remove(key);
    final event = row['event']! as JsonMap;
    rows['mdk/seen/${event['id']}'] = {'code': code, 'created_at': event['created_at']};
  }

  void park(String key, JsonMap row, String code) {
    rows.remove(key);
    final event = row['event']! as JsonMap;
    rows['mdk/park/${event['id']}'] = {'event': event, 'code': code, 'tries': row['tries'], 'parked_ms': host._now};
    trim('park', 256, 'parked_ms');
  }

  void trim(String prefix, int limit, String time) {
    final entries = of(prefix).toList()
      ..sort((a, b) {
        final d = (a.value[time]! as int).compareTo(b.value[time]! as int);
        return d == 0 ? a.key.compareTo(b.key) : d;
      });
    for (final e in entries.take((entries.length - limit).clamp(0, entries.length))) {
      rows.remove(e.key);
      if (prefix == 'park') parkedDropped++;
    }
  }

  void restorePark(String key, JsonMap row) {
    rows.remove(key);
    final event = row['event']! as JsonMap;
    rows['mdk/in/${event['id']}'] = {'event': event, 'relay': '', 'first_ms': host._now, 'tries': 0, 'last_code': null};
  }

  void unpark() {
    for (final e in of('park').toList()) {
      restorePark(e.key, e.value);
    }
  }

  void refetch(String room, int since) {
    final map = meta['refetch']! as JsonMap;
    final old = map[room] as int?;
    map[room] = old == null || since < old ? since : old;
  }

  void checkStalls() {
    for (final e in (meta['stall']! as JsonMap).entries) {
      final stall = e.value! as JsonMap;
      final due = _stallRefetchAt(stall);
      if (due != null && due <= host._now) {
        final epoch = (meta['epoch_since']! as JsonMap)[e.key] as int? ?? host._now ~/ 1000;
        final catchup = (meta['catchup']! as JsonMap)[e.key] as int? ?? 0;
        refetch(e.key, epoch - 3600);
        if (catchup != 0) refetch(e.key, catchup - 3600);
        stall['refetches'] = (stall['refetches']! as int) + 1;
        stall['last_refetch_ms'] = host._now;
      }
    }
  }
}
