import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());

  Future<(RealCore, RealCore)> pair() async {
    final first = await r.make(wordsA);
    final second = await r.make(wordsB);
    await r.pair(first, second);
    return first.me.current!.pubkey.hex.compareTo(second.me.current!.pubkey.hex) < 0
        ? (first, second)
        : (second, first);
  }

  final payloads = <RealCore, String>{};
  Future<String> scan(RealCore scanner, RealCore target) async {
    if (!payloads.containsKey(scanner)) {
      await scanner.startConnect();
      payloads[scanner] = (scanner.connect.current as ConnectShowing).payload;
    }
    if (!payloads.containsKey(target)) {
      await target.startConnect();
      payloads[target] = (target.connect.current as ConnectShowing).payload;
    }
    final qr = payloads[target]!;
    await scanner.submitScan(qr);
    expect(scanner.connect.current, isA<ConnectAlready>());
    await r.settle();
    return qr;
  }

  for (final lowScans in [true, false]) {
    test('S-CH-RESCAN one-sided ${lowScans ? 'L' : 'H'}: deadline uses tagged QR room only for L', () async {
      final (low, high) = await pair();
      final lp = low.me.current!.pubkey;
      final hp = high.me.current!.pubkey;
      final old = r.relay.roomFor(lp, hp);
      await scan(lowScans ? low : high, lowScans ? high : low);
      await r.clock.advance(const Duration(minutes: 5));
      await r.settle();
      final room = r.relay.roomFor(lp, hp);
      expect(room == old, !lowScans);
      await low.sendChat(hp, '마감 뒤');
      await r.settle();
      expect(high.tradeView(lp).current!.entries.whereType<ChatLine>().single.text, '마감 뒤');
      expect((await r.relay.endpoint(lp).rooms()).length, 1);
      expect((await r.relay.endpoint(hp).rooms()).length, 1);
    });
  }

  for (final how in ['timers-first', 'visible-first', 'browser-order', 'restart']) {
    for (final late in [45000, 60000, 120000]) {
      test('S-CH-RESCAN late return $how ${late}ms keeps first signal and waits for backlog', () async {
        var (low, high) = await pair();
        final lp = low.me.current!.pubkey;
        final hp = high.me.current!.pubkey;
        final old = r.relay.roomFor(lp, hp);
        await scan(low, high);
        final at = r.clock.now().epochMs;
        if (how == 'restart') {
          final words = identical(r.cores.first, low) ? wordsA : wordsB;
          await low.dispose();
          r.clock.setWallClock(Instant(at + 300000 + late));
          low = await r.make(words);
        } else if (how == 'visible-first') {
          r.clock.setWallClock(Instant(at + 300000 + late));
          await low.setHidden(false);
        } else {
          r.clock.setWallClock(Instant(at + 300000 + late - 2000));
          await r.clock.advance(const Duration(seconds: 2));
        }
        await r.settle();
        if (how == 'browser-order') {
          await r.clock.advance(const Duration(milliseconds: 2500));
          await low.setHidden(false);
          await r.clock.advance(const Duration(milliseconds: 2500));
          await low.reconnect();
        }
        expect(r.relay.roomFor(lp, hp), old);
        await r.clock.advance(const Duration(seconds: 20));
        await r.settle();
        expect(r.relay.roomFor(lp, hp) == old, late > 60000);
        await low.sendChat(hp, '복귀 뒤');
        await r.settle();
        expect(high.tradeView(lp).current!.entries.whereType<ChatLine>().single.text, '복귀 뒤');
      });
    }
  }

  for (final lowFirst in [true, false]) {
    test('S-CH-RESCAN paired proof $lowFirst preserves the room and stops at one echo each', () async {
      final (low, high) = await pair();
      final lp = low.me.current!.pubkey;
      final hp = high.me.current!.pubkey;
      final old = r.relay.roomFor(lp, hp);
      final offset = r.relay.sent.length;
      await scan(lowFirst ? low : high, lowFirst ? high : low);
      await r.clock.advance(const Duration(seconds: 90));
      await scan(lowFirst ? high : low, lowFirst ? low : high);
      await r.clock.advance(const Duration(minutes: 12));
      await r.settle();
      expect(r.relay.roomFor(lp, hp), old);
      expect(r.relay.sent.skip(offset).where((v) => v.type == 'hello').length, 4);
      expect(low.connect.current, isA<ConnectAlready>());
      expect(high.connect.current, isA<ConnectAlready>());
    });
  }
  for (final visibleFirst in [true, false]) {
    test('S-CH-RESCAN background return $visibleFirst reads delayed proof before judging deadline', () async {
      final (low, high) = await pair();
      final lp = low.me.current!.pubkey, hp = high.me.current!.pubkey;
      final old = r.relay.roomFor(lp, hp);
      await low.startConnect();
      await high.startConnect();
      final lqr = (low.connect.current as ConnectShowing).payload;
      final hqr = (high.connect.current as ConnectShowing).payload;
      r.relay.deliveryHeldFor.add(lp);
      await low.submitScan(hqr);
      await high.submitScan(lqr);
      await r.settle();
      final at = r.clock.now().epochMs;
      r.clock.setWallClock(Instant(at + 320000 - (visibleFirst ? 0 : 2000)));
      if (visibleFirst) {
        await low.setHidden(false);
      } else {
        await r.clock.advance(const Duration(seconds: 2));
      }
      await r.settle();
      expect(r.relay.roomFor(lp, hp), old);
      r.relay.deliveryHeldFor.remove(lp);
      await r.settle();
      await r.clock.advance(const Duration(seconds: 20));
      await r.settle();
      expect(r.relay.roomFor(lp, hp), old);
      expect(low.connect.current, isA<ConnectAlready>());
    });
  }

  test('S-RESUME-FLAP: reconnect signals cannot extend holder judgment beyond first return plus one minute', () async {
    final (low, high) = await pair();
    final lp = low.me.current!.pubkey, hp = high.me.current!.pubkey;
    final old = r.relay.roomFor(lp, hp);
    await scan(low, high);
    final at = r.clock.now().epochMs;
    r.clock.setWallClock(Instant(at + 345000));
    await low.setHidden(false);
    for (var i = 0; i < 5; i++) {
      await r.clock.advance(const Duration(seconds: 10));
      await low.reconnect();
      await r.settle();
      expect(r.relay.roomFor(lp, hp), old);
    }
    await r.clock.advance(const Duration(seconds: 10));
    await r.settle();
    expect(r.relay.roomFor(lp, hp), isNot(old));
    final current = r.relay.roomFor(lp, hp);
    await low.reconnect();
    await r.clock.advance(const Duration(seconds: 20));
    await r.settle();
    expect(r.relay.roomFor(lp, hp), current);
  });
  test('HOLDER_PROOF: unanswered proof retries at 6, 10, 15 and 30 second intervals', () async {
    final (low, high) = await pair();
    final lp = low.me.current!.pubkey, hp = high.me.current!.pubkey;
    final net = r.relay.endpoint(lp);
    r.relay.deliveryHeldFor.add(hp);
    final offset = net.handed.length;
    await scan(low, high);
    expect(net.handed.skip(offset).where((v) => v.type == 'hello').length, 1);
    var count = 1;
    for (final wait in [6000, 10000, 15000, 30000]) {
      await r.clock.advance(Duration(milliseconds: wait - 1));
      await r.settle();
      expect(net.handed.skip(offset).where((v) => v.type == 'hello').length, count);
      await r.clock.advance(const Duration(milliseconds: 1));
      await r.settle();
      count++;
      expect(net.handed.skip(offset).where((v) => v.type == 'hello').length, count);
    }
    r.relay.deliveryHeldFor.remove(hp);
    await r.settle();
    await r.clock.advance(const Duration(seconds: 30));
    await r.settle();
    expect(net.handed.skip(offset).where((v) => v.type == 'hello').length, count);
  });

  test('S-CH-RESCAN one-sided echo preserves the non-scanning peer QR screen', () async {
    final (low, high) = await pair();
    await scan(low, high);
    expect(high.connect.current, isA<ConnectShowing>());
    expect(low.connect.current, isA<ConnectAlready>());
  });

  test('S-CH-RESCAN six minutes apart pins the new room against ordinary moves and requests for seven days', () async {
    final (low, high) = await pair();
    final lp = low.me.current!.pubkey, hp = high.me.current!.pubkey;
    await scan(low, high);
    await r.clock.advance(const Duration(minutes: 6));
    await r.settle();
    await low.startConnect();
    await high.submitScan((low.connect.current as ConnectShowing).payload);
    await r.settle();
    final room = (await r.relay.endpoint(hp).rooms()).single.id;
    final net = r.relay.endpoint(lp);
    final count = net.openAttempts.length;
    r.clock.setWallClock(Instant(r.clock.now().epochMs + 60001));
    r.relay.injectInvite(hp, lp);
    r.relay.injectInvite(lp, hp);
    await r.settle();
    expect(net.openAttempts.length, count);
    await high.sendChat(lp, '고정 방');
    expect(r.relay.endpoint(hp).handed.last.room, room);
    r.clock.setWallClock(Instant(r.clock.now().epochMs + 604800001));
    final next = r.relay.injectInvite(lp, hp);
    await r.settle();
    await high.sendChat(lp, '고정 끝');
    expect(r.relay.endpoint(hp).handed.last.room, next.room);
  });
}
