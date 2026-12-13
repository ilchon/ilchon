@Tags(['host-unit'])
library;

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/testing.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'room_ports_test.dart' show joinedRoom, receiveWelcome, savedMeta, welcomeId;

Iterable<int> _publicationTimes(Rig rig) =>
    rig.factory.calls.where((call) => call.$1 == 'key_package_publish').map((call) => call.$2['created_at']! as int);

void main() {
  late Rig rig;
  setUp(() => rig = Rig());
  tearDown(() => rig.dispose());

  test('a saved rotation request wakes maintenance while the host stays open', () async {
    rig.factory.generatePackageRequests = true;
    await rig.start();
    rig.pool.emit(const RelayOpened(relay));
    await rig.settle();
    rig.pool.emit(RelayOk(relay, rig.pool.published.single.$2.id, true, ''));
    await rig.settle();
    rig.pool.emit(const RelayDisconnected(relay));
    await rig.settle();
    expect(_publicationTimes(rig), hasLength(1));

    final welcome = NostrEvent.fromJson(event(90, kind: 1059));
    await receiveWelcome(rig, welcome);
    final writesBeforeJoin = rig.kv.opLog.length;
    final joinedAt = rig.clock.now().epochMs;
    rig.factory.errors['room_self_update'] = ['room_busy'];
    expect(await rig.network.accept(welcomeId, mintRoomOpTicketForTest()), const Ok<RoomId, NetFailure>(joinedRoom));
    final joinWrite = rig.kv.opLog
        .skip(writesBeforeJoin)
        .firstWhere((write) => write.whereType<Del>().any((op) => op.key == 'mdk/inv/${welcome.id}'));
    final savedRotation = savedMeta(joinWrite)['kp']! as JsonMap;
    expect(savedRotation['rotation_owed'], isTrue);
    expect(savedRotation['pending_event_id'], isNull);
    expect(savedRotation['next_refresh_ms'], greaterThan(joinedAt + 1000));

    await rig.clock.advance(const Duration(seconds: 1));
    await rig.settle();
    expect(_publicationTimes(rig), hasLength(2));
    expect(_publicationTimes(rig).last, inInclusiveRange(joinedAt ~/ 1000, (joinedAt + 1000) ~/ 1000));
    await rig.clock.advance(const Duration(seconds: 1));
    await rig.settle();
    expect(_publicationTimes(rig), hasLength(2));
  });

  test('a saved rotation retry wakes exactly once at its retry deadline', () async {
    final clock = _BoundedWakeClock(rig.clock);
    final now = clock.now().epochMs;
    const retryDelay = Duration(seconds: 5);
    final retryAt = now + retryDelay.inMilliseconds;
    await rig.put('mdk/meta', {
      'kp': {'slot_d': hexId(1), 'rotation_owed': true, 'next_refresh_ms': now + 1000, 'retry_ms': retryAt},
    });
    rig.fresh(hostClock: clock);
    expect(await rig.network.start(lockHeld: true), const Ok<void, NetFailure>(null));

    await rig.clock.advance(retryDelay - const Duration(milliseconds: 1));
    await rig.settle();
    expect(_publicationTimes(rig), isEmpty);
    expect(clock.firedAt, isEmpty, reason: 'The earlier regular refresh must not repeatedly wake maintenance.');

    await rig.clock.advance(const Duration(milliseconds: 1));
    await rig.settle();
    expect(_publicationTimes(rig), [retryAt ~/ 1000]);
    expect(clock.firedAt, [retryAt]);
    await rig.clock.advance(const Duration(seconds: 1));
    await rig.settle();
    expect(_publicationTimes(rig), hasLength(1));
    expect(clock.firedAt, [retryAt]);
  });
}

final class _BoundedWakeClock implements Clock {
  _BoundedWakeClock(this._clock);

  final Clock _clock;
  final firedAt = <int>[];

  @override
  Instant now() => _clock.now();

  @override
  Cancelable after(Duration delay, void Function() callback) => _clock.after(delay, () {
    firedAt.add(now().epochMs);
    // Cap callback execution so a zero-delay loop reports its repeated deadlines.
    if (firedAt.length <= 8) callback();
  });
}
