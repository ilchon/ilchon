@Tags(['host-unit'])
library;

import 'dart:async';
import 'dart:convert';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'host_test.dart' show send;

void main() {
  late Rig r;
  setUp(() {
    r = Rig();
  });
  tearDown(() async {
    await r.dispose();
  });
  test('a first publication without a relay answer reports a publication stall until a relay accepts it', () async {
    final created = r.clock.now().epochMs - 599999;
    r.factory.initial['obligations'] = [obligation(5, created: created)];
    await r.start();
    const roomId = RoomId('ab');
    expect(r.network.health(roomId), RoomHealth.sending);
    await r.clock.advance(const Duration(milliseconds: 1));
    expect(r.network.health(roomId), RoomHealth.publicationStuck);
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(5), true, ''));
    await r.settle();
    expect(r.network.health(roomId), RoomHealth.ok);
  });
  test('T-ROOM-08 quarantined and unrecoverable rooms report unreadable', () async {
    r.factory.initial['rooms'] = [room(lifecycle: 'quarantined')];
    await r.start();
    expect(r.network.health(const RoomId('ab')), RoomHealth.unreadable);
    expect((await r.network.rooms()).single.peer, isNull);
  });
  test('T-ROOM-06 parked room stays parked at startup without F16', () async {
    r.factory.initial['rooms'] = [room(lifecycle: 'parked')];
    await r.start();
    expect(r.network.health(const RoomId('ab')), RoomHealth.stuck);
    expect(r.factory.calls.any((c) => c.$1 == 'room_retry_parked'), isFalse);
  });
  test('T-ROOM-09 removed room takes precedence over queued sends', () async {
    r.factory.initial['rooms'] = [room(lifecycle: 'removed')];
    await r.start();
    expect(r.network.health(const RoomId('ab')), RoomHealth.removed);
  });
  test('T-OBL-01 new publication duty is durable even with all sockets closed', () async {
    await r.start();
    await send(r);
    expect(r.pool.published, isEmpty);
    expect(await r.kv.get('mdk/state'), isNotNull);
    expect(await r.network.pendingOutbox(const RoomId('ab')), {const OutboxKey('one')});
  });
  test('T-OBL-04 terminal refusal fails an unexposed target', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(10), false, 'blocked: redacted'));
    await r.settle();
    final target = (r.factory.engines.last.obligations.single['targets']! as List).first as JsonMap;
    expect(target['status'], 'failed');
    expect(r.network.health(const RoomId('ab')), RoomHealth.sending);
  });
  test('T-OBL-08 H4 accepted commit permits continued secondary replication', () async {
    r.factory.initial['obligations'] = [obligation(5, kind: 'commit')];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(5), true, ''));
    await r.settle();
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    expect(r.pool.published.map((p) => p.$1), containsAll([relay, relay2]));
    expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
  });
  test('T-OBL-09 H3 all terminal refusals let facade roll back without host rollback API', () async {
    r.factory.initial['rooms'] = [room(lifecycle: 'pending_publish')];
    r.factory.initial['obligations'] = [obligation(5, kind: 'commit')];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(5), false, 'invalid:'));
    r.pool.emit(RelayOk(relay2, hexId(5), false, 'blocked:'));
    await r.settle();
    expect(r.factory.engines.last.obligations, isEmpty);
    expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
    expect(r.factory.calls.any((c) => c.$1.contains('rollback')), isFalse);
  });
  test('T-OBL-13 completed accepted app is retired by F33 in the same saved step', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    await send(r);
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(10), true, ''));
    r.pool.emit(RelayOk(relay2, hexId(10), true, ''));
    await r.settle();
    expect(r.factory.engines.last.obligations, isEmpty);
    expect((await r.json('mdk/own/${hexId(1010)}'))['status'], 'published');
  });
  for (final (name, kind) in [('T-FAN-01', 'welcome'), ('T-FAN-02', 'key_package'), ('T-FAN-03', 'relay_list')]) {
    test('$name non-MLS publication delegates outcome without exposure bookkeeping', () async {
      r.factory.initial['obligations'] = [obligation(5, kind: kind, roomId: null)];
      await r.start();
      r.pool.emit(const RelayOpened(relay));
      await r.settle();
      r.pool.emit(RelayOk(relay, hexId(5), name == 'T-FAN-01', name == 'T-FAN-01' ? '' : 'auth-required:'));
      await r.settle();
      final o = r.factory.engines.last.obligations.first;
      expect(o['possible_exposure'], isFalse);
      final target = (o['targets']! as List).first as JsonMap;
      expect(target['status'], name == 'T-FAN-01' ? 'accepted' : 'attempted_failed');
      if (name != 'T-FAN-01') expect(target['due_in_ms'], 30000);
    });
  }
  test('T-IN-02 processed input advances catchup while buffered input does not', () async {
    await r.start();
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(40, time: 1001))));
    await r.settle();
    r.factory.dispositions[hexId(41)] = 'buffered';
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(41, time: 9000))));
    await r.settle();
    expect(((await r.json('mdk/meta'))['catchup']! as JsonMap)['ab'], 1001);
  });
  test('T-IN-04 transient retries wait for virtual time and do not write seen', () async {
    await r.start();
    r.factory.errors['ingest'] = ['transient'];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(42))));
    await r.settle();
    expect((await r.json('mdk/in/${hexId(42)}'))['tries'], 1);
    expect(await r.kv.get('mdk/seen/${hexId(42)}'), isNull);
    await r.clock.advance(const Duration(milliseconds: 999));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'ingest'), hasLength(1));
    await r.clock.advance(const Duration(milliseconds: 1));
    await r.settle();
    expect(await r.kv.get('mdk/seen/${hexId(42)}'), isNotNull);
  });
  test('T-IN-05 eight transient failures park the exact original input', () async {
    await r.start();
    r.factory.errors['ingest'] = List.filled(8, 'transient');
    final e = event(43);
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(e)));
    await r.settle();
    for (final seconds in [1, 2, 4, 8, 16, 32, 64]) {
      await r.clock.advance(Duration(seconds: seconds));
      await r.settle();
    }
    expect(await r.kv.get('mdk/in/${hexId(43)}'), isNull);
    expect((await r.json('mdk/park/${hexId(43)}'))['event'], e);
    expect(await r.kv.get('mdk/seen/${hexId(43)}'), isNull);
  });
  test('T-IN-06 facade version change requeues parked input before daily expiry', () async {
    await r.start();
    await r.put('mdk/park/${hexId(44)}', {
      'event': event(44),
      'code': 'transient',
      'tries': 8,
      'parked_ms': r.clock.now().epochMs,
    });
    await r.network.stop();
    r.factory.api = '1.2';
    r.fresh();
    await r.network.start(lockHeld: true);
    await r.settle();
    expect(await r.kv.get('mdk/park/${hexId(44)}'), isNull);
    expect(await r.kv.get('mdk/seen/${hexId(44)}'), isNotNull);
  });
  test('T-IN-07 daily maintenance drops parks aged seven days', () async {
    await r.start();
    await r.network.stop();
    await r.put('mdk/park/${hexId(45)}', {
      'event': event(45),
      'code': 'unknown_group',
      'tries': 20,
      'parked_ms': r.clock.now().epochMs - 7 * 86400000,
    });
    final meta = await r.json('mdk/meta');
    meta['maint_ms'] = r.clock.now().epochMs - 86400000;
    await r.put('mdk/meta', meta);
    r.fresh();
    await r.network.start(lockHeld: true);
    expect(await r.kv.get('mdk/park/${hexId(45)}'), isNull);
  });
  test('T-IN-08 successful gift preview stores outer id and authenticated inviter', () async {
    await r.start();
    r.pool.emit(RelayReceived(relay, 'welcome', NostrEvent.fromJson(event(46, kind: 1059, pubkey: hexId(999)))));
    await r.settle();
    final inv = await r.json('mdk/inv/${hexId(46)}');
    expect(inv['inviter'], peer);
    expect((inv['event']! as JsonMap)['pubkey'], hexId(999));
    r.factory.errors['welcome_preview'] = ['bad_input'];
    r.pool.emit(RelayReceived(relay, 'welcome', NostrEvent.fromJson(event(94, kind: 1059))));
    await r.settle();
    expect(await r.kv.get('mdk/inv/${hexId(94)}'), isNull);
    expect((await r.json('mdk/seen/${hexId(94)}'))['code'], 'bad_input');
  });
  test('T-IN-10 quiet deferred stream arms refetch after 60 seconds without restart', () async {
    await r.start();
    r.factory.dispositions[hexId(47)] = 'deferred';
    r.pool.open.add(relay);
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(47))));
    await r.settle();
    await r.clock.advance(const Duration(seconds: 60));
    await r.settle();
    expect(((await r.json('mdk/meta'))['refetch']! as JsonMap)['ab'], -2600);
    expect(r.pool.subscriptions.any((s) => s.$3['since'] == -2600), isTrue);
  });
  test('T-IN-11 refetch clears only after EOSE from all connected targets', () async {
    await r.start();
    r.factory.dispositions[hexId(48)] = 'resource_refused:capacity';
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    final previous = r.pool.subscriptions.last.$2;
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(48, time: 12))));
    await r.settle();
    final subscriptions = r.pool.subscriptions.where((s) => s.$3['since'] == 12).toList();
    expect(subscriptions, isNotEmpty);
    final id = subscriptions.last.$2;
    r.pool.emit(RelayEose(relay, previous));
    r.pool.emit(RelayEose(relay2, previous));
    await r.settle();
    expect((await r.json('mdk/meta'))['refetch'], {'ab': 12});
    r.pool.emit(RelayEose(relay, id));
    await r.settle();
    expect((await r.json('mdk/meta'))['refetch'], {'ab': 12});
    r.pool.emit(RelayEose(relay2, id));
    await r.settle();
    expect((await r.json('mdk/meta'))['refetch'], isEmpty);
  });
  test('T-IN-12 unknown group is retried without terminal seen then parked', () async {
    await r.start();
    r.factory.dispositions[hexId(49)] = 'ignored:unknown_group';
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(49))));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'ingest'), hasLength(20));
    expect(await r.kv.get('mdk/seen/${hexId(49)}'), isNull);
    expect((await r.json('mdk/park/${hexId(49)}'))['code'], 'unknown_group');
  });
  test('T-IN-13 single poisoned input parks after reopening without dropping neighbours', () async {
    await r.start();
    r.factory.errors['ingest'] = ['internal', 'internal'];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(50))));
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(51))));
    await r.settle();
    expect(await r.kv.get('mdk/park/${hexId(50)}'), isNotNull);
    expect(await r.kv.get('mdk/seen/${hexId(51)}'), isNotNull);
  });
  test('T-FX-01 stable effect ids deduplicate pending effects without using seen', () async {
    await r.start();
    for (final n in [60, 61]) {
      r.factory.injected['ingest'] = [delivered(99)];
      r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(n))));
      await r.settle();
    }
    expect(await r.kv.keys(prefix: 'mdk/fx/'), hasLength(1));
  });
  test('T-FX-04 failed consumer replays in effect order on restart', () async {
    await r.start();
    final observed = <String>[];
    r.network.attachInbox((m) async {
      observed.add(m.messageId);
      throw StateError('consumer_failure');
    });
    r.factory.injected['ingest'] = [delivered(62, seq: 9), delivered(63, seq: 1)];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(62))));
    await r.settle();
    expect(observed, [hexId(62)]);
    await r.network.stop();
    r.fresh();
    r.network.attachInbox((m) async {
      observed.add(m.messageId);
    });
    await r.network.start(lockHeld: true);
    await r.settle();
    expect(observed, [hexId(62), hexId(62), hexId(63)]);
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
  });
  test('T-FX-06 host-only effects do not retain unacknowledgeable records', () async {
    await r.start();
    r.factory.injected['ingest'] = [
      {'id': 'other:0123456789abcdef', 'type': 'other', 'code': 'GroupEvent'},
    ];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(64))));
    await r.settle();
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
  });
  test('T-OWN-02 queued intent links receipt to later facade obligation', () async {
    r.factory.queueSend = true;
    await r.start();
    await send(r);
    expect((await r.json('mdk/own/${hexId(1010)}'))['queued'], true);
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    final own = await r.json('mdk/own/${hexId(1010)}');
    expect(own.containsKey('queued'), isFalse);
    expect(own['obligation_id'], hexId(10));
  });
  test('T-OWN-04 all terminally rejected targets emit failed after durable own update', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    await send(r);
    await r.settle();
    final observed = <SendUpdate>[];
    final sub = r.network.sendUpdates.listen(observed.add);
    addTearDown(sub.cancel);
    r.pool.emit(RelayOk(relay, hexId(10), false, 'blocked:'));
    r.pool.emit(RelayOk(relay2, hexId(10), false, 'blocked:'));
    await r.settle();
    expect(observed.single.s, SendState.failed);
    expect((await r.json('mdk/own/${hexId(1010)}'))['status'], 'failed');
  });
  test('H10 live subscriptions use actual variable room id and nostr group id separately', () async {
    r.factory.initial['rooms'] = [room(id: 'abcdef012345')];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final filter = r.pool.subscriptions.last.$3;
    expect(filter['#h'], [peer]);
    expect(filter['since'], -2600);
    expect(r.network.health(const RoomId('abcdef012345')), RoomHealth.ok);
  });
  test('H11 startup advances every room without synthesizing periodic self updates', () async {
    r.factory.initial['rooms'] = [room(), room(id: 'cd')];
    await r.start();
    expect(r.factory.calls.where((c) => c.$1 == 'advance').map((c) => c.$2['room_id']), ['ab', 'cd']);
    expect(r.factory.calls.where((c) => c.$1 == 'room_self_update'), isEmpty);
  });
  test('statusChanges emits counts only when counts change', () async {
    await r.start();
    final states = <NetworkStatus>[];
    final sub = r.network.statusChanges.listen(states.add);
    addTearDown(sub.cancel);
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(states, hasLength(1));
    expect(states.single.myOpen, 1);
    expect(states.single.roomOpen[const RoomId('ab')], 1);
  });
  test('pendingOutbox propagates authenticated storage read failure', () async {
    await r.start();
    await send(r);
    r.kv.damage('mdk/own/${hexId(1010)}');
    await expectLater(r.network.pendingOutbox(const RoomId('ab')), throwsA(isA<StorageException>()));
  });
  test('identityUsedElsewhere compares remote timestamp seconds and never caches disconnect', () async {
    await r.start();
    r.pool.open.add(relay);
    final remote = NostrEvent.fromJson(
      event(
        67,
        kind: 30443,
        time: 1001,
        tags: [
          ['d', peer],
        ],
      ),
    );
    r.pool.reads.add(RelayRead([remote], completed: true));
    expect(await r.network.identityUsedElsewhere(since: const Instant(1000000)), isTrue);
    r.pool.reads.add(RelayRead([remote], completed: false));
    expect(await r.network.identityUsedElsewhere(since: const Instant(1000000)), isFalse);
  });
  test('T-RL-01 relay-list order alone does not generate a new signature request', () async {
    await r.start();
    final original = r.factory.calls.where((c) => c.$1 == 'relay_lists_prepare').length;
    expect(original, 1);
    await r.network.stop();
    r.fresh(writeRelays: [relay2, relay]);
    await r.network.start(lockHeld: true);
    expect(r.factory.calls.where((c) => c.$1 == 'relay_lists_prepare'), hasLength(original));
  });
  test('T-ROOM-07 user retry invokes F16 once and stores returned lifecycle', () async {
    r.factory.initial['rooms'] = [room(lifecycle: 'parked')];
    await r.start();
    expect(await r.network.retryParked(const RoomId('ab')), const Ok<void, NetFailure>(null));
    expect(r.factory.calls.where((c) => c.$1 == 'room_retry_parked'), hasLength(1));
    expect(r.network.health(const RoomId('ab')), RoomHealth.sending);
  });
  test('T-ROOM-11 superseded invitation validates all replacement packages and retries once', () async {
    await r.start();
    final effect = <String, Object?>{
      'id': 'pending_resolved:${hexId(3)}',
      'type': 'pending_resolved',
      'room_id': 'ab',
      'obligation_id': hexId(3),
      'result': 'superseded',
      'intent': 'reinvite_required',
    };
    r.pool.reads.addAll([
      RelayRead([
        NostrEvent.fromJson(
          event(
            80,
            kind: 10002,
            pubkey: peer,
            tags: [
              ['r', relay],
            ],
          ),
        ),
      ], completed: true),
      RelayRead([
        NostrEvent.fromJson(event(81, kind: 30443)),
        NostrEvent.fromJson(event(82, kind: 30443)),
      ], completed: true),
      RelayRead([
        NostrEvent.fromJson(
          event(
            83,
            kind: 10050,
            pubkey: peer,
            tags: [
              ['relay', relay],
            ],
          ),
        ),
      ], completed: true),
    ]);
    r.factory.injected['advance'] = [effect];
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'key_package_check'), hasLength(2));
    final calls = r.factory.calls.where((c) => c.$1 == 'room_invite').toList();
    expect(calls, hasLength(1));
    expect(calls.single.$2['kp_events'], hasLength(2));
    r.factory.injected['advance'] = [effect];
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'room_invite'), hasLength(1));
  });
  test('a pending reinvite lookup does not delay another room’s publication or relay OK', () async {
    r.factory.initial['rooms'] = [room(), room(id: 'ac')];
    await r.start();
    final lookup = Completer<RelayRead>();
    r.pool.pendingRead = lookup.future;
    r.factory.injected['advance'] = [
      {
        'id': 'pending_resolved:${hexId(3)}',
        'type': 'pending_resolved',
        'room_id': 'ab',
        'obligation_id': hexId(3),
        'result': 'superseded',
        'intent': 'reinvite_required',
      },
    ];
    r.pool.open.add(relay);
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    expect(r.pool.pendingRead, isNull);

    final result = await r.network.send(
      const RoomId('ac'),
      PeerPayload(utf8.encode('다른 방')),
      const OutboxKey('other'),
      kind: 42,
      tags: const [],
      createdAtS: 123,
    );
    expect(result, isA<Ok<SendReceipt, NetFailure>>());
    await r.settle();
    final group = r.pool.published.singleWhere((p) => p.$2.kind == 445).$2;
    r.pool.emit(RelayOk(relay, group.id, true, ''));
    await r.settle();
    expect(await r.network.pendingOutbox(const RoomId('ac')), isEmpty);
    expect((await r.json('mdk/meta'))['handled_reinvites'], isEmpty);

    lookup.complete(const RelayRead([], completed: false));
    await r.settle();
    expect(r.network.health(const RoomId('ab')), RoomHealth.stuck);
  });
  test('RF-15C late secondary acceptance retires the original event after own cleanup', () async {
    await r.start();
    r.pool.open.add(relay);
    final updates = <SendUpdate>[];
    final sub = r.network.sendUpdates.listen(updates.add);
    addTearDown(sub.cancel);
    await send(r);
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(10), true, ''));
    await r.settle();
    await r.clock.advance(const Duration(hours: 1));
    await r.settle();
    expect(await r.kv.get('mdk/own/${hexId(1010)}'), isNull);
    expect(r.factory.engines.last.obligations, hasLength(1));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    expect(r.pool.published.map((p) => (p.$1, p.$2.id)), [(relay, hexId(10)), (relay2, hexId(10))]);
    r.pool.emit(RelayOk(relay2, hexId(10), true, ''));
    await r.settle();
    expect(updates.map((u) => u.s), [SendState.published]);
    expect(r.factory.engines.last.obligations, isEmpty);
    expect(await r.kv.get('mdk/own/${hexId(1010)}'), isNull);
  });
  test('T-OWN-07 same-epoch own record is retained until a full stable hour', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(10), true, ''));
    await r.settle();
    await r.clock.advance(const Duration(seconds: 3599));
    await r.settle();
    expect(await r.kv.get('mdk/own/${hexId(1010)}'), isNotNull);
    await r.clock.advance(const Duration(seconds: 1));
    await r.settle();
    expect(await r.kv.get('mdk/own/${hexId(1010)}'), isNull);
  });
  test('peekInviteTag previews the stored gift without changing state or publishing', () async {
    await r.start();
    r.pool.emit(RelayReceived(relay, 'welcome', NostrEvent.fromJson(event(93, kind: 1059))));
    await r.settle();
    final writes = r.kv.writeLog.length;
    final snapshot = await r.kv.get('mdk/state');
    expect(await r.network.peekInviteTag(InviteId(hexId(93))), const RoomTag('tag'));
    expect(r.kv.writeLog, hasLength(writes));
    expect(await r.kv.get('mdk/state'), snapshot);
    expect(r.pool.published, isEmpty);
    expect(r.factory.calls.where((c) => c.$1 == 'welcome_join'), isEmpty);
  });
}
