import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

RoomTag tagOf(String code) => RoomTag(sha256.convert(utf8.encode(code)).toString().substring(0, 32));

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());
  Future<(RealCore, RealCore)> pair() async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    await r.pair(a, b);
    await r.clock.advance(const Duration(seconds: 2));
    return a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? (a, b) : (b, a);
  }

  Future<void> proof(RealCore low, RealCore high, RoomId room, String code, String id) => r.relay
      .endpoint(high.me.current!.pubkey)
      .deliverVerified(
        InboundMessage(
          room: room,
          sender: low.me.current!.pubkey,
          content: jsonEncode({'t': 'hello', 'v': 1, 'code': code}),
          claimedAtS: r.clock.now().epochMs ~/ 1000,
          messageId: id,
          seq: 0,
        ),
      );
  Future<RoomId> sendRoom(RealCore sender, RealCore peer) async {
    await sender.sendChat(peer.me.current!.pubkey, '방 확인');
    return r.relay.endpoint(sender.me.current!.pubkey).handed.last.room;
  }

  test('S-CH-STALE: ordinary older Welcome cannot displace the current room', () async {
    final (low, high) = await pair();
    final old = r.relay.roomFor(low.me.current!.pubkey, high.me.current!.pubkey);
    r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, at: r.clock.now().epochMs - 10000);
    await r.settle();
    expect(await sendRoom(high, low), old);
  });
  test('S-CH-SPAM-MOVE: ordinary remote moves obey their own daily limit', () async {
    final (low, high) = await pair();
    RoomId? last;
    for (var i = 0; i < 3; i++) {
      final invite = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey);
      await r.settle();
      if (i < 2) {
        expect(await sendRoom(high, low), invite.room);
        last = invite.room;
      } else {
        expect(await sendRoom(high, low), last);
      }
      r.clock.setWallClock(Instant(r.clock.now().epochMs + 60001));
    }
  });
  test('S-CH-PREVIEW: tagged candidate waits for proof; proof pins and untagged moves cannot displace it', () async {
    final (low, high) = await pair();
    await low.startConnect();
    await high.startConnect();
    final lowQr = (low.connect.current as ConnectShowing).payload;
    final own = decodeConnectPayload((high.connect.current as ConnectShowing).payload)!;
    final old = r.relay.roomFor(low.me.current!.pubkey, high.me.current!.pubkey);
    await high.submitScan(lowQr);
    await r.settle();
    final untagged = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey);
    await r.settle();
    expect((await r.relay.endpoint(high.me.current!.pubkey).rooms()).map((r) => r.id), isNot(contains(untagged.room)));
    final tagged = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, tag: tagOf(own.code));
    await r.settle();
    expect(await sendRoom(high, low), old);
    expect((await r.relay.endpoint(high.me.current!.pubkey).rooms()).map((r) => r.id), contains(tagged.room));
    await proof(low, high, tagged.room, own.code, 'candidate-proof');
    expect(await sendRoom(high, low), tagged.room);
    r.clock.setWallClock(Instant(r.clock.now().epochMs + 60001));
    r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey);
    await r.settle();
    expect(await sendRoom(high, low), tagged.room);
  });
  test('S-CH-PREVIEW rescan discards candidates from the previous scan', () async {
    final (low, high) = await pair();
    await low.startConnect();
    await high.startConnect();
    final qr = (low.connect.current as ConnectShowing).payload;
    final own = decodeConnectPayload((high.connect.current as ConnectShowing).payload)!;
    await high.submitScan(qr);
    await r.settle();
    final tagged = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, tag: tagOf(own.code));
    await r.settle();
    await high.submitScan(qr);
    await r.settle();
    expect((await r.relay.endpoint(high.me.current!.pubkey).rooms()).map((r) => r.id), isNot(contains(tagged.room)));
  });
  test('S-DEV-PIN-STALE: matching tag bypasses stale time', () async {
    final (low, high) = await pair();
    await high.startConnect();
    final own = decodeConnectPayload((high.connect.current as ConnectShowing).payload)!;
    final tagged = r.relay.injectInvite(
      low.me.current!.pubkey,
      high.me.current!.pubkey,
      tag: tagOf(own.code),
      at: r.clock.now().epochMs - 1000000,
    );
    await r.settle();
    expect(await sendRoom(high, low), tagged.room);
  });
  test('S-CH-PREVIEW deletion drops unbound candidate rooms', () async {
    final (low, high) = await pair();
    await low.startConnect();
    await high.startConnect();
    final own = decodeConnectPayload((high.connect.current as ConnectShowing).payload)!;
    await high.submitScan((low.connect.current as ConnectShowing).payload);
    await r.settle();
    final invite = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, tag: tagOf(own.code));
    await r.settle();
    await high.deleteContact(low.me.current!.pubkey);
    await r.settle();
    expect((await r.relay.endpoint(high.me.current!.pubkey).rooms()).map((r) => r.id), isNot(contains(invite.room)));
    expect(high.contacts.current, isEmpty);
  });

  test('S-CH-PREVIEW expiry settles newest unproved candidate when the current room is not pinned', () async {
    final (low, high) = await pair();
    await low.startConnect();
    await high.startConnect();
    final own = decodeConnectPayload((high.connect.current as ConnectShowing).payload)!;
    await high.submitScan((low.connect.current as ConnectShowing).payload);
    await r.settle();
    final first = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, tag: tagOf(own.code));
    await r.settle();
    r.clock.setWallClock(Instant(r.clock.now().epochMs + 1000));
    final second = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, tag: tagOf(own.code));
    await r.settle();
    r.clock.setWallClock(Instant(r.clock.now().epochMs + 660001));
    await r.clock.advance(const Duration(seconds: 20));
    await r.settle();
    expect(await sendRoom(high, low), second.room);
    expect((await r.relay.endpoint(high.me.current!.pubkey).rooms()).map((r) => r.id), isNot(contains(first.room)));
  });

  test('S-DEV-REOPEN-PIN: a matching tagged proof can replace an already pinned candidate', () async {
    final (low, high) = await pair();
    await low.startConnect();
    await high.startConnect();
    final own = decodeConnectPayload((high.connect.current as ConnectShowing).payload)!;
    await high.submitScan((low.connect.current as ConnectShowing).payload);
    await r.settle();
    final first = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, tag: tagOf(own.code));
    await r.settle();
    await proof(low, high, first.room, own.code, 'first-pinned');
    expect(await sendRoom(high, low), first.room);
    final second = r.relay.injectInvite(low.me.current!.pubkey, high.me.current!.pubkey, tag: tagOf(own.code));
    await r.settle();
    expect(await sendRoom(high, low), first.room);
    await proof(low, high, second.room, own.code, 'second-pinned');
    expect(await sendRoom(high, low), second.room);
  });
}
