@Tags(['host-unit'])
library;

import 'dart:convert';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/testing.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'host_test.dart' show send;

const joinedRoom = RoomId('cd');
final welcomeId = InviteId(hexId(90));

JsonMap savedMeta(List<KvOp> ops) =>
    jsonDecode(utf8.decode(ops.whereType<Put>().singleWhere((op) => op.key == 'mdk/meta').value)) as JsonMap;

List<ObligationView> savedObligations(List<KvOp> ops) {
  final snapshot = ops.whereType<Put>().singleWhere((op) => op.key == 'mdk/state').value;
  final state = jsonDecode(utf8.decode(snapshot.skip(26).toList())) as JsonMap;
  return (state['obligations']! as List).cast<JsonMap>().map(ObligationView.fromJson).toList();
}

Future<void> receiveWelcome(Rig r, NostrEvent event) async {
  final invites = <RoomInvite>[];
  final sub = r.network.invites.listen(invites.add);
  try {
    r.pool.emit(RelayReceived(relay, 'welcome', event));
    await r.settle();
    expect(invites.map((invite) => invite.id), [InviteId(event.id)]);
  } finally {
    await sub.cancel();
  }
}

Future<void> restart(Rig r) async {
  await r.network.stop();
  r.fresh();
  expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
  await r.settle();
}

