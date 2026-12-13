@Tags(['host-unit'])
library;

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
  test('T-ROOM-02 owed self update persists the returned pending lifecycle', () async {
    await r.put('mdk/meta', {
      'self_update_owed': ['ab'],
    });
    await r.start();
    expect(r.factory.calls.where((c) => c.$1 == 'room_self_update'), hasLength(1));
    expect(r.network.health(const RoomId('ab')), RoomHealth.sending);
    expect((await r.json('mdk/meta'))['self_update_owed'], isEmpty);
  });
  test('T-ROOM-03 commit acknowledgement reports the new stable epoch', () async {
    r.factory.initial['rooms'] = [room(lifecycle: 'pending_publish')];
    r.factory.initial['obligations'] = [obligation(5, kind: 'commit')];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(5), true, ''));
    await r.settle();
    expect(r.factory.engines.last.rooms.single['epoch'], 2);
    expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
  });
  test('T-ROOM-04 terminally rejected commit retains the old epoch', () async {
    r.factory.initial['rooms'] = [room(lifecycle: 'pending_publish')];
    r.factory.initial['obligations'] = [obligation(5, kind: 'commit')];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(5), false, 'blocked:'));
    r.pool.emit(RelayOk(relay2, hexId(5), false, 'blocked:'));
    await r.settle();
    expect(r.factory.engines.last.rooms.single['epoch'], 1);
    expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
  });
  for (final row in ['T-ROOM-05', 'T-ROOM-12']) {
    test('$row competing input is forwarded and facade convergence is driven at its wake time', () async {
      if (row == 'T-ROOM-12') r.factory.initial['rooms'] = [room(lifecycle: 'parked')];
      await r.start();
      r.factory.ingestLifecycle = 'converging';
      r.factory.convergeEpoch = 7;
      r.factory.wakeDue = r.clock.now().epochMs + 1000;
      r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(30))));
      await r.settle();
      expect(r.network.health(const RoomId('ab')), RoomHealth.sending);
      await r.clock.advance(const Duration(seconds: 1));
      await r.settle();
      expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
      expect(r.factory.engines.last.rooms.single['epoch'], 7);
    });
  }
  test('T-OBL-05 socket closes before send and reports provable not_sent', () async {
    await r.start();
    r.pool.open.add(relay);
    r.pool.failNextPublish = true;
    await send(r);
    await r.settle();
    expect(r.pool.published, isEmpty);
    expect(r.factory.calls.lastWhere((c) => c.$1 == 'attempt_report').$2['outcome'], {'result': 'not_sent'});
    expect(
      ((r.factory.engines.last.obligations.single['targets']! as List).first as JsonMap)['status'],
      'retryable_unavailable',
    );
  });
  test('T-OBL-07 unknown publication retries only at facade deadline using identical bytes', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    final original = r.pool.published.single.$2.fields;
    await r.clock.advance(const Duration(seconds: 12));
    await r.settle();
    await r.clock.advance(const Duration(seconds: 29));
    await r.settle();
    expect(r.pool.published, hasLength(1));
    await r.clock.advance(const Duration(seconds: 1));
    await r.settle();
    expect(r.pool.published, hasLength(2));
    expect(r.pool.published.last.$2.fields, original);
  });
  test('T-OBL-11 all completed non-app obligations retire without a policy-end call', () async {
    r.factory.initial['obligations'] = [
      obligation(5, kind: 'proposal', relays: [relay]),
    ];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(5), true, ''));
    await r.settle();
    expect(r.factory.engines.last.obligations, isEmpty);
  });
  test('T-FX-05 publication observers see only the durable F24 own status', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    final statuses = <Future<JsonMap>>[];
    final sub = r.network.sendUpdates.listen((_) => statuses.add(r.json('mdk/own/${hexId(1010)}')));
    addTearDown(sub.cancel);
    r.pool.emit(RelayOk(relay, hexId(10), true, ''));
    await r.settle();
    expect((await statuses.single)['status'], 'published');
  });
  test('T-OWN-06 dropResend resolves own record and its durable notification atomically', () async {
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
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    await r.network.dropResend(SendReceipt(hexId(1010)));
    expect(await r.kv.get('mdk/own/${hexId(1010)}'), isNull);
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
    final deleted = r.kv.opLog.last.whereType<Del>().map((d) => d.key);
    expect(deleted, contains('mdk/own/${hexId(1010)}'));
    expect(deleted.any((k) => k.startsWith('mdk/fx/')), isTrue);
  });
  test('T-TMR-01 wake plan deadline is armed without an early advance', () async {
    await r.start();
    final count = r.factory.calls.where((c) => c.$1 == 'advance').length;
    r.factory.wakeDue = r.clock.now().epochMs + 37;
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 36));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'advance'), hasLength(count));
    await r.clock.advance(const Duration(milliseconds: 1));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'advance'), hasLength(count + 1));
  });
  test('a distant key-package refresh stays quiet until the browser timer limit and still runs when due', () async {
    await r.put('mdk/meta', {
      'kp': {'next_refresh_ms': r.clock.now().epochMs + _maxBrowserDelay.inMilliseconds + 100},
    });
    r.fresh(hostClock: _BrowserClock(r.clock));
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    final writes = r.kv.writeLog.length;
    final publishedPackages = r.factory.calls.where((c) => c.$1 == 'key_package_publish');

    await r.clock.advance(const Duration(milliseconds: 5));
    await r.settle();
    expect(r.kv.writeLog, hasLength(writes));
    await r.clock.advance(_maxBrowserDelay - const Duration(milliseconds: 6));
    await r.settle();
    expect(r.kv.writeLog, hasLength(writes));
    await r.clock.advance(const Duration(milliseconds: 1));
    await r.settle();
    expect(publishedPackages, isEmpty);

    await r.clock.advance(const Duration(milliseconds: 100));
    await r.settle();
    expect(publishedPackages, hasLength(1));
  });
  test('T-TMR-02 visible lifecycle wakes every room even without a pending timer', () async {
    await r.start();
    final before = r.factory.calls.where((c) => c.$1 == 'advance').length;
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.visible));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'advance'), hasLength(before + 1));
  });
  test('T-TMR-03 fired timer commits advance and does not repeat a consumed plan', () async {
    await r.start();
    r.factory.wakeDue = r.clock.now().epochMs + 10;
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 10));
    await r.settle();
    final count = r.factory.calls.where((c) => c.$1 == 'advance').length;
    await r.clock.advance(const Duration(seconds: 1));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'advance'), hasLength(count));
  });
  test('a subscription retries after its timer fires behind a slow inbox write', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final requests = r.pool.subscriptions.where((request) => request.$3['#h'] != null);
    final original = requests.single;

    r.pool.emit(RelayClosed(relay, original.$2, 'rate-limited:'));
    await r.settle();
    await r.clock.advance(const Duration(seconds: 4, milliseconds: 750));
    expect(requests, [original]);

    final incoming = NostrEvent.fromJson(event(30));
    final resumeWrites = r.kv.stall();
    try {
      r.pool.emit(RelayReceived(relay, original.$2, incoming));
      await r.clock.advance(const Duration(milliseconds: 500));
      expect(requests, [original]);
    } finally {
      resumeWrites();
    }

    await r.settle();
    expect(requests, hasLength(2));
    expect(requests.last.$1, original.$1);
    expect(requests.last.$2, isNot(original.$2));
    expect(requests.last.$3['#h'], original.$3['#h']);
  });
  test('retry for a disconnected target stays quiet and publishes when its relay opens', () async {
    r.factory.planObligationRetries = true;
    r.factory.initial['obligations'] = [
      obligation(5, kind: 'proposal', relays: [relay]),
    ];
    r.fresh(hostClock: _BrowserClock(r.clock));
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    final writes = r.kv.writeLog.length;
    final advances = r.factory.calls.where((c) => c.$1 == 'advance').length;

    await r.clock.advance(const Duration(seconds: 1));
    await r.settle();
    expect(r.pool.published, isEmpty);
    expect(r.factory.calls.where((c) => c.$1 == 'advance'), hasLength(advances));
    expect(r.kv.writeLog, hasLength(writes));
    expect((await r.network.rooms()).single.id, const RoomId('ab'));

    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.published.single.$2.id, hexId(5));
  });
  test('queued send waits without writing snapshots while the preceding fanout awaits its first acceptance', () async {
    r.pool.open.add(relay);
    r.factory.initial['obligations'] = [
      obligation(5, kind: 'proposal', relays: [relay]),
    ];
    await r.start();
    expect(r.pool.published.single.$2.id, hexId(5));
    r.factory.queueSend = true;
    expect(await send(r), isA<Ok<SendReceipt, NetFailure>>());
    await r.settle();
    final advances = r.factory.calls.where((c) => c.$1 == 'advance').length;
    final writes = r.kv.writeLog.length;

    await r.clock.advance(const Duration(seconds: 2));
    await r.settle();
    expect(r.pool.published, hasLength(1));
    expect(r.factory.calls.where((c) => c.$1 == 'advance'), hasLength(advances));
    expect(r.kv.writeLog, hasLength(writes));
    expect((await r.network.rooms()).single.id, const RoomId('ab'));

    r.pool.emit(RelayOk(relay, hexId(5), true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 400));
    await r.settle();
    expect(r.pool.published.map((p) => p.$2.id), [hexId(5), hexId(10)]);
  });
  test('a disconnected replica with an overdue retry does not hide a send that can advance', () async {
    r.factory.planObligationRetries = true;
    r.pool.open.add(relay);
    final previous = obligation(5, kind: 'proposal');
    final accepted = (previous['targets']! as List).cast<JsonMap>().first;
    accepted['status'] = 'accepted';
    accepted['due_in_ms'] = null;
    r.factory.initial['obligations'] = [previous];
    await r.start();
    r.factory.queueSend = true;
    expect(await send(r), isA<Ok<SendReceipt, NetFailure>>());
    await r.settle();

    await r.clock.advance(const Duration(seconds: 1));
    await r.settle();
    expect(r.pool.published.map((p) => p.$2.id), [hexId(10)]);
  });
  test('duplicate and obsolete group EOSE do not drive another durable advance', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final first = r.pool.subscriptions.last.$2;
    r.pool.emit(const RelayDisconnected(relay));
    await r.settle();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final current = r.pool.subscriptions.last.$2;
    expect(current, isNot(first));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    final second = r.pool.subscriptions.last.$2;
    final before = r.factory.calls.where((c) => c.$1 == 'advance').length;
    r.pool.emit(RelayEose(relay, current));
    r.pool.emit(RelayEose(relay2, second));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'advance').length, greaterThan(before));
    final advances = r.factory.calls.where((c) => c.$1 == 'advance').length;
    final writes = r.kv.writeLog.length;

    r.pool.emit(RelayEose(relay, first));
    r.pool.emit(RelayEose(relay, current));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'advance'), hasLength(advances));
    expect(r.kv.writeLog, hasLength(writes));
  });
  test('H15 profile relock finishes queued work then closes sockets and facade', () async {
    await r.start();
    r.pool.open.add(relay);
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.relock));
    await r.settle();
    expect(r.pool.open, isEmpty);
    expect(r.factory.calls.last.$1, 'close');
  });
  test('startup asks for its wake plan before step fourteen key and relay maintenance', () async {
    await r.start();
    final calls = r.factory.calls.map((c) => c.$1).toList();
    expect(calls.indexOf('wake_plan'), lessThan(calls.indexOf('key_package_sweep')));
    expect(calls.indexOf('wake_plan'), lessThan(calls.indexOf('key_package_publish')));
  });
}

const _maxBrowserDelay = Duration(milliseconds: 0x7fffffff);

final class _BrowserClock implements Clock {
  _BrowserClock(this.clock);

  final Clock clock;

  @override
  Instant now() => clock.now();

  @override
  Cancelable after(Duration delay, void Function() callback) => clock.after(
    delay <= Duration.zero || delay > _maxBrowserDelay ? const Duration(milliseconds: 1) : delay,
    callback,
  );
}
