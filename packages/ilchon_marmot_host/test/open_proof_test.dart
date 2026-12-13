@Tags(['host-unit'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'host_test.dart' show send;

JsonMap _state(Uint8List bytes) => jsonDecode(utf8.decode(bytes.sublist(26))) as JsonMap;

void main() {
  late Rig r;
  late List<JsonMap> proofRequests;
  late List<(JsonMap, List<String>)> openingWrites;

  setUp(() {
    r = Rig();
    r.factory.requireProof = true;
    proofRequests = [];
    r.identity.beforeSign = (requests) {
      for (final request in requests) {
        if ((request.fields['unsigned']! as JsonMap)['kind'] == 450) {
          expect(r.factory.calls.last.$1, 'open');
          proofRequests.add(request.fields);
        }
      }
    };
    openingWrites = [];
    r.hostStore = CrashKv(r.kv)
      ..before = (ops) {
        if (r.pool.connections.isEmpty) {
          for (final op in ops) {
            if (op case Put(key: 'mdk/state', :final value)) {
              openingWrites.add((_state(value), ops.whereType<Put>().map((put) => put.key).toList()));
            }
          }
        }
        return false;
      };
    r.fresh();
    addTearDown(r.dispose);
  });

  for (final bundle in [false, true]) {
    test('first open signs before reading rooms and saves once (F35 bundle: $bundle)', () async {
      r.factory.proofReturnsBundle = bundle;
      r.factory.injected['sign_complete'] = [delivered(80)];
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      final calls = r.factory.calls.map((call) => call.$1).toList();
      expect(calls.skip(calls.indexOf('open')).take(3), ['open', 'sign_complete', 'rooms']);
      expect(proofRequests, hasLength(1));
      final (state, keys) = openingWrites.single;
      expect(state, containsPair('proof_signed', true));
      expect(state, isNot(contains('pending_proof')));
      final effectKey = keys.singleWhere((key) => key.startsWith('mdk/fx/'));
      expect(await r.json(effectKey), delivered(80));

      await r.network.stop();
      r.factory.calls.clear();
      r.fresh();
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      expect(r.factory.calls.map((call) => call.$1), isNot(contains('sign_complete')));
      expect(proofRequests, hasLength(1));
    });

    test('reopen marks a rollback reported after signing as unreadable (F35 bundle: $bundle)', () async {
      r.factory.requireProof = false;
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      await r.network.stop();
      final original = await r.kv.get('mdk/state');

      r.factory
        ..requireProof = true
        ..proofReturnsBundle = bundle
        ..proofRestoration['hydration_rollbacks'] = ['ab'];
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      expect(r.network.health(const RoomId('ab')), RoomHealth.unreadable);
      expect(await r.kv.get('mdk/state.orphan'), original);
    });

    test('reopen marks a quarantine reported after signing as unreadable (F35 bundle: $bundle)', () async {
      r.factory.requireProof = false;
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      await r.network.stop();

      r.factory
        ..requireProof = true
        ..proofReturnsBundle = bundle
        ..proofRestoration['quarantined'] = ['ab'];
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      expect(r.network.health(const RoomId('ab')), RoomHealth.unreadable);
    });
  }

  test('a rolled-back room missing from the reopened room list still reports unreadable', () async {
    r.factory.requireProof = false;
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    await r.network.stop();
    final original = await r.kv.get('mdk/state');

    r.factory
      ..requireProof = true
      ..proofRestoration['hydration_rollbacks'] = ['ab']
      ..proofUnavailableRooms.add('ab');
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    expect(await r.kv.get('mdk/state.orphan'), original);
    expect(r.network.health(const RoomId('ab')), RoomHealth.unreadable);
  });

  test('a lock during signing saves the pending proof for the next start', () async {
    final record = r.identity.beforeSign!;
    r.identity.beforeSign = (requests) {
      record(requests);
      r.identity.unlocked = false;
    };
    expect(await r.network.start(lockHeld: true), isA<Err<void, NetFailure>>());
    expect(r.pool.connections, isEmpty);
    expect(
      r.factory.calls.map((call) => call.$1),
      isNot(anyElement(isIn(['sign_complete', 'rooms', 'obligations', 'state_revision']))),
    );
    expect(openingWrites.single.$1['pending_proof'], proofRequests.single);
    expect(_state((await r.kv.get('mdk/state'))!)['pending_proof'], proofRequests.single);

    r.identity
      ..unlocked = true
      ..beforeSign = record;
    await r.clock.advance(const Duration(seconds: 10));
    r.fresh();
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    expect(proofRequests.last, proofRequests.first);
    expect(proofRequests, hasLength(2));
    expect(openingWrites.last.$1, containsPair('proof_signed', true));
  });

  for (final rejected in [true, false]) {
    test('F35 ${rejected ? 'rejection' : 'still needing a signature'} stops startup and retains the proof', () async {
      if (rejected) {
        r.factory.errors['sign_complete'] = ['bad_input'];
      } else {
        r.factory.repeatProof = true;
      }
      expect(await r.network.start(lockHeld: true), isA<Err<void, NetFailure>>());
      final calls = r.factory.calls.map((call) => call.$1);
      expect(calls.where((method) => method == 'sign_complete'), hasLength(1));
      expect(calls, isNot(contains('rooms')));
      expect(r.pool.connections, isEmpty);
      expect(r.observer.diagnostics.map((diagnostic) => diagnostic.code), ['MDK_OPEN_SIGNATURE_FAILED']);
      expect(openingWrites.single.$1['pending_proof'], proofRequests.single);
    });
  }

  test('recovery signs an invalidated proof before querying rooms', () async {
    r.factory.requireProof = false;
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    r.factory.calls.clear();
    r.factory.requireProof = true;
    r.factory.errors['app_send'] = ['internal'];
    expect(await send(r), isA<Err<SendReceipt, NetFailure>>());
    final calls = r.factory.calls.map((call) => call.$1).toList();
    expect(calls.skip(calls.indexOf('open')).take(3), ['open', 'sign_complete', 'rooms']);
    expect(proofRequests, hasLength(1));
    expect(_state((await r.kv.get('mdk/state'))!), containsPair('proof_signed', true));
    expect(await send(r), isA<Ok<SendReceipt, NetFailure>>());
  });
}
