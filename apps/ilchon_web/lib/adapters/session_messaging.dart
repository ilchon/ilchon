import 'dart:async';
import 'dart:convert';

import 'package:ilchon_core/ilchon_core.dart';

import 'clock_web.dart';

/// Commands complete after the browser session commits their durable changes.
abstract interface class SessionMessagingPort {
  Future<Object?> call(String method, Map<String, Object?> input);

  /// Emits committed room, relay, invite, outbox and inbox changes.
  Stream<Map<String, Object?>> get events;
}

/// A failure reported by the browser session or its relay transport.
final class SessionMessagingFailure implements Exception {
  const SessionMessagingFailure(this.failure);

  /// A rejected open reports its cause even when an older image is present.
  /// The facade names a storage failure by kind; `storage` is the single name of older facades.
  /// `clock` means the browser refused to pin the time for the open, which leaves the image unread.
  factory SessionMessagingFailure.open(String? reason) => SessionOpenFailure(switch (reason) {
    'storage_unavailable' || 'storage' || 'persist' || 'host_call' || 'clock' => NetFailure.storageUnavailable,
    'storage_full' => NetFailure.storageFull,
    'storage_format' => NetFailure.storageFormat,
    _ => NetFailure.storageCorrupt,
  });

  final NetFailure failure;
}

/// Opening the stored session failed before the requested operation ran.
final class SessionOpenFailure extends SessionMessagingFailure {
  const SessionOpenFailure(super.failure);
}

/// An optional consumer fault seam for the conformance executable.
typedef SessionConsumerProbe = bool Function(String deliveryId, InboundMessage message);

/// Adapts the browser's Marmot session to the core's network contract.
final class SessionMessaging implements MessagingNetwork {
  SessionMessaging(this._port, [this._clock = const WebClock(), this._consumerProbe]);

  final SessionMessagingPort _port;
  final Clock _clock;
  final SessionConsumerProbe? _consumerProbe;
  final _statuses = StreamController<NetworkStatus>.broadcast();
  final _health = StreamController<RoomId>.broadcast();
  final _refs = StreamController<void>.broadcast();
  final _invites = StreamController<RoomInvite>.broadcast();
  final _sends = StreamController<SendUpdate>.broadcast();

  final _announcedInvites = <InviteId>{};
  final _announcedSends = <String>{};
  final _inbox = <String, InboundMessage>{};
  var _groups = <RoomId, ({RoomEntry room, RoomHealth health, bool joined})>{};
  var _status = NetworkStatus(myOpen: 0, roomOpen: {});
  InviteRef? _ref;
  StreamSubscription<Map<String, Object?>>? _subscription;
  Future<Result<void, NetFailure>>? _starting;
  Future<void>? _stopping;
  Future<void> Function(InboundMessage)? _consumer;
  int _generation = 0;
  int? _draining;
  bool _deliveryFailed = false;
  bool _running = false;
  bool _reloadRequired = false;

  @override
  Future<Result<void, NetFailure>> start({
    required bool lockHeld,
    Set<PeerId> recallBeforePublish = const {},
    Set<RoomId> recallRoomsBeforePublish = const {},
  }) async {
    if (_reloadRequired) return const Err(NetFailure.reloadRequired);
    if (!lockHeld) return const Err(NetFailure.profileOpenElsewhere);
    final stopping = _stopping;
    if (stopping != null) await stopping;
    if (_reloadRequired) return const Err(NetFailure.reloadRequired);
    if (_running) return const Ok(null);
    return _starting ??= _start({
      'recall_peers': [for (final peer in recallBeforePublish) peer.hex],
      'recall_rooms': [for (final room in recallRoomsBeforePublish) room.value],
    }).whenComplete(() => _starting = null);
  }

  Future<Result<void, NetFailure>> _start(Map<String, Object?> input) async {
    final generation = ++_generation;
    final initial = <Map<String, Object?>>[];
    try {
      _subscription = _port.events.listen((event) {
        if (generation != _generation) return;
        if (_running) {
          _onEvent(event);
        } else {
          initial.add(event);
        }
      });
      await _port.call('start', input);
      if (generation != _generation) return Err(_reloadRequired ? NetFailure.reloadRequired : NetFailure.offline);
      _running = true;
      for (final event in initial) {
        _onEvent(event);
      }
      initial.clear();
      return const Ok(null);
    } on Object catch (error) {
      if (generation == _generation) {
        _running = false;
        final subscription = _subscription;
        _subscription = null;
        await subscription?.cancel();
        _clearViews();
      }
      return Err(_failure(error));
    }
  }

  @override
  Future<void> stop() {
    if (_stopping case final stopping?) return stopping;
    final starting = _starting;
    if (!_running && starting == null) return Future<void>.value();
    _running = false;
    _generation++;
    final subscription = _subscription;
    _subscription = null;
    _consumer = null;
    _deliveryFailed = false;
    _announcedInvites.clear();
    _announcedSends.clear();
    _inbox.clear();
    _clearViews();
    return _stopping = _stop(subscription, starting).whenComplete(() => _stopping = null);
  }

