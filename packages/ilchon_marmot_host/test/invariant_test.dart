@Tags(['host-unit'])
library;

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'host_test.dart' show send;

void main() {
  test(
    'INV-1 INV-2 INV-5 INV-6 INV-9 INV-10 INV-12 two hosts deliver one durable outbox item once across replay',
    () async {
      final a = Rig();
      final b = Rig();
      b.identity.publicKey = peer;
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await a.start();
      await b.start();
      final received = <InboundMessage>[];
      b.network.attachInbox((m) async {
        received.add(m);
      });
      a.pool.open.add(relay);
      a.pool.onPublish = (_, e) {
        if (e.kind != 445) return;
        b.factory.inboundEffects[e.id] = [
          {...delivered(1010), 'sender': me, 'content': e.content},
        ];
        b.pool.emit(RelayReceived(relay, 'group:ab', e));
        a.pool.emit(RelayOk(relay, e.id, true, ''));
      };
      final receipt = await send(a);
      await a.settle();
      await b.settle();
      expect(receipt, Ok<SendReceipt, NetFailure>(SendReceipt(hexId(1010))));
      expect(received.single.messageId, hexId(1010));
      expect(received.single.sender, const PeerId(me));
      expect(received.single.content, '안녕');
      expect(await a.kv.keys(prefix: 'mdk/own/'), ['mdk/own/${hexId(1010)}']);
      expect((await a.json('mdk/own/${hexId(1010)}'))['status'], 'published');
      for (final duty in a.factory.engines.last.obligations) {
        expect(duty['mls'], isNot('pending'));
        expect((duty['targets']! as List).cast<JsonMap>().any((t) => t['status'] == 'accepted'), isTrue);
      }
      for (final host in [a, b]) {
        expect(await host.kv.keys(prefix: 'mdk/in/'), isEmpty);
        expect(await host.kv.keys(prefix: 'mdk/park/'), isEmpty);
        final meta = await host.json('mdk/meta');
        for (final key in ['refetch', 'stall', 'self_update_owed']) {
          expect(meta[key], isEmpty);
        }
      }
      expect(await b.kv.keys(prefix: 'mdk/fx/'), isEmpty);
      final event = a.pool.published.single.$2;
      b.pool.emit(RelayReceived(relay, 'group:ab', event));
      await b.settle();
      expect(received, hasLength(1));
      await a.network.stop();
      a.fresh();
      await a.network.start(lockHeld: true);
      expect(await send(a), receipt);
      expect(a.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
    },
  );
  test('INV-3 INV-7 INV-8 INV-11 hosts drive facade convergence to stable within the virtual time bound', () async {
    final a = Rig();
    final b = Rig();
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    a.factory.initial['rooms'] = [room(lifecycle: 'converging', epoch: 2)];
    b.factory.initial['rooms'] = [room(lifecycle: 'converging', epoch: 3)];
    a.factory.convergeEpoch = 4;
    b.factory.convergeEpoch = 4;
    await a.start();
    await b.start();
    expect(a.factory.engines.last.rooms, b.factory.engines.last.rooms);
    expect(a.factory.engines.last.rooms.single['lifecycle'], 'stable');
    expect(a.factory.hydration, isEmpty);
    expect(b.factory.hydration, isEmpty);
    expect(a.factory.errors, isEmpty);
    expect(b.factory.errors, isEmpty);
    expect(a.clock.now().epochMs - 1000000, lessThan(15000));
  });
}
