import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'fake_identity_derivation.dart';

/// One actual relay attempt, available for leakage and wire-contract assertions.
final class MemoryTransmission {
  MemoryTransmission({
    required this.sender,
    required this.peer,
    required this.room,
    required this.key,
    required this.content,
    required this.kind,
    required this.tags,
    required this.createdAtS,
  });
  final PeerId sender;
  final PeerId peer;
  final RoomId room;
  final OutboxKey key;
  final Uint8List content;
  final int kind;
  final List<List<String>> tags;
  final int createdAtS;
  String get type => (jsonDecode(utf8.decode(content)) as Map<String, dynamic>)['t'] as String;
}

/// A deterministic relay shared by any number of independent core instances.
final class MemoryRelay {
  MemoryRelay(this.clock);
  final Clock clock;
  final _endpoints = <PeerId, MemoryMessagingNetwork>{};
  final _rooms = <RoomId, _Room>{};
  final _invites = <InviteId, ({PeerId from, PeerId to, RoomId room, RoomTag? tag, int at})>{};
  final _outgoing = <_Outgoing>[];
  final _inbound = <({PeerId to, InboundMessage message})>[];
  final _copies = <PeerId, List<RecordCopy>>{};
  int _counter = 0;
  bool _flushing = false;
  bool delayDelivery = false;
  bool holdPublishing = false;

  /// Peers whose verified inbox events remain on the relay until explicitly released.
  final deliveryHeldFor = <PeerId>{};
  final List<MemoryTransmission> sent = [];
  final List<Object> inboxFailures = [];
  ({PeerId to, InboundMessage message})? _last;

  /// The same endpoint retains transport state across a core restart.
  MemoryMessagingNetwork endpoint(PeerId peer) =>
      _endpoints.putIfAbsent(peer, () => MemoryMessagingNetwork._(this, peer));
  PrivateRecordStore records(PeerId peer) => _MemoryRecords(this, peer);

  /// Injects already verified server responses, including corrupt plaintext and unanswered servers.
  void replaceRecordCopies(PeerId peer, List<RecordCopy> copies) {
    _copies[peer] = List.of(copies);
  }

  String _id() => (++_counter).toRadixString(16).padLeft(32, '0');

  /// Newest room for the pair, including a pending invitation.
  RoomId roomFor(PeerId a, PeerId b) =>
      _rooms.values.lastWhere((r) => r.members.contains(a) && r.members.contains(b)).id;

  /// Injects a verified remote Welcome, including stale times and untrusted room tags.
  ({RoomId room, InviteId id}) injectInvite(PeerId from, PeerId to, {RoomTag? tag, int? at}) {
    final room = RoomId(_id());
    final id = InviteId(_id());
    _rooms[room] = _Room(room, {from, to}, {from});
    endpoint(from)._localRooms[room] = RoomHealth.ok;
    _invites[id] = (from: from, to: to, room: room, tag: tag, at: at ?? clock.now().epochMs);
    return (room: room, id: id);
  }

