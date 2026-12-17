@Tags(['host-unit'])
library;

import 'dart:async';
import 'dart:convert';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'host_test.dart' show send;

void main() {
  late Rig r;
  late CrashKv fault;
  setUp(() {
    r = Rig();
    fault = CrashKv(r.kv);
    r.hostStore = fault;
  });
  tearDown(() async {
    await r.dispose();
  });
  Future<void> restart() async {
    await r.network.stop();
    r.fresh();
    await r.network.start(lockHeld: true);
    await r.settle();
  }

  bool ownWrite(List<KvOp> ops) => ops.whereType<Put>().any((p) => p.key.startsWith('mdk/own/'));
  test('CP-01 mutation before snapshot write leaves no externally observable obligation', () async {
    await r.start();
    fault.before = ownWrite;
    expect(await send(r), isA<Err<SendReceipt, NetFailure>>());
    expect(r.pool.published, isEmpty);
    await restart();
    expect(await r.network.pendingOutbox(const RoomId('ab')), isEmpty);
    expect(await send(r), isA<Ok<SendReceipt, NetFailure>>());
  });
  test('CP-02 partial atomic write failure leaves both own and state at previous step', () async {
    await r.start();
    final state = await r.kv.get('mdk/state');
    r.kv.failNextWrite(afterOps: 1);
    await send(r);
    expect(await r.kv.get('mdk/state'), state);
    expect(await r.kv.keys(prefix: 'mdk/own/'), isEmpty);
    await restart();
    expect(await r.network.pendingOutbox(const RoomId('ab')), isEmpty);
  });
  test('CP-03 committed send before first byte resumes exact persisted event', () async {
    await r.start();
    fault.after = ownWrite;
    await send(r);
    expect(r.pool.published, isEmpty);
    await restart();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.published.single.$2.content, '안녕');
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
  });
  test('CP-04 send without OK resumes identical bytes instead of creating a new event', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    final bytes = r.pool.published.single.$2.fields;
    final previous = r.factory.calls.length;
    await restart();
    expect(r.pool.published, hasLength(1));
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.published, hasLength(2));
    expect(r.pool.published.last.$2.fields, bytes);
    final resumed = r.factory.calls.skip(previous).toList();
    final recovered = resumed.indexWhere((c) => c.$1 == 'attempt_report');
    expect(recovered, greaterThanOrEqualTo(0));
    expect(resumed[recovered].$2['outcome'], {'result': 'unknown'});
    expect(recovered, lessThan(resumed.indexWhere((c) => c.$1 == 'connectivity_restored')));
  });
  test('startup recalls a deleted peer’s queued message before any restored relay publication', () async {
    await r.start();
    r.factory.queueSend = true;
    await send(r, key: 'deleted-message', text: '미전송 자료');
    await send(r, key: 'hello:keep', text: '재연결');
    await r.network.stop();

    r.fresh();
    r.pool.open.add(relay);
    final prior = r.factory.calls.length;
    expect(
      await r.network.start(lockHeld: true, recallBeforePublish: {PeerId(peer)}),
      const Ok<void, NetFailure>(null),
    );
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(await r.network.pendingOutbox(const RoomId('ab')), {const OutboxKey('hello:keep')});
    expect(r.pool.published.where((p) => p.$2.kind == 445).map((p) => p.$2.content), ['재연결']);
    final calls = r.factory.calls.skip(prior).map((c) => c.$1).toList();
    expect(calls.indexOf('recall'), lessThan(calls.indexOf('connectivity_restored')));
  });
  test('startup with a failed recall write does not connect or publish', () async {
    await r.start();
    await send(r);
    await r.settle();
    await r.network.stop();
    final before = r.pool.connections.length;
    fault.before = (ops) => ops.whereType<Del>().any((op) => op.key.startsWith('mdk/own/'));

    r.fresh();
    r.pool.open.add(relay);
    expect(
      await r.network.start(lockHeld: true, recallRoomsBeforePublish: {const RoomId('ab')}),
      const Err<void, NetFailure>(NetFailure.storageUnavailable),
    );
    expect(r.pool.connections, hasLength(before));
    expect(r.pool.published, isEmpty);
    expect(await r.network.pendingOutbox(const RoomId('ab')), {const OutboxKey('one')});
  });
  test('CP-05 OK before report interrupted keeps uncertainty recoverable', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    r.factory.crashBeforeMethod.add('attempt_report');
    r.pool.emit(RelayOk(relay, hexId(10), true, ''));
    await r.settle();
    await restart();
    expect((await r.json('mdk/own/${hexId(1010)}'))['status'], 'accepted');
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.published.last.$2.id, hexId(10));
  });
  test('CP-06 report before durable publication effect reopens from attempting', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    fault.before = ownWrite;
    r.pool.emit(RelayOk(relay, hexId(10), true, ''));
    await r.settle();
    await restart();
    expect((await r.json('mdk/own/${hexId(1010)}'))['status'], 'accepted');
    expect(await r.network.pendingOutbox(const RoomId('ab')), {const OutboxKey('one')});
  });
  test('CP-09 advance before write regenerates queued duty after restart without F18', () async {
    r.factory.queueSend = true;
    await r.start();
    await send(r);
    fault.before = (ops) => ops.whereType<Put>().any((p) => p.key == 'mdk/state');
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    await restart();
    expect((await r.json('mdk/own/${hexId(1010)}'))['obligation_id'], hexId(10));
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
  });
  test('CP-10 admitted input before ingest survives instance replacement', () async {
    await r.start();
    fault.after = (ops) => ops.whereType<Put>().any((p) => p.key == 'mdk/in/${hexId(70)}');
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(70))));
    await r.settle();
    expect(await r.kv.get('mdk/in/${hexId(70)}'), isNotNull);
    await restart();
    expect(await r.kv.get('mdk/seen/${hexId(70)}'), isNotNull);
  });
  test('CP-11 ingested input before step write is replayed from durable original', () async {
    await r.start();
    r.factory.inboundEffects[hexId(71)] = [delivered(71)];
    fault.before = (ops) => ops.whereType<Del>().any((p) => p.key == 'mdk/in/${hexId(71)}');
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(71))));
    await r.settle();
    await restart();
    expect(await r.kv.get('mdk/in/${hexId(71)}'), isNull);
    expect(await r.kv.keys(prefix: 'mdk/fx/'), hasLength(1));
  });
  test('CP-12 refetch remains durable while catchup has not received EOSE', () async {
    await r.start();
    r.factory.dispositions[hexId(72)] = 'resource_refused:capacity';
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(72, time: 123))));
    await r.settle();
    await restart();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.subscriptions.last.$3['since'], 123);
  });
  test('CP-13 durable resend debt is replayed without reconstructing application content', () async {
    await r.start();
    await send(r);
    r.factory.injected['advance'] = [
      {
        'id': 'withdrawn:aa',
        'type': 'withdrawn',
        'room_id': 'ab',
        'app_event_id': hexId(1010),
        'message_id': 'aa',
        'own': true,
        'reason': 'losing_branch',
      },
    ];
    fault.after = ownWrite;
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    final updates = <SendUpdate>[];
    await r.network.stop();
    r.fresh();
    final sub = r.network.sendUpdates.listen(updates.add);
    addTearDown(sub.cancel);
    await r.network.start(lockHeld: true);
    await r.settle();
    expect(updates.any((u) => u.s == SendState.resendNeeded && u.key == const OutboxKey('one')), isTrue);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
  });
  test('CP-15 saved effect before core acknowledgement is delivered after restart', () async {
    await r.start();
    final gate = Completer<void>();
    r.network.attachInbox((m) => gate.future);
    r.factory.inboundEffects[hexId(73)] = [delivered(73)];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(73))));
    await r.settle();
    await r.network.stop();
    r.fresh();
    final seen = <String>[];
    r.network.attachInbox((m) async {
      seen.add(m.messageId);
    });
    await r.network.start(lockHeld: true);
    await r.settle();
    expect(seen, [hexId(73)]);
    gate.complete();
    await r.settle();
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
  });
  test('CP-17 report effect committed before next step preserves published receipt', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    fault.after = ownWrite;
    r.pool.emit(RelayOk(relay, hexId(10), true, ''));
    await r.settle();
    await restart();
    expect((await r.json('mdk/own/${hexId(1010)}'))['status'], 'published');
    expect(await r.network.pendingOutbox(const RoomId('ab')), isEmpty);
  });
  test('CP-07 H9 confirmed commit is durable before a held welcome can leave', () async {
    r.factory.initial['obligations'] = [
      obligation(5, kind: 'commit', relays: [relay]),
    ];
    final welcome = obligation(6, kind: 'welcome', relays: [relay]);
    (welcome['event']! as JsonMap)['kind'] = 1059;
    r.factory.initial['held_welcomes'] = [welcome];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.published.map((p) => p.$2.id), [hexId(5)]);
    fault.after = (ops) => ops
        .whereType<Put>()
        .where((p) => p.key == 'mdk/state')
        .any(
          (p) =>
              ((jsonDecode(utf8.decode(p.value.skip(26).toList())) as JsonMap)['rooms']! as List)
                  .cast<JsonMap>()
                  .single['epoch'] ==
              2,
        );
    r.pool.emit(RelayOk(relay, hexId(5), true, ''));
    await r.settle();
    expect(r.pool.published.map((p) => p.$2.id), [hexId(5)]);
    await restart();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.published.last.$2.id, hexId(6));
  });
  test('CP-08 replacing instance after arming cancels the old publication timer', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    await restart();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final beforeTimer = r.factory.calls.length;
    await r.clock.advance(const Duration(seconds: 12));
    await r.settle();
    expect(
      r.factory.calls
          .skip(beforeTimer)
          .where((c) => c.$1 == 'attempt_report' && (c.$2['outcome']! as JsonMap)['result'] == 'unknown'),
      hasLength(1),
    );
  });
  test('CP-14 uncommitted key replacement retains old accepted reference after reopening', () async {
    r.factory.generatePackageRequests = true;
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(500), true, ''));
    await r.settle();
    final current = r.network.myInviteRef;
    fault.before = (ops) => ops
        .whereType<Put>()
        .where((p) => p.key == 'mdk/state')
        .any((p) => ((jsonDecode(utf8.decode(p.value.skip(26).toList())) as JsonMap)['kp']! as List).length > 1);
    final kp = (await r.json('mdk/meta'))['kp']! as JsonMap;
    await r.clock.advance(Duration(milliseconds: (kp['next_refresh_ms']! as int) - r.clock.now().epochMs));
    await r.settle();
    await restart();
    expect(r.network.myInviteRef, current);
    expect(current?.value, hexId(500));
  });
  test('CP-16 seeded interruption among sequential sends restores exactly committed receipts', () async {
    final random = SeededEntropy('crash-point-16');
    final bytes = random.bytes(2);
    final cut = bytes[0] % 3;
    final after = bytes[1].isOdd;
    await r.start();
    for (var i = 0; i <= cut; i++) {
      if (i == cut) {
        if (after) {
          fault.after = ownWrite;
        } else {
          fault.before = ownWrite;
        }
      }
      await send(r, key: 'item-$i');
    }
    final durable = (await r.kv.keys(prefix: 'mdk/own/')).toSet();
    await restart();
    for (var i = 0; i < 3; i++) {
      await send(r, key: 'item-$i');
    }
    expect(await r.network.pendingOutbox(const RoomId('ab')), {for (var i = 0; i < 3; i++) OutboxKey('item-$i')});
    expect((await r.kv.keys(prefix: 'mdk/own/')).toSet().containsAll(durable), isTrue);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(after ? 3 : 4));
  });
}
