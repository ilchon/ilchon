@Tags(['host-unit'])
library;

import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/testing.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  late Rig r;
  setUp(() {
    r = Rig();
    r.factory.generatePackageRequests = true;
  });
  tearDown(() async {
    await r.dispose();
  });
  Future<void> acceptCurrent() async {
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final id = r.pool.published.last.$2.id;
    r.pool.emit(RelayOk(relay, id, true, ''));
    await r.settle();
  }

  test('ensureMyInviteRefPublished keeps the current key when offline or found on a write relay', () async {
    await r.start();
    await acceptCurrent();
    final current = r.pool.published.single.$2;
    r.pool.emit(const RelayDisconnected(relay));
    await r.settle();
    final token = mintPeerPayloadTokenForTest();
    await r.network.ensureMyInviteRefPublished(token);
    expect(r.network.myInviteRef, InviteRef(current.id));
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    r.pool.reads.add(RelayRead([current], completed: true));
    await r.network.ensureMyInviteRefPublished(token);
    expect(r.pool.reads, isEmpty);
    expect(r.pool.published, hasLength(1));
    expect(r.factory.calls.where((c) => c.$1 == 'key_package_publish'), hasLength(1));
    expect(r.network.myInviteRef, InviteRef(current.id));
  });

  test('ensureMyInviteRefPublished leaves the key alone when the relay read is incomplete', () async {
    await r.start();
    await acceptCurrent();
    final current = r.network.myInviteRef;
    r.pool.reads.add(const RelayRead([], completed: false));

    final ensuring = r.network.ensureMyInviteRefPublished(mintPeerPayloadTokenForTest());
    await r.settle();
    await r.clock.advance(const Duration(seconds: 60));
    await ensuring;
    expect(r.pool.reads, isEmpty);
    expect(r.factory.calls.where((call) => call.$1 == 'key_package_publish'), hasLength(1));
    expect(r.pool.published, hasLength(1));
    expect(r.network.myInviteRef, current);
  });

  test('an invite lookup from before locking does not replace the key package after restarting', () async {
    await r.start();
    await acceptCurrent();
    final lookup = Completer<RelayRead>();
    r.pool.pendingRead = lookup.future;
    final ensuring = r.network.ensureMyInviteRefPublished(mintPeerPayloadTokenForTest());
    await r.network.stop();
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    final current = r.network.myInviteRef;
    final published = r.pool.published.map((item) => item.$2.id).toSet();
    lookup.complete(const RelayRead([], completed: true));
    await r.settle();
    await r.clock.advance(const Duration(seconds: 60));
    await ensuring;
    expect(r.pool.published.map((item) => item.$2.id).toSet(), published);
    expect(r.network.myInviteRef, current);
  });

  test(
    'MC-06c ensureMyInviteRefPublished replaces a missing current key and returns on the first acceptance',
    () async {
      r.fresh(writeRelays: [relay]);
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      await acceptCurrent();
      final current = r.pool.published.single.$2;
      final stale = NostrEvent.fromJson(event(499, kind: 30443, tags: current.tags));
      r.pool.reads.add(RelayRead([stale], completed: true));
      final changes = <InviteRef?>[];
      final sub = r.network.myInviteRefChanges.listen((_) => changes.add(r.network.myInviteRef));
      addTearDown(sub.cancel);
      var returned = false;
      final ensuring = r.network.ensureMyInviteRefPublished(mintPeerPayloadTokenForTest()).then((_) => returned = true);
      await r.settle();
      expect(returned, isFalse);
      final replacement = r.pool.published.last.$2;
      expect(replacement.id, isNot(current.id));
      expect(r.network.myInviteRef, InviteRef(current.id));
      expect(changes, isEmpty);
      final kp = (await r.json('mdk/meta'))['kp'] as JsonMap;
      expect(kp['pending_event_id'], replacement.id);

      r.pool.emit(RelayOk(relay, replacement.id, true, ''));
      await r.settle();
      await r.clock.advance(const Duration(milliseconds: 20));
      expect(returned, isTrue);
      await ensuring;
      expect(changes, [InviteRef(replacement.id)]);
      expect(r.network.myInviteRef, InviteRef(replacement.id));
    },
  );

  test('T-KP-01 H22 first package is signed and persisted before any byte leaves', () async {
    await r.start();
    expect(r.factory.calls.where((c) => c.$1 == 'sign_complete'), hasLength(1));
    final calls = r.factory.calls.map((c) => c.$1).toList();
    final signed = calls.indexOf('sign_complete');
    expect(calls.skip(signed + 1), contains('export_state'));
    expect(r.pool.published, isEmpty);
    expect((await r.json('mdk/meta'))['kp'], containsPair('rotation_owed', true));
    await acceptCurrent();
    expect(r.network.myInviteRef, isNotNull);
  });
  test('T-KP-02 virtual seven days creates rotation without restarting', () async {
    await r.start();
    await acceptCurrent();
    await r.clock.advance(const Duration(days: 7));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'key_package_publish').length, greaterThanOrEqualTo(2));
  });
  test('T-KP-03 old current remains until replacement receives an acknowledgement', () async {
    await r.start();
    await acceptCurrent();
    final old = r.network.myInviteRef;
    final meta = await r.json('mdk/meta');
    final kp = meta['kp']! as JsonMap;
    await r.clock.advance(Duration(milliseconds: (kp['next_refresh_ms']! as int) - r.clock.now().epochMs));
    await r.settle();
    expect(r.network.myInviteRef, old);
    final pending = (await r.json('mdk/meta'))['kp']! as JsonMap;
    expect(pending['pending_event_id'], isNotNull);
    expect(r.factory.calls.where((c) => c.$1 == 'key_package_retire'), isEmpty);
  });
  test('T-KP-05 replacement acknowledgement promotes key and retires old in one write', () async {
    await r.start();
    await acceptCurrent();
    final old = r.network.myInviteRef;
    final kp = (await r.json('mdk/meta'))['kp']! as JsonMap;
    await r.clock.advance(Duration(milliseconds: (kp['next_refresh_ms']! as int) - r.clock.now().epochMs));
    await r.settle();
    final pending = ((await r.json('mdk/meta'))['kp']! as JsonMap)['pending_event_id']! as String;
    r.pool.emit(RelayOk(relay, pending, true, ''));
    await r.settle();
    expect(r.network.myInviteRef?.value, pending);
    expect(r.network.myInviteRef, isNot(old));
    expect(r.factory.calls.lastWhere((c) => c.$1 == 'key_package_retire').$2['event_id'], old?.value);
  });
  test('H22 locked signer retains pending request for open after unlock', () async {
    r.identity.unlocked = false;
    await r.start();
    expect(r.factory.calls.where((c) => c.$1 == 'sign_complete'), isEmpty);
    await r.network.stop();
    r.identity.unlocked = true;
    r.fresh();
    await r.network.start(lockHeld: true);
    expect(r.factory.calls.where((c) => c.$1 == 'sign_complete'), hasLength(1));
  });
  test('T-KP-04 retired key is swept after the 24 hour grace period', () async {
    await r.start();
    await acceptCurrent();
    final old = r.network.myInviteRef;
    final kp = (await r.json('mdk/meta'))['kp']! as JsonMap;
    await r.clock.advance(Duration(milliseconds: (kp['next_refresh_ms']! as int) - r.clock.now().epochMs));
    await r.settle();
    final pending = ((await r.json('mdk/meta'))['kp']! as JsonMap)['pending_event_id']! as String;
    r.pool.emit(RelayOk(relay, pending, true, ''));
    await r.settle();
    r.clock.setWallClock(Instant(r.clock.now().epochMs + 86400000));
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.visible));
    await r.settle();
    expect(
      (r.factory.engines.last.state['kp']! as List).cast<JsonMap>().any((k) => k['event_id'] == old?.value),
      isFalse,
    );
  });
}