Future<Result<RoomId, NetFailure>> openWithWelcome(
  Rig r,
  NostrEvent keyPackage, {
  InviteRef? onlyRef,
  RoomOpTicket? ticket,
}) {
  r.pool.reads.addAll([
    RelayRead([
      NostrEvent.fromJson(
        event(
          80,
          kind: 10002,
          pubkey: peer,
          tags: [
            ['r', relay2],
          ],
        ),
      ),
    ], completed: true),
    RelayRead([keyPackage], completed: true),
    RelayRead([
      NostrEvent.fromJson(
        event(
          81,
          kind: 10050,
          pubkey: peer,
          tags: [
            ['relay', relay],
          ],
        ),
      ),
    ], completed: true),
  ]);
  return r.network.openRoomWith(
    const PeerId(peer),
    ticket ?? mintRoomOpTicketForTest(),
    onlyRef: onlyRef,
    tag: const RoomTag('tag'),
  );
}

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.dispose());

  test('channel-reset startup forgets existing rooms and keeps unrelated records', () async {
    await r.start();
    expect(await r.network.rooms(), isNotEmpty);
    await r.put('unrelated', {'retained': true});
    await r.network.stop();

    r.fresh(resetChannelsOnStart: true);
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    expect(await r.network.rooms(), isEmpty);
    expect(await r.json('unrelated'), {'retained': true});

    await restart(r);
    expect(await r.network.rooms(), isEmpty);
  });

  test('T-ROOM-01 openRoomWith persists the stable room and signed welcome before publication', () async {
    r.factory.initial['rooms'] = <JsonMap>[];
    r.factory.injected['room_create'] = [
      {...delivered(82), 'room_id': joinedRoom.value},
    ];
    await r.start();
    r.pool.open.add(relay);
    final keyPackage = NostrEvent.fromJson(event(83, kind: 30443, pubkey: peer));
    final writesBefore = r.kv.opLog.length;
    List<List<KvOp>>? writesAtPublish;
    r.pool.onPublish = (_, _) => writesAtPublish = r.kv.opLog.skip(writesBefore).toList();
    var returned = false;
    final opening = openWithWelcome(r, keyPackage, onlyRef: InviteRef(keyPackage.id)).then((result) {
      returned = true;
      return result;
    });
    await r.settle();

    final (target, welcome) = r.pool.published.single;
    expect(target, relay);
    expect(welcome.kind, 1059);
    expect(returned, isFalse);
    expect(await r.network.rooms(), [const RoomEntry(id: joinedRoom, peer: PeerId(peer))]);
    expect(r.network.health(joinedRoom), RoomHealth.ok);
    expect(r.network.peerJoined(joinedRoom), isFalse);
    expect(r.pool.subscriptions.where((sub) => (sub.$3['kinds']! as List).contains(445)).map((sub) => sub.$1), [relay]);
    final create = r.factory.calls.singleWhere((call) => call.$1 == 'room_create').$2;
    expect(create['members_kp_events'], [keyPackage.fields]);
    expect(create['inbox_targets'], {
      peer: [relay],
    });
    expect(create['description'], 'tag');
    final transaction = writesAtPublish!.firstWhere(
      (ops) => ops.whereType<Put>().any((op) => op.key.startsWith('mdk/fx/')),
    );
    final duty = savedObligations(transaction).singleWhere((row) => row.kind == 'welcome');
    expect(duty.roomId, joinedRoom.value);
    expect(duty.event.fields, welcome.fields);
    final meta = savedMeta(transaction);
    expect(meta['catchup'], {joinedRoom.value: 0});
    expect(meta['epoch_since'], {joinedRoom.value: r.clock.now().epochMs ~/ 1000});

    r.pool.emit(RelayOk(target, welcome.id, true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 20));
    expect(await opening, const Ok<RoomId, NetFailure>(joinedRoom));
  });

  test('openRoomWith keeps the welcome durable when delivery times out', () async {
    await r.start();
    final opening = openWithWelcome(r, NostrEvent.fromJson(event(83, kind: 30443, pubkey: peer)));
    await r.settle();
    expect(r.pool.published, isEmpty);
    await r.clock.advance(const Duration(seconds: 20));
    expect(await opening, const Err<RoomId, NetFailure>(NetFailure.inviteNotDelivered));

    await restart(r);
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.published.single.$2.kind, 1059);
    expect(r.factory.calls.where((call) => call.$1 == 'room_create'), hasLength(1));
  });

  test('openRoomWith replays the saved room and Welcome with the same ticket after interruption', () async {
    final fault = CrashKv(r.kv);
    r.hostStore = fault;
    await r.start();
    final ticket = mintRoomOpTicketForTest();
    final keyPackage = NostrEvent.fromJson(event(83, kind: 30443, pubkey: peer));
    fault.after = (ops) => ops.whereType<Put>().any((op) => op.key == 'mdk/state');

    expect(await openWithWelcome(r, keyPackage, ticket: ticket), isA<Err<RoomId, NetFailure>>());
    expect(r.pool.published, isEmpty);
    final saved = savedObligations(r.kv.opLog.last).singleWhere((row) => row.kind == 'welcome');

    await restart(r);
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final (target, gift) = r.pool.published.single;
    expect(gift.fields, saved.event.fields);
    final replay = r.network.openRoomWith(const PeerId(peer), ticket, tag: const RoomTag('tag'));
    await r.settle();
    r.pool.emit(RelayOk(target, gift.id, true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 20));
    expect(await replay, const Ok<RoomId, NetFailure>(joinedRoom));
    expect(savedObligations(r.kv.opLog.last).where((row) => row.kind == 'welcome'), isEmpty);

    await restart(r);
    expect(
      await r.network.openRoomWith(const PeerId(peer), ticket, tag: const RoomTag('tag')),
      const Ok<RoomId, NetFailure>(joinedRoom),
    );
    expect((await r.network.rooms()).map((room) => room.id), [const RoomId('ab'), joinedRoom]);
    expect(r.pool.published, hasLength(1));
    expect(r.factory.calls.where((call) => call.$1 == 'room_create'), hasLength(1));
  });

  test('openRoomWith resumes publication if the saved creation did not reach the relay', () async {
    final fault = CrashKv(r.kv);
    r.hostStore = fault;
    await r.start();
    r.pool.open.add(relay);
    final ticket = mintRoomOpTicketForTest();
    final keyPackage = NostrEvent.fromJson(event(83, kind: 30443, pubkey: peer));
    fault.after = (ops) => ops.whereType<Put>().any((op) => op.key == 'mdk/state');

    expect(await openWithWelcome(r, keyPackage, ticket: ticket), isA<Err<RoomId, NetFailure>>());
    expect(r.pool.published, isEmpty);
    final saved = savedObligations(r.kv.opLog.last).singleWhere((row) => row.kind == 'welcome');

    final replay = r.network.openRoomWith(const PeerId(peer), ticket, tag: const RoomTag('tag'));
    await r.settle();
    expect(r.pool.published.map((publication) => publication.$2.fields), [saved.event.fields]);
    r.pool.emit(RelayOk(relay, saved.event.id, true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 20));
    expect(await replay, const Ok<RoomId, NetFailure>(joinedRoom));
    expect(r.factory.calls.where((call) => call.$1 == 'room_create'), hasLength(1));
  });

  test('accept joins once and returns the saved room for repeated and duplicate welcomes', () async {
    await r.start();
    final gift = NostrEvent.fromJson(event(90, kind: 1059));
    await receiveWelcome(r, gift);
    final ticket = mintRoomOpTicketForTest();
    expect(await r.network.accept(welcomeId, ticket), const Ok<RoomId, NetFailure>(joinedRoom));
    await r.settle();
    expect(r.network.peerJoined(joinedRoom), isTrue);
    await restart(r);

    final writes = r.kv.writeLog.length;
    expect(await r.network.accept(welcomeId, ticket), const Ok<RoomId, NetFailure>(joinedRoom));
    expect(
      await r.network.accept(InviteId(hexId(91)), ticket),
      const Err<RoomId, NetFailure>(NetFailure.inviteExpired),
    );
    expect(r.kv.writeLog, hasLength(writes));

    final duplicate = NostrEvent.fromJson(event(92, kind: 1059));
    await receiveWelcome(r, duplicate);
    expect(await r.network.accept(InviteId(duplicate.id), ticket), const Ok<RoomId, NetFailure>(joinedRoom));
    expect(await r.kv.keys(prefix: 'mdk/inv/'), isEmpty);
    expect(r.factory.calls.where((call) => call.$1 == 'welcome_join'), hasLength(1));
    expect(r.factory.calls.where((call) => call.$1 == 'room_self_update'), hasLength(1));
  });

  test('accept maps a missing key package to inviteExpired without consuming the welcome', () async {
    await r.start();
    await receiveWelcome(r, NostrEvent.fromJson(event(90, kind: 1059)));
    r.factory.errors['welcome_join'] = ['kp_gone'];
    final writes = r.kv.writeLog.length;
    expect(
      await r.network.accept(welcomeId, mintRoomOpTicketForTest()),
      const Err<RoomId, NetFailure>(NetFailure.inviteExpired),
    );
    expect(await r.kv.keys(prefix: 'mdk/inv/'), ['mdk/inv/${welcomeId.value}']);
    expect(r.kv.writeLog, hasLength(writes));
    expect(r.network.health(joinedRoom), RoomHealth.missing);
  });

  test('accept retries the same transient Welcome join after the virtual delay', () async {
    await r.start();
    await receiveWelcome(r, NostrEvent.fromJson(event(90, kind: 1059)));
    r.factory.errors['welcome_join'] = ['transient'];
    final joining = r.network.accept(welcomeId, mintRoomOpTicketForTest());
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 999));
    expect(r.factory.calls.where((call) => call.$1 == 'welcome_join'), hasLength(1));
    expect(await r.kv.keys(prefix: 'mdk/inv/'), ['mdk/inv/${welcomeId.value}']);
    await r.clock.advance(const Duration(milliseconds: 1));
    expect(await joining, const Ok<RoomId, NetFailure>(joinedRoom));
    final attempts = r.factory.calls.where((call) => call.$1 == 'welcome_join').map((call) => call.$2).toList();
    expect(attempts, hasLength(2));
    expect(attempts.last, attempts.first);
    expect(await r.kv.keys(prefix: 'mdk/inv/'), isEmpty);
  });

  test('startup clears a permanent self-update failure without failing the accepted room', () async {
    await r.start();
    await receiveWelcome(r, NostrEvent.fromJson(event(90, kind: 1059)));
    r.factory.errors['room_self_update'] = ['unknown_room', 'unknown_room'];
    expect(await r.network.accept(welcomeId, mintRoomOpTicketForTest()), const Ok<RoomId, NetFailure>(joinedRoom));
    await r.network.stop();

    final meta = await r.json('mdk/meta');
    expect(meta['self_update_owed'], isEmpty);
    expect(meta['self_update_failure'], 'unknown_room');
    meta['self_update_owed'] = [joinedRoom.value];
    meta.remove('self_update_failure');
    await r.put('mdk/meta', meta);
    r.fresh();
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    expect((await r.json('mdk/meta'))['self_update_owed'], isEmpty);
    expect((await r.json('mdk/meta'))['self_update_failure'], 'unknown_room');
    expect(r.network.peerJoined(joinedRoom), isTrue);
    await restart(r);
    expect(r.factory.calls.where((call) => call.$1 == 'room_self_update'), hasLength(2));
  });

  test('startup leaves an unreadable room self-update owed without calling the facade', () async {
    await r.start();
    await receiveWelcome(r, NostrEvent.fromJson(event(90, kind: 1059)));
    r.factory.errors['room_self_update'] = ['room_busy'];
    expect(await r.network.accept(welcomeId, mintRoomOpTicketForTest()), const Ok<RoomId, NetFailure>(joinedRoom));
    r.factory.hydration.add(joinedRoom.value);
    r.factory.calls.clear();
    await restart(r);

    expect(r.network.health(joinedRoom), RoomHealth.unreadable);
    expect((await r.json('mdk/meta'))['self_update_owed'], [joinedRoom.value]);
    expect(r.factory.calls.where((call) => call.$1 == 'room_self_update'), isEmpty);
  });

  test('quota pruning does not announce an accepted Welcome again', () async {
    await r.start();
    final gift = NostrEvent.fromJson(event(90, kind: 1059));
    await receiveWelcome(r, gift);
    expect(await r.network.accept(welcomeId, mintRoomOpTicketForTest()), const Ok<RoomId, NetFailure>(joinedRoom));
    await r.settle();
    r.clock.setWallClock(Instant(r.clock.now().epochMs + const Duration(days: 5).inMilliseconds));
    r.kv.failNextWrite(failure: StorageFailure.quota);
    expect(await send(r), const Err<SendReceipt, NetFailure>(NetFailure.storageFull));
    await r.clock.advance(const Duration(seconds: 60));
    await r.settle();
    expect(await r.kv.get('mdk/seen/${gift.id}'), isNull);

    final replayed = <RoomInvite>[];
    final sub = r.network.invites.listen(replayed.add);
    addTearDown(sub.cancel);
    r.pool.emit(RelayReceived(relay, 'welcome', gift));
    await r.settle();
    expect(replayed, isEmpty);
    expect(await r.kv.keys(prefix: 'mdk/inv/'), isEmpty);
  });

  for (final failure in ['room_busy', 'transient']) {
    test('H21 accept saves the join and self-update debt together on $failure', () async {
      r.factory.generatePackageRequests = true;
      await r.start();
      r.pool.emit(const RelayOpened(relay));
      await r.settle();
      r.pool.emit(RelayOk(relay, r.pool.published.single.$2.id, true, ''));
      await r.settle();
      expect((await r.json('mdk/meta'))['kp'], containsPair('rotation_owed', false));
      r.pool.emit(const RelayDisconnected(relay));
      await r.settle();

      final gift = NostrEvent.fromJson(event(90, kind: 1059));
      await receiveWelcome(r, gift);
      final inviteKey = 'mdk/inv/${gift.id}';
      final writes = r.kv.opLog.length;
      r.factory.errors['room_self_update'] = [failure];
      expect(await r.network.accept(welcomeId, mintRoomOpTicketForTest()), const Ok<RoomId, NetFailure>(joinedRoom));
      await r.settle();
      final transaction = r.kv.opLog.skip(writes).single;
      expect(transaction.whereType<Put>().map((op) => op.key), contains('mdk/state'));
      expect(transaction.whereType<Del>().map((op) => op.key), [inviteKey]);
      final meta = savedMeta(transaction);
      expect(meta['self_update_owed'], [joinedRoom.value]);
      expect(meta['accepted_welcome'], {gift.id: joinedRoom.value});
      expect(meta['kp'], containsPair('rotation_owed', true));
      expect(r.network.health(joinedRoom), RoomHealth.ok);

      if (failure == 'room_busy') {
        await restart(r);
      } else {
        r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.visible));
        await r.settle();
      }
      expect((await r.json('mdk/meta'))['self_update_owed'], isEmpty);
      expect(r.network.health(joinedRoom), RoomHealth.sending);
      expect(r.factory.calls.where((call) => call.$1 == 'welcome_join'), hasLength(1));
    });
  }

  for (final failure in ['internal', 'closed']) {
    test('H21 H16 accept restores the previous snapshot when self-update returns $failure', () async {
      await r.start();
      final gift = NostrEvent.fromJson(event(90, kind: 1059));
      await receiveWelcome(r, gift);
      final snapshot = await r.kv.get('mdk/state');
      final writes = r.kv.writeLog.length;
      final engines = r.factory.engines.length;
      r.factory.errors['room_self_update'] = [failure];
      final ticket = mintRoomOpTicketForTest();
      expect(await r.network.accept(welcomeId, ticket), const Err<RoomId, NetFailure>(NetFailure.storageUnavailable));
      expect(await r.kv.get('mdk/state'), snapshot);
      expect(r.kv.writeLog, hasLength(writes));
      expect(r.factory.engines, hasLength(engines + 1));
      expect(await r.network.rooms(), [const RoomEntry(id: RoomId('ab'), peer: PeerId(peer))]);
      expect(await r.kv.keys(prefix: 'mdk/inv/'), ['mdk/inv/${gift.id}']);
      expect((await r.json('mdk/meta'))['self_update_owed'], isEmpty);
      expect((await r.json('mdk/meta'))['accepted_welcome'], isEmpty);
      expect(r.pool.published, isEmpty);
      expect(await r.network.accept(welcomeId, ticket), const Ok<RoomId, NetFailure>(joinedRoom));
    });
  }

  test('ignore deletes only its welcome and an absent invite requires no write', () async {
    await r.start();
    final ignored = NostrEvent.fromJson(event(90, kind: 1059));
    final keep = NostrEvent.fromJson(event(91, kind: 1059));
    await receiveWelcome(r, ignored);
    await receiveWelcome(r, keep);
    final snapshot = await r.kv.get('mdk/state');
    final meta = await r.json('mdk/meta');
    r.factory.calls.clear();
    final ticket = mintRoomOpTicketForTest();
    await r.network.ignore(welcomeId, ticket);
    expect(r.kv.writeLog.last, isNot(contains('mdk/state')));
    final writes = r.kv.writeLog.length;
    await r.network.ignore(welcomeId, ticket);
    expect(r.kv.writeLog, hasLength(writes));
    expect(await r.kv.keys(prefix: 'mdk/inv/'), ['mdk/inv/${keep.id}']);
    expect(await r.kv.get('mdk/state'), snapshot);
    expect(await r.json('mdk/meta'), meta);
    expect(
      r.factory.calls.where((call) => ['welcome_preview', 'welcome_join', 'room_self_update'].contains(call.$1)),
      isEmpty,
    );
    expect(r.pool.published, isEmpty);
  });

  test('forget closes the live group subscription after catchup completes', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final group = r.pool.subscriptions.singleWhere((sub) => (sub.$3['kinds']! as List).contains(445));
    r.pool.emit(RelayEose(relay, group.$2));
    await r.settle();

    await r.network.forget(const RoomId('ab'), mintRoomOpTicketForTest());
    expect(r.pool.unsubscriptions, contains((relay, group.$2)));
    r.pool.emit(RelayEose(relay, group.$2));
    await r.settle();
    expect((await r.json('mdk/meta'))['catchup'], isEmpty);
  });

  test('thirty late events for a forgotten room leave the other room parks intact after restart', () async {
    final otherGroup = hexId(200);
    r.factory.initial['rooms'] = [
      room(),
      {...room(id: joinedRoom.value), 'nostr_group_id': otherGroup},
    ];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final group = r.pool.subscriptions.singleWhere((sub) => (sub.$3['#h'] as List?)?.contains(peer) ?? false);
    await r.network.forget(const RoomId('ab'), mintRoomOpTicketForTest());
    await r.network.stop();

    final keep = <String>[];
    for (var i = 0; i < 256; i++) {
      final parked = event(
        1000 + i,
        tags: [
          ['h', otherGroup],
        ],
      );
      final key = 'mdk/park/${parked['id']}';
      keep.add(key);
      await r.put(key, {'event': parked, 'code': 'transient', 'tries': 8, 'parked_ms': r.clock.now().epochMs});
    }
    r.fresh();
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    await r.clock.advance(const Duration(seconds: 1));
    for (var i = 0; i < 30; i++) {
      final late = NostrEvent.fromJson(event(300 + i));
      r.factory.dispositions[late.id] = 'ignored:unknown_group';
      r.pool.emit(RelayReceived(relay, group.$2, late));
    }
    await r.settle();

    expect(await r.kv.keys(prefix: 'mdk/park/'), unorderedEquals(keep));
    expect(await r.kv.keys(prefix: 'mdk/in/'), isEmpty);
    for (var i = 0; i < 30; i++) {
      expect(await r.kv.get('mdk/seen/${hexId(300 + i)}'), isNotNull);
    }
  });

  test('T-ROOM-10 forget atomically removes room records and leaves other rooms intact', () async {
    const forgotten = RoomId('ab');
    final otherGroup = hexId(200);
    r.factory.initial['rooms'] = [
      room(),
      {...room(id: joinedRoom.value), 'nostr_group_id': otherGroup},
    ];
    await r.start();
    final unrelated = NostrEvent.fromJson(
      event(
        72,
        kind: 1059,
        tags: [
          ['h', peer],
        ],
      ),
    );
    await receiveWelcome(r, unrelated);
    await r.network.stop();

    final meta = await r.json('mdk/meta');
    const byRoom = ['catchup', 'refetch', 'epoch_since', 'sub_since'];
    for (final key in byRoom) {
      meta[key] = {forgotten.value: 100, joinedRoom.value: 200};
    }
    final stall = {'epoch': 1, 'count': 1, 'first_ms': r.clock.now().epochMs, 'refetches': 0, 'last_refetch_ms': null};
    meta['stall'] = {forgotten.value: stall, joinedRoom.value: stall};
    meta['unreadable'] = [forgotten.value, joinedRoom.value];
    meta['self_update_owed'] = [forgotten.value, joinedRoom.value];
    meta['accepted_welcome'] = {hexId(70): forgotten.value, hexId(71): joinedRoom.value};
    r.factory.busyUpdate = true;
    await r.put('mdk/meta', meta);

    final removed = <String>[];
    final kept = ['mdk/inv/${unrelated.id}'];
    for (final (id, group, base, keys) in [(forgotten, peer, 100, removed), (joinedRoom, otherGroup, 200, kept)]) {
      final input = event(
        base,
        tags: [
          ['h', group],
        ],
      );
      final parked = event(
        base + 1,
        tags: [
          ['h', group],
        ],
      );
      final receipt = hexId(base + 2);
      final records = <String, JsonMap>{
        'mdk/in/${input['id']}': {
          'event': input,
          'relay': relay,
          'first_ms': r.clock.now().epochMs,
          'tries': 1,
          'last_code': 'transient',
          'retry_ms': r.clock.now().epochMs + 1000,
        },
        'mdk/park/${parked['id']}': {
          'event': parked,
          'code': 'transient',
          'tries': 8,
          'parked_ms': r.clock.now().epochMs,
        },
        'mdk/fx/${hexId(base)}': {...delivered(base), 'room_id': id.value},
        'mdk/fx/${hexId(base + 1)}': {'id': 'resend:$base', 'type': 'resendNeeded', 'receipt': receipt},
        'mdk/own/$receipt': {
          'room_id': id.value,
          'receipt': receipt,
          'client_msg_id': '$base',
          'status': 'resend_owed',
        },
      };
      keys.addAll(records.keys);
      for (final record in records.entries) {
        await r.put(record.key, record.value);
      }
    }
    r.fresh();
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    expect(await r.kv.keys(), containsAll([...removed, ...kept]));
    final writes = r.kv.opLog.length;
    final calls = r.factory.calls.length;
    await r.network.forget(forgotten, mintRoomOpTicketForTest());

    final transaction = r.kv.opLog.skip(writes).single;
    expect(transaction.whereType<Del>().map((op) => op.key), unorderedEquals(removed));
    expect(transaction.whereType<Put>().map((op) => op.key), contains('mdk/state'));
    final saved = savedMeta(transaction);
    for (final key in [...byRoom, 'stall']) {
      expect((saved[key]! as JsonMap).keys, [joinedRoom.value], reason: key);
    }
    expect(saved['unreadable'], [joinedRoom.value]);
    expect(saved['self_update_owed'], [joinedRoom.value]);
    expect(saved['accepted_welcome'], {hexId(71): joinedRoom.value});
    expect(await r.kv.keys(), containsAll(kept));
    final mutations = r.factory.calls
        .skip(calls)
        .where((call) => ['room_forget', 'commit_refusals_ack'].contains(call.$1));
    expect(mutations.map((call) => call.$1), ['room_forget', 'commit_refusals_ack']);
    expect(mutations.map((call) => call.$2['room_id']), [forgotten.value, forgotten.value]);
    await restart(r);
    expect((await r.network.rooms()).map((room) => room.id), [joinedRoom]);
    expect(
      await r.network.accept(InviteId(hexId(70)), mintRoomOpTicketForTest()),
      const Err<RoomId, NetFailure>(NetFailure.inviteExpired),
    );
  });

  test(
    'CP-18 a restart after the accept write publishes the saved self-update and makes the creator see the join',
    () async {
      final creator = Rig();
      addTearDown(creator.dispose);
      creator.factory.initial['rooms'] = <JsonMap>[];
      await creator.start();
      creator.pool.open.add(relay);
      final opening = openWithWelcome(creator, NostrEvent.fromJson(event(83, kind: 30443, pubkey: peer)));
      await creator.settle();
      final (target, gift) = creator.pool.published.single;
      creator.pool.emit(RelayOk(target, gift.id, true, ''));
      await creator.settle();
      await creator.clock.advance(const Duration(milliseconds: 20));
      expect(await opening, const Ok<RoomId, NetFailure>(joinedRoom));
      expect(creator.network.peerJoined(joinedRoom), isFalse);

      final fault = CrashKv(r.kv);
      r.hostStore = fault;
      r.identity.publicKey = peer;
      r.identity.welcomeSender = me;
      r.factory.initial['rooms'] = <JsonMap>[];
      await r.start();
      await receiveWelcome(r, gift);
      r.pool.open.add(relay);
      final inviteKey = 'mdk/inv/${gift.id}';
      fault.after = (ops) => ops.whereType<Del>().any((op) => op.key == inviteKey);
      final writes = r.kv.opLog.length;
      final ticket = mintRoomOpTicketForTest();
      expect(await r.network.accept(InviteId(gift.id), ticket), isA<Err<RoomId, NetFailure>>());
      expect(r.pool.published, isEmpty);
      final transaction = r.kv.opLog.skip(writes).single;
      final duty = savedObligations(transaction).singleWhere((row) => row.kind == 'commit');
      expect(duty.roomId, joinedRoom.value);
      expect(savedMeta(transaction)['accepted_welcome'], {gift.id: joinedRoom.value});
      expect(savedMeta(transaction)['self_update_owed'], isEmpty);

      await restart(r);
      r.pool.emit(const RelayOpened(relay));
      await r.settle();
      final (updateTarget, update) = r.pool.published.single;
      expect(update.fields, duty.event.fields);
      r.pool.emit(RelayOk(updateTarget, update.id, true, ''));
      creator.factory.inboundEpochs[update.id] = 2;
      final groupSubscription = creator.pool.subscriptions.singleWhere(
        (sub) => (sub.$3['#h'] as List?)?.contains(peer) ?? false,
      );
      creator.pool.emit(RelayReceived(groupSubscription.$1, groupSubscription.$2, update));
      await r.settle();
      await creator.settle();
      expect(creator.network.peerJoined(joinedRoom), isTrue);
      expect(await r.network.accept(InviteId(gift.id), ticket), const Ok<RoomId, NetFailure>(joinedRoom));
      for (final method in ['welcome_join', 'room_self_update']) {
        expect(r.factory.calls.where((call) => call.$1 == method), hasLength(1));
      }
    },
  );
}
