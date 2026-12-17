@Tags(['host-unit'])
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/testing.dart';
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

  (String, String, JsonMap) groupSubscription(String server) =>
      r.pool.subscriptions.lastWhere((sub) => sub.$1 == server && (sub.$3['kinds']! as List).contains(445));

  void groupEvent((String, String, JsonMap) sub, int id, int time) {
    r.pool.emit(RelayReceived(sub.$1, sub.$2, NostrEvent.fromJson(event(id, time: time))));
  }

  test('a new empty profile with a committed proof skips the empty resend write', () async {
    r.factory.initial['rooms'] = <JsonMap>[];
    r.factory.requireProof = true;
    r.pool.open.clear();
    expect(await r.network.start(lockHeld: true), isA<Ok<void, NetFailure>>());
    final calls = r.factory.calls.map((c) => c.$1).takeWhile((m) => m != 'wake_plan');
    expect(calls.where((m) => m == 'export_state'), hasLength(1));
    expect(calls.where((m) => m == 'state_revision'), hasLength(1));
    expect(r.kv.writeLog.first, containsAll(['mdk/state', 'mdk/meta', wtokenKey]));
  });

  test('revision zero needs an initial snapshot and an unchanged restart only commits host data', () async {
    r.factory.initial['rooms'] = <JsonMap>[];
    await r.start();
    expect(r.factory.calls.map((c) => c.$1).takeWhile((m) => m != 'key_package_sweep'), contains('export_state'));
    expect(r.kv.writeLog.first, containsAll(['mdk/state', 'mdk/meta', wtokenKey]));
    await r.network.stop();
    final snapshot = await r.kv.get('mdk/state');
    final revision = (await r.json('mdk/meta'))['revision'];
    r.factory.calls.clear();
    final writes = r.kv.writeLog.length;
    await r.start();
    expect(r.factory.calls.map((c) => c.$1), contains('state_revision'));
    expect(r.factory.calls.map((c) => c.$1), isNot(contains('export_state')));
    expect(r.kv.writeLog.skip(writes).single, unorderedEquals(['mdk/meta', wtokenKey]));
    expect(await r.kv.get('mdk/state'), snapshot);
    expect((await r.json('mdk/meta'))['revision'], revision);

    await r.network.stop();
    r.factory.commit = '1' * 40;
    await r.start();
    expect(r.factory.calls.where((c) => c.$1 == 'export_state'), hasLength(1));
    expect(r.kv.writeLog.last, containsAll(['mdk/state.prev', 'mdk/state', 'mdk/meta', wtokenKey]));
    expect(await r.kv.get('mdk/state.prev'), snapshot);
  });

  test('changed revision exports once and host-only deletion still commits with the write token', () async {
    await r.start();
    r.factory.calls.clear();
    expect(await send(r), isA<Ok<SendReceipt, NetFailure>>());
    expect(r.factory.calls.where((c) => c.$1 == 'export_state'), hasLength(1));
    final receipt = hexId(1010);
    expect(r.kv.writeLog.last, containsAll(['mdk/state', 'mdk/own/$receipt', 'mdk/meta', wtokenKey]));
    final token = await r.kv.get(wtokenKey);
    r.factory.calls.clear();
    await r.network.dropResend(SendReceipt(receipt));
    expect(r.factory.calls.map((c) => c.$1), isNot(contains('export_state')));
    expect(r.kv.writeLog.last, unorderedEquals(['mdk/own/$receipt', 'mdk/meta', wtokenKey]));
    expect(await r.kv.get(wtokenKey), isNot(token));
    expect(await r.kv.get('mdk/own/$receipt'), isNull);
  });

  test('restore schedules metadata and row reads in parallel, preserving storage failures', () async {
    final keys = [for (var i = 0; i < 19; i++) 'mdk/seen/${hexId(i)}'];
    for (final key in keys) {
      await r.put(key, {'code': 'processed', 'created_at': 1000});
    }
    final store = CrashKv(r.kv);
    r.hostStore = store;
    final bursts = <int>[];
    var reads = 0;
    store.beforeGet = (_) {
      if (reads++ == 0) {
        scheduleMicrotask(() {
          bursts.add(reads);
          reads = 0;
        });
      }
    };
    await r.start();
    expect(bursts.take(3), [3, 16, 3]);
    expect(store.getCalls, containsAll(keys));
    await r.network.stop();
    r.kv.damage(keys.last);
    expect(await r.fresh().start(lockHeld: true), const Err<void, NetFailure>(NetFailure.storageCorrupt));
  });

  test('failed facade call forces snapshot export on next commit even when revision stays unchanged', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.factory.calls.clear();
    r.factory.errors['ingest'] = ['bad_input'];
    final sub = groupSubscription(relay);
    // Simulate an engine call that mutates MLS state (epoch 1 -> 9) before returning Err without bumping revision.
    r.factory.engines.last.rooms.first['epoch'] = 9;
    groupEvent(sub, 777, 1000);
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'export_state'), hasLength(1));
    await r.network.stop();
    await r.fresh().start(lockHeld: true);
    expect(r.factory.engines.last.rooms.first['epoch'], 9);
  });

  test('storage upgrade preserves the pre-migration compressed snapshot as state.prev', () async {
    await r.start();
    await send(r);
    await r.network.stop();
    final previous = await r.kv.get('mdk/state');
    r.factory.commit = '1' * 40;
    r.fresh();
    await r.network.start(lockHeld: true);
    expect(await r.kv.get('mdk/state.prev'), previous);
  });
  test('H16 internal command discards facade memory without retrying F18', () async {
    await r.start();
    final engines = r.factory.engines.length;
    r.factory.errors['app_send'] = ['internal'];
    expect(await send(r), isA<Err<SendReceipt, NetFailure>>());
    expect(r.factory.engines.length, engines + 1);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
  });
  test('a storage lock during background recovery stops quietly and permits restart after unlock', () async {
    final uncaught = <Object>[];
    r.hostStore = CrashKv(r.kv)
      ..beforeGet = (_) {
        if (!r.identity.unlocked) throw const StorageException(StorageFailure.locked);
      };
    r.fresh();
    final started = runZonedGuarded(() => r.network.start(lockHeld: true), (error, stack) => uncaught.add(error));
    expect(await started, const Ok<void, NetFailure>(null));
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.network.status.myOpen, 1);

    r.identity.unlocked = false;
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.visible));
    await r.settle();
    await Future<void>(() {});
    expect(uncaught, isEmpty);
    expect(r.network.status.myOpen, 0);

    r.identity.unlocked = true;
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.network.status.myOpen, 1);
  });
  test('a failed F34 cannot persist the preceding F15 in the next step', () async {
    await r.start();
    const room = RoomId('ab');
    final before = await r.kv.get('mdk/state');
    r.factory.errors['commit_refusals_ack'] = ['bad_input'];
    await expectLater(r.network.forget(room, mintRoomOpTicketForTest()), throwsException);

    await r.network.dropResend(SendReceipt(hexId(90)));
    expect(await r.kv.get('mdk/state'), before);
    expect((await r.network.rooms()).map((entry) => entry.id), [room]);
  });

  test('state corruption never deletes the saved snapshot or falls through to subscriptions', () async {
    await r.start();
    await r.network.stop();
    final state = await r.kv.get('mdk/state');
    r.factory.errors['open'] = ['state_corrupt'];
    r.fresh();
    expect(await r.network.start(lockHeld: true), const Err<void, NetFailure>(NetFailure.storageCorrupt));
    expect(await r.kv.get('mdk/state'), state);
    expect(r.pool.published, isEmpty);
  });
  test('R-REV admission outside an engine step rejects a foreign write token', () async {
    await r.start();
    await r.kv.write([Put(wtokenKey, Uint8List.fromList(List.filled(16, 7)))]);
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(60))));
    await r.settle();
    expect(await r.kv.get('mdk/in/${hexId(60)}'), isNull);
    expect(r.factory.calls.where((c) => c.$1 == 'ingest'), isEmpty);
    expect(await r.network.start(lockHeld: true), const Err<void, NetFailure>(NetFailure.reloadRequired));
  });
  test('RF-18 pages keep catchup unchanged until the final non-full EOSE page', () async {
    r.fresh(pageLimit: 2);
    await r.network.start(lockHeld: true);
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final first = r.pool.subscriptions.last.$2;
    r.pool.emit(RelayReceived(relay, first, NostrEvent.fromJson(event(70, time: 300))));
    r.pool.emit(RelayReceived(relay, first, NostrEvent.fromJson(event(71, time: 200))));
    await r.settle();
    expect(((await r.json('mdk/meta'))['catchup']! as JsonMap)['ab'], 0);
    r.pool.emit(RelayEose(relay, first));
    await r.settle();
    final next = r.pool.subscriptions.last;
    expect(next.$3['until'], 200);
    expect(r.pool.unsubscriptions, isNot(contains((relay, first))));
    r.pool.emit(RelayReceived(relay, first, NostrEvent.fromJson(event(73, time: 400))));
    r.pool.emit(RelayReceived(relay, next.$2, NostrEvent.fromJson(event(72, time: 100))));
    await r.settle();
    r.pool.emit(RelayEose(relay, next.$2));
    await r.settle();
    expect(((await r.json('mdk/meta'))['catchup']! as JsonMap)['ab'], 400);
    expect(r.pool.unsubscriptions, contains((relay, next.$2)));
    expect(r.pool.unsubscriptions, isNot(contains((relay, first))));
    r.pool.emit(RelayReceived(relay, first, NostrEvent.fromJson(event(74, time: 500))));
    await r.settle();
    expect(await r.kv.get('mdk/seen/${hexId(74)}'), isNotNull);
    expect(((await r.json('mdk/meta'))['catchup']! as JsonMap)['ab'], 500);
  });
  test('RF-18 each relay keeps its own page boundary and its unbounded subscription', () async {
    r.fresh(pageLimit: 2);
    await r.network.start(lockHeld: true);
    await r.clock.advance(const Duration(hours: 3));
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    final a = groupSubscription(relay);
    final b = groupSubscription(relay2);
    groupEvent(a, 80, 9000);
    groupEvent(a, 81, 8000);
    groupEvent(b, 82, 5000);
    groupEvent(b, 83, 4000);
    r.pool.emit(RelayEose(relay, a.$2));
    r.pool.emit(RelayEose(relay2, b.$2));
    await r.settle();

    final olderA = groupSubscription(relay);
    final olderB = groupSubscription(relay2);
    expect(olderA.$3['until'], 8000);
    expect(olderB.$3['until'], 4000);
    groupEvent(olderA, 84, 7000);
    groupEvent(olderB, 85, 3000);
    r.pool.emit(RelayEose(relay, olderA.$2));
    r.pool.emit(RelayEose(relay2, olderB.$2));
    await r.settle();

    expect(await r.kv.get('mdk/seen/${hexId(84)}'), isNotNull);
    expect(await r.kv.get('mdk/seen/${hexId(85)}'), isNotNull);
    expect(r.pool.unsubscriptions, containsAll([(relay, olderA.$2), (relay2, olderB.$2)]));
    expect(r.pool.unsubscriptions, isNot(contains((relay, a.$2))));
    expect(r.pool.unsubscriptions, isNot(contains((relay2, b.$2))));
  });
  test('RF-18 a relay lost before EOSE keeps its older range through catchup and restart', () async {
    r.fresh(pageLimit: 2);
    await r.network.start(lockHeld: true);
    await r.clock.advance(const Duration(hours: 3));
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    final a = groupSubscription(relay);
    final b = groupSubscription(relay2);
    groupEvent(a, 80, 9000);
    groupEvent(a, 81, 8000);
    groupEvent(b, 82, 7000);
    r.pool.emit(RelayEose(relay, a.$2));
    await r.settle();

    final olderA = groupSubscription(relay);
    expect(olderA.$3['until'], 8000);
    r.pool.emit(const RelayDisconnected(relay2));
    r.pool.emit(RelayEose(relay2, b.$2));
    groupEvent(olderA, 83, 6000);
    r.pool.emit(RelayEose(relay, olderA.$2));
    await r.settle();
    expect(((await r.json('mdk/meta'))['catchup']! as JsonMap)['ab'], 9000);

    await r.network.stop();
    r.fresh(pageLimit: 2);
    await r.network.start(lockHeld: true);
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final restoredA = groupSubscription(relay);
    expect(restoredA.$3['since'], 5400);
    r.pool.emit(RelayEose(relay, restoredA.$2));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    final restoredB = groupSubscription(relay2);
    expect(restoredB.$3['since'], b.$3['since']);
    expect(restoredB.$3['since']! as int, lessThan(1100));
    groupEvent(restoredB, 84, 1100);
    r.pool.emit(RelayEose(relay2, restoredB.$2));
    await r.settle();
    expect(await r.kv.get('mdk/seen/${hexId(84)}'), isNotNull);
    expect(((await r.json('mdk/meta'))['catchup']! as JsonMap)['ab'], 9000);
  });
  test('RF-19 a denied relay can retry and disconnect without reopening a healthy relay', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    r.pool.emit(const RelayOpened(relay2));
    await r.settle();
    final a = groupSubscription(relay);
    final b = groupSubscription(relay2);
    r.pool.emit(RelayEose(relay, a.$2));
    r.pool.emit(RelayClosed(relay2, b.$2, 'restricted'));
    await r.settle();

    await r.clock.advance(const Duration(seconds: 5));
    await r.settle();
    final retry = groupSubscription(relay2);
    expect(retry.$2, isNot(b.$2));
    expect(groupSubscription(relay), a);
    r.pool.emit(RelayClosed(relay2, retry.$2, 'restricted'));
    r.pool.emit(const RelayDisconnected(relay2));
    await r.settle();

    await r.clock.advance(const Duration(seconds: 15));
    groupEvent(a, 86, 1100);
    await r.settle();
    expect(groupSubscription(relay), a);
    expect(r.pool.unsubscriptions, isNot(contains((relay, a.$2))));
    expect(await r.kv.get('mdk/seen/${hexId(86)}'), isNotNull);
  });
  test('RF-19 persistent subscription denial becomes stuck then recovers after EOSE', () async {
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final sub = r.pool.subscriptions.last.$2;
    r.pool.emit(RelayClosed(relay, sub, 'restricted'));
    await r.settle();
    expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
    expect(r.network.status.roomOpen[const RoomId('ab')], 0);
    await r.clock.advance(const Duration(seconds: 5));
    await r.settle();
    expect(r.network.health(const RoomId('ab')), RoomHealth.stuck);
    r.pool.emit(RelayEose(relay, r.pool.subscriptions.last.$2));
    await r.settle();
    expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
    expect(r.network.status.roomOpen[const RoomId('ab')], 1);
    final recovered = r.pool.subscriptions.length;
    await r.clock.advance(const Duration(seconds: 15));
    await r.settle();
    expect(r.pool.subscriptions, hasLength(recovered));
  });
  test('rate-limited relay hint extends facade retry without persisting rejection text', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(10), false, 'rate-limited: secret', retryAfterMs: 8000));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 7999));
    await r.settle();
    expect(r.pool.published, hasLength(1));
    await r.clock.advance(const Duration(milliseconds: 1));
    await r.settle();
    expect(r.pool.published, hasLength(2));
  });
  test('fanout connects to configured lookup relays only for relay lists', () async {
    const recipient = 'wss://recipient.example';
    r.fresh(writeRelays: [relay2]);
    r.factory.initial['obligations'] = [
      obligation(5, kind: 'welcome', relays: [recipient]),
      obligation(6, kind: 'relay_list', roomId: null, relays: [relay]),
    ];
    await r.network.start(lockHeld: true);
    expect(r.pool.connections.any((targets) => targets.contains(recipient)), isFalse);
    expect(r.pool.connections.any((targets) => targets.contains(relay)), isTrue);
  });
  test('identity check requires an unknown same-slot event to be newer than our local package', () async {
    await r.start();
    r.pool.open.add(relay);
    final slot = ((await r.json('mdk/meta'))['kp']! as JsonMap)['slot_d']! as String;
    r.pool.reads.add(
      RelayRead([
        NostrEvent.fromJson(
          event(
            91,
            kind: 30443,
            time: 999,
            tags: [
              ['d', slot],
            ],
          ),
        ),
      ], completed: true),
    );
    expect(await r.network.identityUsedElsewhere(since: const Instant(998000)), isFalse);
    r.pool.reads.add(
      RelayRead([
        NostrEvent.fromJson(
          event(
            92,
            kind: 30443,
            time: 1001,
            tags: [
              ['d', slot],
            ],
          ),
        ),
      ], completed: true),
    );
    expect(await r.network.identityUsedElsewhere(since: const Instant(998000)), isTrue);
  });
  test('epoch_since uses the confirmed commit timestamp even when its clock is older', () async {
    final commit = obligation(5, kind: 'commit');
    (commit['event']! as JsonMap)['created_at'] = 100;
    r.factory.initial['obligations'] = [commit];
    await r.start();
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.pool.emit(RelayOk(relay, hexId(5), true, ''));
    await r.settle();
    expect(((await r.json('mdk/meta'))['epoch_since']! as JsonMap)['ab'], 100);
  });

  group('queued relay signals', () {
    const relay3 = 'wss://three.example';
    Iterable<String> methods(String name) => r.factory.calls.map((c) => c.$1).where((m) => m == name);

    Future<void> startWithThreeRelays() async {
      r.fresh(writeRelays: [relay, relay2, relay3]);
      await r.network.start(lockHeld: true);
    }

    Future<void> publishToThreeRelays() async {
      r.factory.initial['obligations'] = [
        obligation(5, kind: 'relay_list', roomId: null, relays: [relay, relay2, relay3]),
      ];
      await startWithThreeRelays();
      r.pool.emit(const RelayOpened(relay));
      r.pool.emit(const RelayOpened(relay2));
      r.pool.emit(const RelayOpened(relay3));
      await r.settle();
      expect(r.pool.published.map((p) => p.$1), unorderedEquals([relay, relay2, relay3]));
      r.factory.calls.clear();
    }

    test('a burst of opened relays restores connectivity and exports once', () async {
      await startWithThreeRelays();
      r.factory.calls.clear();
      r.pool.emit(const RelayOpened(relay));
      r.pool.emit(const RelayOpened(relay2));
      r.pool.emit(const RelayOpened(relay3));
      await r.settle();
      expect(methods('connectivity_restored'), hasLength(1));
      expect(methods('export_state'), hasLength(1));
      expect(r.pool.subscriptions.map((s) => s.$1).toSet(), {relay, relay2, relay3});
    });

    test('a burst of OKs for one event reports every target in one exported step', () async {
      await publishToThreeRelays();
      r.pool.emit(RelayOk(relay, hexId(5), true, ''));
      r.pool.emit(RelayOk(relay2, hexId(5), true, ''));
      r.pool.emit(RelayOk(relay3, hexId(5), true, ''));
      await r.settle();
      expect(methods('export_state'), hasLength(1));
      final reports = r.factory.calls.where((c) => c.$1 == 'attempt_report');
      expect(reports.map((c) => c.$2['target_index']), [0, 1, 2]);
      expect(r.factory.engines.last.obligations, isEmpty);
    });

    test('a disconnect between opens is handled in arrival order', () async {
      await r.start();
      r.factory.calls.clear();
      r.pool.emit(const RelayOpened(relay));
      r.pool.emit(const RelayDisconnected(relay));
      r.pool.emit(const RelayOpened(relay));
      await r.settle();
      expect(methods('connectivity_restored'), hasLength(2));
      final groups = r.pool.subscriptions.where((s) => s.$1 == relay && (s.$3['kinds']! as List).contains(445));
      expect(groups, hasLength(2));
      expect(r.pool.unsubscriptions, isNot(contains((relay, groups.last.$2))));
    });

    test('a facade error inside batched OKs reopens the saved state instead of keeping unexported changes', () async {
      await publishToThreeRelays();
      final saved = await r.kv.get('mdk/state');
      final engines = r.factory.engines.length;
      r.factory.errors['attempt_report'] = ['bad_input'];
      r.pool.emit(RelayOk(relay, hexId(5), true, ''));
      r.pool.emit(RelayOk(relay2, hexId(5), true, ''));
      r.pool.emit(RelayOk(relay3, hexId(5), true, ''));
      await r.settle();
      expect(methods('attempt_report'), hasLength(1));
      expect(r.factory.engines, hasLength(engines + 1));
      expect(await r.kv.get('mdk/state'), saved);
      final live = r.factory.engines.last.obligations.single;
      expect((live['targets']! as List).cast<JsonMap>().map((t) => t['status']), everyElement('not_attempted'));

      r.factory.calls.clear();
      r.pool.emit(const RelayDisconnected(relay));
      r.pool.emit(const RelayOpened(relay));
      await r.settle();
      expect(methods('export_state'), isNotEmpty);
      await r.network.stop();
      await r.fresh(writeRelays: [relay, relay2, relay3]).start(lockHeld: true);
      expect(r.factory.engines.last.obligations.single['targets'], live['targets']);
    });
  });

  group('row-only step export and delivery batching', () {
    Iterable<String> methods(String name) => r.factory.calls.map((c) => c.$1).where((m) => m == name);

    test('delivering multiple effects removes them in one non-exporting step without facade calls', () async {
      await r.start();
      r.factory.injected['ingest'] = [delivered(70), delivered(71), delivered(72)];
      r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(70))));
      await r.settle();
      expect(await r.kv.keys(prefix: 'mdk/fx/'), hasLength(3));

      final engineState = r.factory.engines.last.state;
      engineState['revision'] = (engineState['revision']! as int) + 1;
      r.factory.calls.clear();
      final writesBefore = r.kv.opLog.length;

      final received = <String>[];
      r.network.attachInbox((m) async => received.add(m.messageId));
      await r.settle();

      expect(received, [hexId(70), hexId(71), hexId(72)]);
      expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
      expect(methods('export_state'), isEmpty);
      expect(methods('state_revision'), isEmpty);
      expect(methods('rooms'), isEmpty);
      expect(methods('obligations'), isEmpty);

      final fxDeletes = r.kv.opLog
          .skip(writesBefore)
          .where((ops) => ops.whereType<Del>().any((d) => d.key.startsWith('mdk/fx/')))
          .toList();
      expect(fxDeletes, hasLength(1));
      expect(fxDeletes.single.whereType<Del>().where((d) => d.key.startsWith('mdk/fx/')), hasLength(3));
    });

    test('partial consumer failure deletes earlier acknowledged effects and keeps unacknowledged ones', () async {
      await r.start();
      r.factory.injected['ingest'] = [delivered(73), delivered(74)];
      r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(73))));
      await r.settle();
      r.factory.calls.clear();

      final seen = <String>[];
      r.network.attachInbox((m) async {
        if (m.messageId == hexId(74)) throw StateError('consumer_failure');
        seen.add(m.messageId);
      });
      await r.settle();

      expect(seen, [hexId(73)]);
      final remaining = await r.kv.keys(prefix: 'mdk/fx/');
      expect(remaining, hasLength(1));
      expect((await r.json(remaining.single))['app_event_id'], hexId(74));
      expect(methods('export_state'), isEmpty);

      await r.network.stop();
      r.fresh();
      final replayed = <String>[];
      r.network.attachInbox((m) async => replayed.add(m.messageId));
      await r.network.start(lockHeld: true);
      await r.settle();
      expect(replayed, [hexId(74)]);
      expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
    });

    test('EOSE catchup commit skips export_state when revision advanced and next engine step still exports', () async {
      await r.start();
      r.pool.emit(const RelayOpened(relay));
      r.pool.emit(const RelayOpened(relay2));
      await r.settle();
      final sub1 = groupSubscription(relay).$2;

      final engineState = r.factory.engines.last.state;
      engineState['revision'] = (engineState['revision']! as int) + 1;
      r.factory.calls.clear();

      r.pool.emit(RelayEose(relay, sub1));
      await r.settle();
      expect(methods('export_state'), isEmpty);

      r.pool.emit(const RelayDisconnected(relay));
      r.pool.emit(const RelayOpened(relay));
      await r.settle();
      expect(methods('export_state'), isNotEmpty);
    });
  });
}