  Future<void> _stop(
    StreamSubscription<Map<String, Object?>>? subscription,
    Future<Result<void, NetFailure>>? starting,
  ) async {
    final finished = Completer<void>();
    final timer = _clock.after(const Duration(seconds: 10), () {
      _reloadRequired = true;
      finished.complete();
    });

    // The outstanding consumer may be waiting for the core operation that is stopping us.
    unawaited(() async {
      try {
        await Future.wait<void>([
          _port.call('stop', const {}).then<void>((_) {}),
          if (subscription != null) subscription.cancel(),
          if (starting != null) starting.then<void>((_) {}),
        ]);
      } on Object {
        _reloadRequired = true;
      } finally {
        if (!finished.isCompleted) finished.complete();
      }
    }());
    await finished.future;
    timer.cancel();
  }

  void _clearViews() {
    _setStatus(NetworkStatus(myOpen: 0, roomOpen: {}));
    _setGroups(const []);
    _setRef(null);
  }

  void _setStatus(NetworkStatus next) {
    if (next == _status) return;
    _status = next;
    _statuses.add(next);
  }

  void _setRef(InviteRef? next) {
    if (next == _ref) return;
    _ref = next;
    _refs.add(null);
  }

  void _setGroups(List<Object?> rows) {
    final previous = _groups;
    _groups = {
      for (final row in rows.map(_object))
        RoomId(row['id']! as String): (
          room: RoomEntry(
            id: RoomId(row['id']! as String),
            peer: row['health'] == 'unreadable' ? null : _optional(row['peer'], PeerId.new),
          ),
          health: row['health'] == 'stuck' && row['publication_stuck'] == true
              ? RoomHealth.publicationStuck
              : RoomHealth.values.byName(row['health']! as String),
          joined: row['joined']! as bool,
        ),
    };
    for (final id in {...previous.keys, ..._groups.keys}) {
      if ((previous[id]?.health ?? RoomHealth.missing) != health(id) ||
          (previous[id]?.joined ?? false) != peerJoined(id)) {
        _health.add(id);
      }
    }
  }

  void _onEvent(Map<String, Object?> event) {
    switch (event['type']) {
      case 'status':
        _setStatus(
          NetworkStatus(
            myOpen: event['my_open']! as int,
            roomOpen: {for (final entry in _object(event['room_open']).entries) RoomId(entry.key): entry.value! as int},
          ),
        );
      case 'groups':
        _setGroups(event['groups']! as List<Object?>);
      case 'my_invite_ref':
        _setRef(_optional(event['ref'], InviteRef.new));
      case 'invite':
        final id = InviteId(event['id']! as String);
        if (_announcedInvites.add(id)) {
          _invites.add(
            RoomInvite(
              id: id,
              inviter: PeerId(event['inviter']! as String),
              receivedAt: Instant(event['received_at']! as int),
            ),
          );
        }
      case 'send':
        final id = event['id']! as String;
        if (_announcedSends.add(id)) {
          final state = event['state']! as String;
          _sends.add(
            SendUpdate(
              r: SendReceipt(event['receipt']! as String),
              key: _optional(event['key'], OutboxKey.new),
              s: state == 'resend_needed' ? SendState.resendNeeded : SendState.values.byName(state),
            ),
          );
        }
      case 'inbox':
        final id = event['id']! as String;
        final delivery = InboundMessage(
          room: RoomId(event['group']! as String),
          sender: PeerId(event['sender']! as String),
          content: event['content']! as String,
          claimedAtS: event['created_at']! as int,
          messageId: event['message_id']! as String,
          seq: event['seq']! as int,
        );
        if (_consumerProbe?.call(id, delivery) == true) break;
        _inbox.putIfAbsent(id, () => delivery);
        _deliver();
    }
  }

  static Map<String, Object?> _object(Object? value) => (value! as Map<Object?, Object?>).cast<String, Object?>();
  static T? _optional<T>(Object? value, T Function(String) wrap) => value == null ? null : wrap(value as String);
  static Set<OutboxKey> _keys(Object? value) => {for (final key in value! as List<Object?>) OutboxKey(key! as String)};

  static NetFailure _failure(Object error) => switch (error) {
    SessionMessagingFailure(:final failure) => failure,
    StorageException(failure: StorageFailure.quota) => NetFailure.storageFull,
    StorageException(failure: StorageFailure.damaged) => NetFailure.storageCorrupt,
    StorageException(failure: StorageFailure.reloadRequired) => NetFailure.reloadRequired,
    _ => NetFailure.storageUnavailable,
  };

  Future<Object?> _activeCall(String method, Map<String, Object?> input) async {
    if (!_running) throw const SessionMessagingFailure(NetFailure.offline);
    return _port.call(method, input);
  }

