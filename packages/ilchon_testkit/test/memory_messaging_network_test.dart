import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _words = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
const _other = 'legal winner thank year wave sausage worth useful legal winner thank yellow';

void main() {
  late VirtualClock clock;
  late MemoryRelay relay;
  late PeerId peer;
  setUp(() async {
    clock = VirtualClock(const Instant(1800000000000));
    relay = MemoryRelay(clock);
    peer = PeerId((await FakeIdentityDerivation().pubkeyOf(_words) as Ok<String, IdentityFailure>).value);
  });

  test('verified inbox injection preserves acknowledgement, rejection and unavailable transport', () async {
    final endpoint = relay.endpoint(peer);
    addTearDown(endpoint.close);
    const message = InboundMessage(
      room: RoomId('verified'),
      sender: PeerId('remote'),
      content: '{}',
      claimedAtS: 0,
      messageId: 'one',
      seq: 7,
    );
    await expectLater(endpoint.deliverVerified(message), throwsStateError);
    await endpoint.start(lockHeld: true);
    final release = Completer<void>();
    endpoint.attachInbox((event) {
      expect(event, message);
      return release.future;
    });
    var acknowledged = false;
    final pending = endpoint.deliverVerified(message).then((_) => acknowledged = true);
    await clock.pump();
    expect(acknowledged, false);
    release.complete();
    await pending;
    expect(acknowledged, true);
    endpoint.attachInbox((_) async => throw StateError('write failed'));
    await expectLater(endpoint.deliverVerified(message), throwsStateError);
    await endpoint.stop();
    await expectLater(endpoint.deliverVerified(message), throwsStateError);
  });

  test('temporary lookup chooses newest copy, breaks ties by bytes, and rejects future events', () async {
    final records = relay.records(peer);
    final handle = await records.deriveRecordIdentity(_words);
    Uint8List body(int v) => Uint8List(32768)..[0] = v;
    relay.replaceRecordCopies(peer, [
      RecordCopy(url: 'wss://relay.coinos.io', answered: true, body: body(2), createdAtS: 1800000000),
      RecordCopy(url: 'wss://relay.primal.net', answered: true, body: body(3), createdAtS: 1800000000),
      RecordCopy(url: 'wss://relay.nostr.net', answered: true, body: body(9), createdAtS: 1800086401),
    ]);
    expect((await records.fetchRecordsFor(handle))!.first, 3);
    await handle.forget();
    await expectLater(records.fetchRecordsFor(handle), throwsStateError);
  });

  test('temporary lookup distinguishes empty, unreachable and corrupt copies', () async {
    final records = relay.records(peer);
    final handle = await records.deriveRecordIdentity(_words);
    expect(await records.fetchRecordsFor(handle), isNull);
    relay.replaceRecordCopies(peer, [const RecordCopy(url: 'wss://relay.coinos.io', answered: false)]);
    await expectLater(
      records.fetchRecordsFor(handle),
      throwsA(isA<RecordStoreException>().having((e) => e.failure, 'failure', RecordFailure.network)),
    );
    relay.replaceRecordCopies(peer, [
      RecordCopy(url: 'wss://relay.coinos.io', answered: true, body: Uint8List(3), createdAtS: 1800000000),
    ]);
    await expectLater(
      records.fetchRecordsFor(handle),
      throwsA(isA<RecordStoreException>().having((e) => e.failure, 'failure', RecordFailure.corrupt)),
    );
    await handle.forget();
  });

  test('transport hands back one receipt for one key and retries a rejected inbox consumer', () async {
    final cores = <RealCore>[];
    Future<RealCore> make(String words) async {
      final id = PeerId((await FakeIdentityDerivation().pubkeyOf(words) as Ok<String, IdentityFailure>).value);
      final core = RealCore(
        vault: MemoryProfileVault(clock),
        network: relay.endpoint(id),
        records: relay.records(id),
        clock: clock,
        entropy: SeededEntropy(words),
        identityDerivation: FakeIdentityDerivation(),
      );
      cores.add(core);
      await core.start(lockHeld: true);
      await core.createIdentityFromWords(words, pin: '482915');
      return core;
    }

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await clock.pump();
        await relay.flush();
        for (final core in cores) {
          await core.idle;
        }
      }
    }

    final a = await make(_words);
    final b = await make(_other);
    addTearDown(() async {
      for (final core in cores) {
        await core.dispose();
      }
    });
    await a.startConnect();
    await b.startConnect();
    final qa = (a.connect.current as ConnectShowing).payload;
    final qb = (b.connect.current as ConnectShowing).payload;
    await a.submitScan(qb);
    await b.submitScan(qa);
    await settle();
    final net = relay.endpoint(a.me.current!.pubkey);
    final receiving = relay.endpoint(b.me.current!.pubkey);
    var attempts = 0;
    var accepted = 0;
    receiving.attachInbox((message) async {
      attempts++;
      if (attempts == 1) throw StateError('retry');
      accepted++;
    });
    await a.sendChat(b.me.current!.pubkey, '한 번');
    final tx = net.handed.last;
    final receipt = await net.receiptFor(tx.key);
    final again = await net.send(
      tx.room,
      PeerPayload(tx.content),
      tx.key,
      kind: tx.kind,
      tags: tx.tags,
      createdAtS: tx.createdAtS,
    );
    expect(again, Ok<SendReceipt, NetFailure>(receipt));
    expect(tx.kind, 4242);
    expect(tx.tags, [
      ['seq', clock.now().epochMs.toString()],
    ]);
    expect(tx.createdAtS, clock.now().epochMs ~/ 1000);
    await relay.flush();
    expect(accepted, 0);
    await relay.flush();
    expect(accepted, 1);
    expect(attempts, 2);
    expect(relay.sent.where((m) => m.key == tx.key).length, 1);
    expect(await net.pendingOutbox(tx.room), isEmpty);
    expect(utf8.decode(tx.content), contains('한 번'));
  });
}
