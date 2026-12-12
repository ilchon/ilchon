import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());
  for (final lowFails in [true, false]) {
    test('CHANNEL_RETRY ${lowFails ? 'L' : 'H'}: full array, capped day and persisted restart', () async {
      final a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      final low = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? a : b;
      var failing = lowFails
          ? low
          : identical(low, a)
          ? b
          : a;
      final other = identical(failing, a) ? b : a;
      final fp = failing.me.current!.pubkey;
      final op = other.me.current!.pubkey;
      final net = r.relay.endpoint(fp);
      net.openFailure = NetFailure.offline;
      final offset = net.openAttempts.length;
      net.loseRoom(r.relay.roomFor(fp, op));
      await r.settle();
      expect(net.openAttempts.length, offset + 1);
      const waits = [60000, 600000, 3600000, 21600000, 21600000, 21600000, 86400000, 86400000];
      for (var i = 0; i < waits.length; i++) {
        final last = net.openAttempts.last.at;
        r.clock.setWallClock(Instant(last + waits[i] - 1));
        await failing.reconnect();
        await r.settle();
        expect(net.openAttempts.length, offset + i + 1, reason: 'no attempt before interval ${waits[i]}');
        if (i == 2) {
          final words = identical(failing, a) ? wordsA : wordsB;
          await failing.dispose();
          failing = await r.make(words);
          expect(net.openAttempts.length, offset + i + 1, reason: 'restart retains backoff');
        }
        r.clock.setWallClock(Instant(last + waits[i]));
        await failing.reconnect();
        await r.settle();
        expect(net.openAttempts.length, offset + i + 2, reason: 'attempt at interval ${waits[i]}');
      }
      net.openFailure = null;
      r.clock.setWallClock(Instant(net.openAttempts.last.at + 86400000));
      await failing.reconnect();
      await r.settle();
      await r.clock.advance(const Duration(seconds: 2));
      await r.settle();
      await failing.sendChat(op, '마지막 재시도');
      await r.settle();
      expect(other.tradeView(fp).current!.entries.whereType<ChatLine>().single.text, '마지막 재시도');
    });
  }
  test('S-CH-LOST-WELCOME: pending rooms wait one day first, then seven days', () async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    await r.pair(a, b);
    final low = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? a : b;
    final high = identical(low, a) ? b : a;
    final lp = low.me.current!.pubkey, hp = high.me.current!.pubkey;
    final net = r.relay.endpoint(lp);
    r.relay.endpoint(hp).setOnline(false);
    final offset = net.openAttempts.length;
    net.loseRoom(r.relay.roomFor(lp, hp));
    await r.settle();
    expect(net.openAttempts.length, offset + 1);
    var at = net.openAttempts.last.at;
    for (final wait in [86400000, 604800000]) {
      final count = net.openAttempts.length;
      r.clock.setWallClock(Instant(at + wait - 1));
      await low.reconnect();
      await r.settle();
      expect(net.openAttempts.length, count);
      r.clock.setWallClock(Instant(at + wait));
      await low.reconnect();
      await r.settle();
      expect(net.openAttempts.length, count + 1);
      at = net.openAttempts.last.at;
    }
    r.relay.endpoint(hp).setOnline(true);
    await r.settle();
    await low.sendChat(hp, '마지막 Welcome');
    await r.settle();
    expect(high.tradeView(lp).current!.entries.whereType<ChatLine>().single.text, '마지막 Welcome');
  });

  test('S-ANSWER-SEPARATE: two answers never consume the lower key own-move budget', () async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    await r.pair(a, b);
    final low = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? a : b;
    final high = identical(low, a) ? b : a;
    final lp = low.me.current!.pubkey, hp = high.me.current!.pubkey;
    final net = r.relay.endpoint(lp);
    for (var i = 0; i < 2; i++) {
      r.clock.setWallClock(Instant(r.clock.now().epochMs + 60001));
      final count = net.openAttempts.length;
      r.relay.injectInvite(hp, lp);
      await r.settle();
      expect(net.openAttempts.length, count + 1);
    }
    r.clock.setWallClock(Instant(r.clock.now().epochMs + 60001));
    final count = net.openAttempts.length;
    r.relay.injectInvite(hp, lp);
    await r.settle();
    expect(net.openAttempts.length, count);
    net.loseRoom((await net.rooms()).single.id);
    await r.settle();
    expect(net.openAttempts.length, count + 1);
  });
  test('S-CH-REQUEST: unlinked H requests at ten and forty seconds without creating a contact', () async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    final low = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? a : b;
    final high = identical(low, a) ? b : a;
    await low.startConnect();
    await high.startConnect();
    final net = r.relay.endpoint(high.me.current!.pubkey);
    await high.submitScan((low.connect.current as ConnectShowing).payload);
    await r.clock.advance(const Duration(milliseconds: 9999));
    await r.settle();
    expect(net.openAttempts, isEmpty);
    await r.clock.advance(const Duration(milliseconds: 1));
    await r.settle();
    expect(net.openAttempts.length, 1);
    await r.clock.advance(const Duration(milliseconds: 29999));
    await r.settle();
    expect(net.openAttempts.length, 1);
    await r.clock.advance(const Duration(milliseconds: 1));
    await r.settle();
    expect(net.openAttempts.length, 2);
    expect(high.contacts.current, isEmpty);
    expect(low.contacts.current, isEmpty);
    expect(await net.rooms(), isEmpty);
  });

  test('S-REQUEST-RESTART: restarted H makes up one missed request and preserves the forty-second point', () async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    final low = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? a : b;
    var high = identical(low, a) ? b : a;
    final words = identical(high, a) ? wordsA : wordsB;
    await low.startConnect();
    await high.startConnect();
    final net = r.relay.endpoint(high.me.current!.pubkey);
    await high.submitScan((low.connect.current as ConnectShowing).payload);
    await r.clock.advance(const Duration(seconds: 20));
    await r.settle();
    expect(net.openAttempts.length, 1);
    await high.dispose();
    high = await r.make(words);
    await r.clock.advance(Duration.zero);
    await r.settle();
    expect(net.openAttempts.length, 2);
    await r.clock.advance(const Duration(seconds: 20));
    await r.settle();
    expect(net.openAttempts.length, 3);
    expect(high.contacts.current, isEmpty);
    expect(await net.rooms(), isEmpty);
  });
}