  Future<Result<T, NetFailure>> _result<T>(Future<T> Function() run) async {
    try {
      return Ok(await run());
    } on Object catch (error) {
      return Err(_failure(error));
    }
  }

  @override
  NetworkStatus get status => _status;

  @override
  Stream<NetworkStatus> get statusChanges => _statuses.stream;

  @override
  RoomHealth health(RoomId r) => _groups[r]?.health ?? RoomHealth.missing;

  @override
  Stream<RoomId> get healthChanges => _health.stream;

  @override
  Future<Result<void, NetFailure>> retryParked(RoomId r) =>
      _result(() async => _activeCall('retry_parked', {'group': r.value}));

  @override
  InviteRef? get myInviteRef => _ref;

  @override
  Stream<void> get myInviteRefChanges => _refs.stream;

  @override
  Future<void> ensureMyInviteRefPublished(PeerPayloadToken t) async {
    if (_running) await _port.call('key_package', const {});
  }

  @override
  Future<bool> identityUsedElsewhere({required Instant since}) async =>
      _running && (await _port.call('identity_used_elsewhere', {'since_ms': since.epochMs}))! as bool;

  @override
  Future<Result<RoomId, NetFailure>> openRoomWith(PeerId peer, RoomOpTicket t, {InviteRef? onlyRef, RoomTag? tag}) =>
      _result(() async {
        final result = await _activeCall('open_room', {
          'peer': peer.hex,
          'only_ref': onlyRef?.value,
          'tag': tag?.value,
        });
        return RoomId(_object(result)['group']! as String);
      });

  @override
  Stream<RoomInvite> get invites => _invites.stream;

  @override
  Future<RoomTag?> peekInviteTag(InviteId id) async =>
      _running ? _optional(await _port.call('peek_invite', {'id': id.value}), RoomTag.new) : null;

  @override
  Future<Result<RoomId, NetFailure>> accept(InviteId id, RoomOpTicket t) => _result(() async {
    final result = await _activeCall('accept', {'id': id.value});
    return RoomId(_object(result)['group']! as String);
  });

  @override
  Future<void> ignore(InviteId id, RoomOpTicket t) async {
    await _activeCall('ignore', {'id': id.value});
  }

  @override
  Future<Result<SendReceipt, NetFailure>> send(
    RoomId room,
    PeerPayload content,
    OutboxKey key, {
    required int kind,
    required List<List<String>> tags,
    required int createdAtS,
  }) => _result(() async {
    final result = await _activeCall('send', {
      'group': room.value,
      'key': key.value,
      'text': utf8.decode(content.bytes),
      'kind': kind,
      'tags': tags,
      'created_at': createdAtS,
    });
    return SendReceipt(_object(result)['receipt']! as String);
  });

  @override
  Future<SendReceipt?> lookupReceipt(OutboxKey key) async =>
      _running ? _optional(await _port.call('lookup', {'key': key.value}), SendReceipt.new) : null;

  @override
  Stream<SendUpdate> get sendUpdates => _sends.stream;

  @override
  Future<void> dropResend(SendReceipt r) async {
    await _activeCall('drop_resend', {'receipt': r.value});
  }

  @override
  Future<Set<OutboxKey>> recall(RoomId room, Set<OutboxKey> keys, {bool allNonHello = false}) async => _running
      ? _keys(
          await _port.call('recall', {
            'group': room.value,
            'keys': [for (final key in keys) key.value],
            'all_non_hello': allNonHello,
          }),
        )
      : {};

  @override
  Future<Set<OutboxKey>> pendingOutbox(RoomId room) async {
    try {
      return _keys(await _port.call('pending', {'group': room.value}));
    } on SessionOpenFailure catch (error) {
      throw VaultException(error.failure.vaultFailureOnOpen);
    }
  }

  @override
  void attachInbox(Future<void> Function(InboundMessage) consumer) {
    _consumer = consumer;
    _deliveryFailed = false;
    _deliver();
  }

  void _deliver() {
    final generation = _generation;
    if (!_running || _consumer == null || _inbox.isEmpty || _deliveryFailed || _draining == generation) return;
    _draining = generation;
    unawaited(() async {
      try {
        while (generation == _generation && _inbox.isNotEmpty) {
          final delivery = _inbox.entries.first;
          await _consumer!(delivery.value);
          if (generation != _generation) return;
          await _port.call('ack', {'id': delivery.key});
          if (generation != _generation) return;
          _inbox.remove(delivery.key);
        }
      } on Object {
        // The browser session still retains the unacknowledged message for replay.
        if (generation == _generation) _deliveryFailed = true;
      } finally {
        if (_draining == generation) _draining = null;
      }
    }());
  }

  @override
  Future<List<RoomEntry>> rooms() async => [for (final group in _groups.values) group.room];

  @override
  Future<void> forget(RoomId r, RoomOpTicket t) async {
    await _activeCall('forget', {'group': r.value});
  }

  @override
  bool peerJoined(RoomId r) => _groups[r]?.joined ?? false;
}
