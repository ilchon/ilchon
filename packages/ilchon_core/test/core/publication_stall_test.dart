import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

const _minute = 60000;
const _hour = 3600000;
const _day = 86400000;

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());

  List<String> chat(RealCore core, PeerId peer) =>
      core.tradeView(peer).current!.entries.whereType<ChatLine>().map((line) => line.text).toList();

  Future<void> reconnectAt(int ms, List<RealCore> cores) async {
    r.clock.setWallClock(Instant(ms));
    for (final core in cores) {
      await core.reconnect();
    }
    await r.settle();
  }

  for (final lowerStalls in [true, false]) {
    test(
      'MC-16 a publication stall of any length on the ${lowerStalls ? 'lower' : 'higher'} key keeps the room',
      () async {
        final a = await r.make(wordsA), b = await r.make(wordsB);
        await r.pair(a, b);
        final lowerIsA = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0;
        final stalled = lowerStalls == lowerIsA ? a : b;
        final other = identical(stalled, a) ? b : a;
        final sp = stalled.me.current!.pubkey, op = other.me.current!.pubkey;
        final room = r.relay.roomFor(sp, op);
        final sn = r.relay.endpoint(sp), on = r.relay.endpoint(op);
        final attempts = (sn.openAttempts.length, on.openAttempts.length);
        final start = r.clock.now().epochMs;
        sn.loseRoom(room, health: RoomHealth.publicationStuck);
        await r.settle();
        for (final at in [
          _minute,
          10 * _minute,
          20 * _minute,
          21 * _minute,
          _hour,
          6 * _hour,
          _day,
          7 * _day,
          30 * _day,
        ]) {
          await reconnectAt(start + at, [stalled, other]);
          final after = '${at ~/ _minute} min';
          expect((sn.openAttempts.length, on.openAttempts.length), attempts, reason: 'room opens after $after');
          expect(r.relay.roomFor(sp, op), room, reason: 'room after $after');
          expect((await sn.rooms()).where((entry) => entry.peer == op).map((entry) => entry.id), [room]);
          expect((await on.rooms()).where((entry) => entry.peer == sp).map((entry) => entry.id), [room]);
        }
        // No relay answered, so the send fails visibly and the user retries.
        await stalled.sendChat(op, '정체 중');
        await r.settle();
        ChatLine line() => stalled.tradeView(op).current!.entries.whereType<ChatLine>().single;
        expect(line().delivery, Delivery.failed);
        expect(chat(other, sp), isEmpty);

        sn.loseRoom(room, health: RoomHealth.ok);
        await r.settle();
        await stalled.retryChat(op, line().id);
        await r.settle();
        expect(line().delivery, Delivery.sent);
        await other.sendChat(sp, '답장');
        await r.settle();
        expect(chat(other, sp), ['정체 중', '답장']);
        expect(chat(stalled, op), ['정체 중', '답장']);
        expect(r.relay.sent.where((tx) => tx.type == 'chat').map((tx) => tx.room).toSet(), {room});
      },
    );
  }

  test('MC-16 a history stall on an open route still replaces the room on the repair schedule', () async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    await r.pair(a, b);
    final lowerIsA = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0;
    final low = lowerIsA ? a : b, high = lowerIsA ? b : a;
    final lp = low.me.current!.pubkey, hp = high.me.current!.pubkey;
    final room = r.relay.roomFor(lp, hp);
    final net = r.relay.endpoint(lp);
    final attempts = net.openAttempts.length;
    net.openFailure = NetFailure.offline;
    net.loseRoom(room, health: RoomHealth.stuck);
    await r.settle();
    expect(net.openAttempts, hasLength(attempts + 1));
    for (final (i, wait) in [60000, 600000, 3600000].indexed) {
      final last = net.openAttempts.last.at;
      await reconnectAt(last + wait - 1, [low]);
      expect(net.openAttempts, hasLength(attempts + i + 1), reason: 'before the ${wait ~/ _minute} min wait');
      await reconnectAt(last + wait, [low]);
      expect(net.openAttempts, hasLength(attempts + i + 2), reason: 'at the ${wait ~/ _minute} min wait');
    }
    net.openFailure = null;
    await reconnectAt(net.openAttempts.last.at + 6 * _hour, [low, high]);
    final replacement = r.relay.roomFor(lp, hp);
    expect(replacement, isNot(room));
    await low.sendChat(hp, '새 방');
    await r.settle();
    await high.sendChat(lp, '답장');
    await r.settle();
    expect(chat(high, lp), ['새 방', '답장']);
    expect(chat(low, hp), ['새 방', '답장']);
    expect(r.relay.sent.where((tx) => tx.type == 'chat').map((tx) => tx.room).toSet(), {replacement});
  });
}
