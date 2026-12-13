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
  test('quota recovery prunes half-retention seen records after one minute without repeating send', () async {
    await r.put('mdk/seen/${hexId(1)}', {'code': 'processed', 'created_at': r.clock.now().epochMs ~/ 1000 - 5 * 86400});
    await r.start();
    r.kv.failNextWrite(failure: StorageFailure.quota);
    await send(r);
    expect(await r.kv.get('mdk/seen/${hexId(1)}'), isNotNull);
    await r.clock.advance(const Duration(seconds: 60));
    await r.settle();
    expect(await r.kv.get('mdk/seen/${hexId(1)}'), isNull);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
  });
  test('repeated quota failure stops with the closed diagnostic code', () async {
    await r.start();
    r.kv.failNextWrite(failure: StorageFailure.quota);
    await send(r);
    r.kv.failNextWrite(failure: StorageFailure.quota);
    await r.clock.advance(const Duration(seconds: 60));
    await r.settle();
    expect(r.observer.diagnostics, [HostDiagnostic.storageFull]);
    expect(await send(r, key: 'second'), const Err<SendReceipt, NetFailure>(NetFailure.offline));
  });
  test('snapshot warning measurements stay separate from fixed support diagnostics', () async {
    r.factory.initial['padding'] = 'x' * (2 * 1024 * 1024);
    await r.start();
    expect(r.observer.measurements.any((m) => m.snapshotWarning && m.snapshotBytes > 2 * 1024 * 1024), isTrue);
    expect(r.observer.diagnostics, isEmpty);
  });
  test('park eviction emits only the fixed code while conformance receives the count', () async {
    await r.start();
    await r.network.stop();
    await r.put('mdk/park/${hexId(2)}', {
      'event': event(2),
      'code': 'unknown_group',
      'tries': 20,
      'parked_ms': r.clock.now().epochMs - 7 * 86400000,
    });
    final meta = await r.json('mdk/meta');
    meta['maint_ms'] = r.clock.now().epochMs - 86400000;
    await r.put('mdk/meta', meta);
    r.fresh();
    await r.network.start(lockHeld: true);
    expect(r.observer.diagnostics, [HostDiagnostic.parkedDropped]);
    expect(r.observer.measurements.any((m) => m.parkedDropped == 1), isTrue);
  });
  Future<void> seedInputs(int count, {int rooms = 1}) async {
    final views = <JsonMap>[];
    for (var i = 0; i < rooms; i++) {
      final view = room(id: 'a${i.toRadixString(16)}');
      view['nostr_group_id'] = hexId(9000 + i);
      views.add(view);
    }
    r.factory.initial['rooms'] = views;
    for (var i = 0; i < count; i++) {
      final e = event(
        100 + i,
        tags: [
          ['h', hexId(9000 + i % rooms)],
        ],
      );
      await r.put('mdk/in/${e['id']}', {
        'event': e,
        'relay': relay,
        'first_ms': r.clock.now().epochMs,
        'tries': 0,
        'last_code': null,
      });
    }
    r.factory.errors['ingest'] = List.filled(count, 'transient');
  }

  test('room admission cap refuses only that room input and preserves its refetch timestamp', () async {
    await seedInputs(512);
    await r.start();
    final incoming = event(
      999,
      time: 17,
      tags: [
        ['h', hexId(9000)],
      ],
    );
    r.pool.emit(RelayReceived(relay, 'group:a0', NostrEvent.fromJson(incoming)));
    await r.settle();
    expect(await r.kv.keys(prefix: 'mdk/in/'), hasLength(512));
    expect(((await r.json('mdk/meta'))['refetch']! as JsonMap)['a0'], 17);
    expect(r.factory.calls.where((c) => c.$1 == 'ingest' && (c.$2['event']! as JsonMap)['id'] == hexId(999)), isEmpty);
  });
  test('account admission cap applies across rooms without creating a refetch for an unknown group', () async {
    await seedInputs(2048, rooms: 5);
    await r.start();
    final unknown = event(
      9999,
      tags: [
        ['h', hexId(999999)],
      ],
    );
    r.pool.emit(RelayReceived(relay, 'group:unknown', NostrEvent.fromJson(unknown)));
    await r.settle();
    expect(await r.kv.keys(prefix: 'mdk/in/'), hasLength(2048));
    expect((await r.json('mdk/meta'))['refetch'], isEmpty);
    expect(await r.kv.get('mdk/seen/${hexId(9999)}'), isNull);
  });
  test('invite cap retains the newest fifty authenticated invitations', () async {
    await r.start();
    for (var i = 0; i < 51; i++) {
      r.pool.emit(RelayReceived(relay, 'welcome', NostrEvent.fromJson(event(100 + i, kind: 1059))));
    }
    await r.settle();
    expect(await r.kv.keys(prefix: 'mdk/inv/'), hasLength(50));
    expect(await r.kv.get('mdk/inv/${hexId(100)}'), isNull);
    expect(await r.kv.get('mdk/inv/${hexId(150)}'), isNotNull);
  });
  test('park cap evicts oldest blocked inputs without admitting them to the facade', () async {
    await seedInputs(257);
    await r.put('mdk/meta', {
      'unreadable': ['a0'],
    });
    await r.start();
    expect(await r.kv.keys(prefix: 'mdk/park/'), hasLength(256));
    expect(await r.kv.get('mdk/park/${hexId(100)}'), isNull);
    expect(r.factory.calls.where((c) => c.$1 == 'ingest'), isEmpty);
    expect(r.observer.diagnostics, contains(HostDiagnostic.parkedDropped));
  });
  test('daily seen retention removes old events while retaining recent ones', () async {
    await r.put('mdk/seen/${hexId(1)}', {
      'code': 'processed',
      'created_at': r.clock.now().epochMs ~/ 1000 - 9 * 86400 - 1,
    });
    await r.put('mdk/seen/${hexId(2)}', {'code': 'processed', 'created_at': r.clock.now().epochMs ~/ 1000 - 8 * 86400});
    await r.start();
    expect(await r.kv.get('mdk/seen/${hexId(1)}'), isNull);
    expect(await r.kv.get('mdk/seen/${hexId(2)}'), isNotNull);
  });
  test('compressed state budget refuses group input while welcome and own send remain available', () async {
    r.stateCodec = BudgetCodec(8 * 1024 * 1024 + 1);
    await r.start();
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(90))));
    r.pool.emit(RelayReceived(relay, 'welcome', NostrEvent.fromJson(event(91, kind: 1059))));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'ingest'), isEmpty);
    expect(await r.kv.get('mdk/inv/${hexId(91)}'), isNotNull);
    expect(await send(r), isA<Ok<SendReceipt, NetFailure>>());
    expect(r.network.health(const RoomId('ab')), RoomHealth.stuck);
  });

  test('startup drains every admitted input in bounded batches before daily maintenance', () async {
    await seedInputs(1300, rooms: 3);
    r.factory.errors.clear();
    await r.start();
    expect(r.factory.ingestsAtFirstSweep, 1300);
    expect(await r.kv.keys(prefix: 'mdk/in/'), isEmpty);
  });

  test('new user send prunes recoverable storage before retrying without waiting for the minute timer', () async {
    await r.put('mdk/seen/${hexId(1)}', {'code': 'processed', 'created_at': r.clock.now().epochMs ~/ 1000 - 5 * 86400});
    await r.start();
    r.kv.failNextWrite(failure: StorageFailure.quota);
    await send(r);
    expect(await send(r, key: 'new-action'), isA<Ok<SendReceipt, NetFailure>>());
    expect(await r.kv.get('mdk/seen/${hexId(1)}'), isNull);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(2));
  });
}
