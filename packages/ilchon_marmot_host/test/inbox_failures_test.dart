@Tags(['host-unit'])
library;

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.dispose());

  Future<void> queue(JsonMap event) => r.put('mdk/in/${event['id']}', {
    'event': event,
    'relay': relay,
    'first_ms': r.clock.now().epochMs,
    'tries': 0,
    'last_code': null,
  });

  for (final code in ['kp_gone', 'kp_expired', 'duplicate', 'bad_input']) {
    test('terminal Welcome $code does not block the inbox or restart', () async {
      await queue(event(90, kind: 1059));
      await queue(event(91));
      r.factory.errors['welcome_preview'] = [code];

      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      expect(await r.kv.keys(prefix: 'mdk/in/'), isEmpty);
      expect(await r.kv.keys(prefix: 'mdk/inv/'), isEmpty);
      expect(await r.json('mdk/seen/${hexId(90)}'), {'code': code, 'created_at': 1000});
      expect((await r.json('mdk/seen/${hexId(91)}'))['code'], 'processed');

      await r.network.stop();
      r.fresh();
      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      expect(r.factory.calls.where((call) => call.$1 == 'welcome_preview'), hasLength(1));
    });
  }

  test('terminal group key-package errors leave following inputs processable', () async {
    await queue(event(90));
    await queue(event(91));
    await queue(event(92));
    r.factory.errors['ingest'] = ['kp_gone', 'kp_expired'];

    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    expect(await r.kv.keys(prefix: 'mdk/in/'), isEmpty);
    expect((await r.json('mdk/seen/${hexId(90)}'))['code'], 'kp_gone');
    expect((await r.json('mdk/seen/${hexId(91)}'))['code'], 'kp_expired');
    expect((await r.json('mdk/seen/${hexId(92)}'))['code'], 'processed');
  });

  for (final (method, kind, code, disposition) in [
    ('welcome_preview', 1059, 'transient', 'invite'),
    ('ingest', 445, 'room_busy', 'processed'),
  ]) {
    test('inbox $method $code retries after the delay while the next input is processed', () async {
      await queue(event(90, kind: kind));
      await queue(event(91, kind: kind == 445 ? 1059 : 445));
      r.factory.errors[method] = [code];

      expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
      expect(await r.json('mdk/in/${hexId(90)}'), containsPair('tries', 1));
      expect(await r.kv.get('mdk/seen/${hexId(90)}'), isNull);
      expect(await r.kv.get('mdk/seen/${hexId(91)}'), isNotNull);
      await r.clock.advance(const Duration(milliseconds: 999));
      await r.settle();
      expect(await r.kv.get('mdk/seen/${hexId(90)}'), isNull);
      await r.clock.advance(const Duration(milliseconds: 1));
      await r.settle();
      expect(await r.kv.keys(prefix: 'mdk/in/'), isEmpty);
      expect((await r.json('mdk/seen/${hexId(90)}'))['code'], disposition);
    });
  }

  test('inbox unknown_room parks after its wait and leaves the next input processable', () async {
    await r.start();
    await r.network.stop();
    r.fresh();
    final unknown = event(90);
    await queue(unknown);
    await queue(event(91, kind: 1059));
    r.factory.errors['ingest'] = List.filled(20, 'unknown_room');

    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    expect(await r.kv.keys(prefix: 'mdk/in/'), isEmpty);
    final parked = await r.json('mdk/park/${hexId(90)}');
    expect(parked['event'], unknown);
    expect(parked['code'], 'unknown_room');
    expect(await r.kv.get('mdk/seen/${hexId(90)}'), isNull);
    expect(await r.kv.get('mdk/inv/${hexId(91)}'), isNotNull);
  });
}