  /// Attempts queued traffic. Delivery may be delayed, reversed or duplicated independently of publication.
  Future<void> flush({bool reverse = false, bool duplicate = false}) async {
    if (_flushing) return;
    _flushing = true;
    try {
      for (final entry in _invites.entries.toList()) {
        final invite = entry.value;
        final target = endpoint(invite.to);
        if (target._started && target._online && !target._announced.contains(entry.key)) {
          target._announced.add(entry.key);
          target._invites.add(RoomInvite(id: entry.key, inviter: invite.from, receivedAt: Instant(invite.at)));
        }
      }
      for (final out in _outgoing.toList()) {
        final owner = endpoint(out.tx.sender);
        if (out.terminal || !owner._started || !owner._online || holdPublishing) continue;
        out.attempted = true;
        sent.add(out.tx);
        out.terminal = true;
        owner._updates.add(SendUpdate(r: out.receipt, s: SendState.published));
        final message = InboundMessage(
          room: out.tx.room,
          sender: out.tx.sender,
          content: utf8.decode(out.tx.content),
          claimedAtS: out.tx.createdAtS,
          messageId: out.receipt.value,
          seq: int.parse(out.tx.tags.single.last),
        );
        _inbound.add((to: out.tx.peer, message: message));
        if (duplicate) _inbound.add((to: out.tx.peer, message: message));
      }
      if (delayDelivery) return;
      final batch = reverse ? _inbound.reversed.toList() : _inbound.toList();
      for (final pending in batch) {
        final target = endpoint(pending.to);
        if (!target._started ||
            !target._online ||
            deliveryHeldFor.contains(pending.to) ||
            target._consumer == null ||
            !_rooms[pending.message.room]!.joined.contains(target.peer)) {
          continue;
        }
        try {
          await target._consumer!(pending.message);
          _inbound.remove(pending);
          _last = pending;
        } catch (error) {
          inboxFailures.add(error);
        }
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> redeliverLast() async {
    if (_last != null) _inbound.add(_last!);
    await flush();
  }
}

final class _Room {
  _Room(this.id, this.members, this.joined);
  final RoomId id;
  final Set<PeerId> members;
  final Set<PeerId> joined;
}

final class _Outgoing {
  _Outgoing(this.tx, this.receipt);
  final MemoryTransmission tx;
  final SendReceipt receipt;
  bool attempted = false;
  bool terminal = false;
  bool dropped = false;
}

/// An in-memory implementation with explicit connection and room-loss injection.
final class MemoryMessagingNetwork implements MessagingNetwork {
  MemoryMessagingNetwork._(this.relay, this.peer);
  final MemoryRelay relay;
  final PeerId peer;
  bool _started = false;
  bool _online = true;
  final _localRooms = <RoomId, RoomHealth>{};
  final _closedRoomRoutes = <RoomId>{};
  final _announced = <InviteId>{};
  final _acceptedInvites = <InviteId, RoomId>{};
  void Function()? afterAccept;
  NetFailure? acceptFailure;
  final _status = StreamController<NetworkStatus>.broadcast();
  final _health = StreamController<RoomId>.broadcast();
  final _invites = StreamController<RoomInvite>.broadcast();
  final _updates = StreamController<SendUpdate>.broadcast();
  final _refs = StreamController<void>.broadcast();
  Future<void> Function(InboundMessage)? _consumer;
  InviteRef? _ref;
  NetFailure? failNextSend;
  NetFailure? openFailure;

  /// Opens that create their room and then report an undelivered Welcome, as the facade does
  /// when a relay rejected or never answered the publish.
  int welcomeFailures = 0;

  /// Whether a Welcome reported as undelivered still reached the peer through a relay that never answered.
  bool failedWelcomesArrive = false;

  /// When set, an open waits here after storing its room, as a process can stop before the caller saves the result.
  Completer<void>? openHeld;
  final _owedWelcomes = <RoomId, ({PeerId to, RoomTag? tag, int at})>{};
  Future<bool> Function(Instant)? identityCheck;
  final failPendingOutbox = <RoomId>{};
  final openAttempts = <({PeerId peer, int at, InviteRef? onlyRef, RoomTag? tag})>[];
  final List<SendReceipt> droppedResends = [];
  final List<Set<OutboxKey>> recalled = [];
  final List<MemoryTransmission> handed = [];

  /// Delivers a verified transport event, preserving the consumer's acknowledgement or rejection.
  Future<void> deliverVerified(InboundMessage message) {
    if (!_started || !_online || _consumer == null) return Future.error(StateError('inbox unavailable'));
    return _consumer!(message);
  }

  /// Stops this endpoint and closes its streams at the end of a test.
  Future<void> close() async {
    await stop();
    await Future.wait([_status.close(), _health.close(), _invites.close(), _updates.close(), _refs.close()]);
  }

  Future<SendReceipt> receiptFor(OutboxKey key) async =>
      relay._outgoing.firstWhere((v) => v.tx.sender == peer && v.tx.key == key).receipt;

  @override
  Future<SendReceipt?> lookupReceipt(OutboxKey key) async => _started
      ? relay._outgoing.where((v) => v.tx.sender == peer && v.tx.key == key && !v.dropped).firstOrNull?.receipt
      : null;

  void setOnline(bool online) {
    _online = online;
    _status.add(status);
  }

  void setRoomRouteOpen(RoomId room, bool open) {
    if (open) {
      _closedRoomRoutes.remove(room);
    } else {
      _closedRoomRoutes.add(room);
    }
    _status.add(status);
  }

  void loseRoom(RoomId room, {RoomHealth health = RoomHealth.missing}) {
    _localRooms[room] = health;
    _health.add(room);
    _status.add(status);
  }

  void update(SendReceipt receipt, SendState state, {bool identify = false}) {
    final out = relay._outgoing.firstWhere((v) => v.receipt == receipt);
    if (state == SendState.failed || state == SendState.published) out.terminal = true;
    _updates.add(
      SendUpdate(r: receipt, s: state, key: state == SendState.resendNeeded || identify ? out.tx.key : null),
    );
  }

  @override
  Future<Result<void, NetFailure>> start({
    required bool lockHeld,
    Set<PeerId> recallBeforePublish = const {},
    Set<RoomId> recallRoomsBeforePublish = const {},
  }) async {
    if (!lockHeld) return const Err(NetFailure.profileOpenElsewhere);
    for (final room in await rooms()) {
      if (recallBeforePublish.contains(room.peer) || recallRoomsBeforePublish.contains(room.id)) {
        _recall(room.id, {}, allNonHello: true);
      }
    }
    _started = true;
    _announced.clear();
    _status.add(status);
    return const Ok(null);
  }

  @override
  Future<void> stop() async {
    _started = false;
    _consumer = null;
    _status.add(status);
  }

  @override
  NetworkStatus get status => NetworkStatus(
    myOpen: _online && _started ? 1 : 0,
    roomOpen: {
      for (final room in _localRooms.keys) room: _online && _started && !_closedRoomRoutes.contains(room) ? 1 : 0,
    },
  );
  @override
  Stream<NetworkStatus> get statusChanges => _status.stream;
  @override
  RoomHealth health(RoomId r) => _localRooms[r] ?? RoomHealth.missing;
  @override
  Stream<RoomId> get healthChanges => _health.stream;
  @override
  Future<Result<void, NetFailure>> retryParked(RoomId r) async => const Ok(null);
  @override
  InviteRef? get myInviteRef => _ref;
  @override
  Stream<void> get myInviteRefChanges => _refs.stream;
  @override
  Future<void> ensureMyInviteRefPublished(PeerPayloadToken t) async {
    if (!_online || !_started) return;
    if (_ref == null) {
      _ref = InviteRef('${relay._id()}${relay._id()}');
      _refs.add(null);
    }
  }

  @override
  Future<bool> identityUsedElsewhere({required Instant since}) async => await identityCheck?.call(since) ?? false;
  @override
  Future<Result<RoomId, NetFailure>> openRoomWith(
    PeerId other,
    RoomOpTicket t, {
    InviteRef? onlyRef,
    RoomTag? tag,
  }) async {
    openAttempts.add((peer: other, at: relay.clock.now().epochMs, onlyRef: onlyRef, tag: tag));
    if (openFailure != null) return Err(openFailure!);
    if (!_online || !_started) return const Err(NetFailure.offline);
    final target = relay.endpoint(other);
    if (target.myInviteRef == null) return const Err(NetFailure.peerInviteRefNotFound);
    if (onlyRef != null && onlyRef != target.myInviteRef) return const Err(NetFailure.peerInviteRefInvalid);
    // Like the facade, the room and its owed Welcome are stored before the Welcome is published.
    final room = RoomId(relay._id());
    relay._rooms[room] = _Room(room, {peer, other}, {peer});
    _localRooms[room] = RoomHealth.ok;
    _createdRooms++;
    _owedWelcomes[room] = (to: other, tag: tag, at: relay.clock.now().epochMs);
    _status.add(status);
    if (openHeld case final held?) await held.future;
    if (welcomeFailures > 0) {
      welcomeFailures--;
      if (failedWelcomesArrive) _publishWelcome(room);
      return const Err(NetFailure.inviteNotDelivered);
    }
    _publishWelcome(room);
    return Ok(room);
  }

  /// Rooms, each with one Welcome, that this endpoint has created through [openRoomWith].
  int get createdRooms => _createdRooms;
  int _createdRooms = 0;

  void _publishWelcome(RoomId room) {
    final welcome = _owedWelcomes.remove(room);
    if (welcome == null) return;
    relay._invites[InviteId(relay._id())] = (from: peer, to: welcome.to, room: room, tag: welcome.tag, at: welcome.at);
  }

  @override
  Stream<RoomInvite> get invites => _invites.stream;
  @override
  Future<RoomTag?> peekInviteTag(InviteId id) async => relay._invites[id]?.tag;
  @override
  Future<Result<RoomId, NetFailure>> accept(InviteId id, RoomOpTicket t) async {
    final failure = acceptFailure;
    if (failure != null) return Err(failure);
    final accepted = _acceptedInvites[id];
    if (accepted != null) return Ok(accepted);
    final invite = relay._invites[id];
    if (invite == null || invite.to != peer) return const Err(NetFailure.inviteExpired);
    relay._rooms[invite.room]!.joined.add(peer);
    _localRooms[invite.room] = RoomHealth.ok;
    relay._invites.remove(id);
    _acceptedInvites[id] = invite.room;
    afterAccept?.call();
    _status.add(status);
    return Ok(invite.room);
  }

  @override
  Future<void> ignore(InviteId id, RoomOpTicket t) async {
    relay._invites.remove(id);
  }

  @override
  Future<Result<SendReceipt, NetFailure>> send(
    RoomId room,
    PeerPayload content,
    OutboxKey key, {
    required int kind,
    required List<List<String>> tags,
    required int createdAtS,
  }) async {
    final previous = relay._outgoing.where((v) => v.tx.sender == peer && v.tx.key == key);
    if (previous.isNotEmpty) return Ok(previous.first.receipt);
    final failure = failNextSend;
    failNextSend = null;
    if (failure != null) return Err(failure);
    if (health(room) == RoomHealth.missing) return const Err(NetFailure.roomMissing);
    final other = relay._rooms[room]!.members.firstWhere((v) => v != peer);
    final tx = MemoryTransmission(
      sender: peer,
      peer: other,
      room: room,
      key: key,
      content: Uint8List.fromList(content.bytes),
      kind: kind,
      tags: [for (final tag in tags) List.unmodifiable(tag)],
      createdAtS: createdAtS,
    );
    handed.add(tx);
    final out = _Outgoing(tx, SendReceipt(relay._id()));
    relay._outgoing.add(out);
    return Ok(out.receipt);
  }

  @override
  Stream<SendUpdate> get sendUpdates => _updates.stream;
  @override
  Future<void> dropResend(SendReceipt r) async {
    droppedResends.add(r);
    for (final out in relay._outgoing.where((v) => v.receipt == r)) {
      out.terminal = true;
      out.dropped = true;
    }
  }

  @override
  Future<Set<OutboxKey>> recall(RoomId room, Set<OutboxKey> keys, {bool allNonHello = false}) async =>
      _started ? _recall(room, keys, allNonHello: allNonHello) : {};

  Set<OutboxKey> _recall(RoomId room, Set<OutboxKey> keys, {required bool allNonHello}) {
    final removed = <OutboxKey>{};
    for (final out in relay._outgoing) {
      if (out.tx.sender == peer &&
          out.tx.room == room &&
          (allNonHello ? !out.tx.key.isHello : keys.contains(out.tx.key)) &&
          !out.attempted &&
          !out.terminal) {
        out.terminal = true;
        out.dropped = true;
        removed.add(out.tx.key);
      }
    }
    if (keys.isNotEmpty || removed.isNotEmpty) recalled.add(allNonHello ? removed : Set.of(keys));
    return removed;
  }

  @override
  Future<Set<OutboxKey>> pendingOutbox(RoomId room) async {
    if (failPendingOutbox.contains(room)) throw const StorageException(StorageFailure.damaged);
    return {
      for (final out in relay._outgoing)
        if (out.tx.sender == peer && out.tx.room == room && !out.terminal) out.tx.key,
    };
  }

  @override
  void attachInbox(Future<void> Function(InboundMessage) consumer) {
    _consumer = consumer;
  }

  @override
  Future<List<RoomEntry>> rooms() async => [
    for (final room in _localRooms.keys)
      RoomEntry(id: room, peer: relay._rooms[room]!.members.firstWhere((v) => v != peer)),
  ];
  @override
  Future<void> forget(RoomId r, RoomOpTicket t) async {
    _owedWelcomes.remove(r);
    _localRooms.remove(r);
    _closedRoomRoutes.remove(r);
  }

  @override
  bool peerJoined(RoomId r) => relay._rooms[r]?.joined.length == 2;
}

const _listServers = {
  'wss://relay.coinos.io',
  'wss://relay.primal.net',
  'wss://purplerelay.com',
  'wss://relay.nostr.net',
};

final class _RecordIdentity implements RecordIdentity {
  _RecordIdentity(this.peer);
  final PeerId peer;
  bool disposed = false;
  @override
  Future<void> forget() async {
    disposed = true;
  }
}

final class _MemoryRecords implements PrivateRecordStore, BackupFileCodec {
  _MemoryRecords(this.relay, this.peer);
  static const _backupFormat = 'ilchon-contact-list-backup';
  final MemoryRelay relay;
  final PeerId peer;
  @override
  Future<RecordIdentity> deriveRecordIdentity(String words) async {
    final result = await FakeIdentityDerivation().pubkeyOf(words);
    if (result case Ok<String, IdentityFailure>(:final value)) return _RecordIdentity(PeerId(value));
    throw const FormatException('bad-words');
  }

  @override
  Future<List<RecordCopy>> fetchRecords() async =>
      relay._copies[peer] ?? [for (final url in _listServers) RecordCopy(url: url, answered: true)];
  @override
  Future<Uint8List?> fetchRecordsFor(RecordIdentity handle) async {
    final id = handle as _RecordIdentity;
    if (id.disposed) throw StateError('closed identity');
    final copies = relay._copies[id.peer];
    if (copies == null) return null;
    if (!copies.any((c) => c.answered)) throw const RecordStoreException(RecordFailure.network);
    final withBody = copies
        .where((c) => c.answered && c.body != null && (c.createdAtS ?? 0) <= relay.clock.now().epochMs ~/ 1000 + 86400)
        .toList();
    if (withBody.isEmpty) return null;
    withBody.sort((a, b) {
      final byTime = (b.createdAtS ?? 0).compareTo(a.createdAtS ?? 0);
      if (byTime != 0) return byTime;
      final ab = a.body!;
      final bb = b.body!;
      for (var i = 0; i < ab.length && i < bb.length; i++) {
        if (ab[i] != bb[i]) return bb[i].compareTo(ab[i]);
      }
      return bb.length.compareTo(ab.length);
    });
    final body = withBody.first.body!;
    if (body.length != 32768) throw const RecordStoreException(RecordFailure.corrupt);
    return Uint8List.fromList(body);
  }

  @override
  Future<Set<String>> publishRecords(Uint8List payload, int createdAtS, Set<String> to) async {
    if (payload.length != 32768 || !to.every(_listServers.contains)) throw const FormatException('bad-input');
    final old = relay._copies[peer]?.first.createdAtS ?? -1;
    if (createdAtS <= old) throw const FormatException('stale-record');
    relay._copies[peer] = [
      for (final url in to)
        RecordCopy(url: url, answered: true, body: Uint8List.fromList(payload), createdAtS: createdAtS),
    ];
    return Set.of(to);
  }

  @override
  Future<String> exportBackupFile(Uint8List payload, int createdAtS) async {
    if (payload.length > 32768) throw const RecordStoreException(RecordFailure.tooLarge);
    final padded = Uint8List(32768)..fillRange(0, 32768, 0x20);
    padded.setRange(0, payload.length, payload);
    return jsonEncode({
      'v': 1,
      'format': _backupFormat,
      'peer': peer.hex,
      'createdAtS': createdAtS,
      'payload': base64Url.encode(padded).replaceAll('=', ''),
    });
  }

  @override
  Future<Uint8List> openBackupFile(String fileText) => _openFileForPeer(peer.hex, fileText);

  @override
  Future<Uint8List> openBackupFileFor(RecordIdentity identity, String fileText) {
    final id = identity as _RecordIdentity;
    if (id.disposed) throw const RecordStoreException(RecordFailure.notAllowed);
    return _openFileForPeer(id.peer.hex, fileText);
  }

  Future<Uint8List> _openFileForPeer(String expectedPeer, String fileText) async {
    try {
      final raw = jsonDecode(fileText);
      if (raw is! Map<String, Object?> ||
          raw['v'] != 1 ||
          raw['format'] != _backupFormat ||
          raw['peer'] != expectedPeer ||
          raw['payload'] is! String) {
        throw const RecordStoreException(RecordFailure.corrupt);
      }
      final bytes = base64Url.decode(base64Url.normalize(raw['payload']! as String));
      if (bytes.length != 32768) throw const RecordStoreException(RecordFailure.corrupt);
      return Uint8List.fromList(bytes);
    } on RecordStoreException {
      rethrow;
    } catch (_) {
      throw const RecordStoreException(RecordFailure.corrupt);
    }
  }
}
