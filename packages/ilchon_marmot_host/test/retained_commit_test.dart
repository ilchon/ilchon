@Tags(['host-unit'])
library;

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  late Rig rig;
  late String id;
  late int checkAt;

  setUp(() {
    rig = Rig();
    id = hexId(71);
    checkAt = rig.clock.now().epochMs + const Duration(hours: 24).inMilliseconds;
    rig.factory.retainedCommits.add({
      'event_id': id,
      'room_id': 'ab',
      'acknowledged_relay': relay,
      'check_at_ms': checkAt,
    });
  });
  tearDown(() => rig.dispose());

  test('rechecks only the accepting relay at the 24-hour deadline', () async {
    await rig.start();
    rig.pool.emit(const RelayOpened(relay));
    await rig.settle();
    await rig.clock.advance(const Duration(hours: 24) - const Duration(milliseconds: 1));
    await rig.settle();
    expect(rig.pool.queries.where((q) => q.$2.containsKey('ids')), isEmpty);
    expect(rig.factory.calls.where((c) => c.$1 == 'republish_same_bytes'), isEmpty);

    await rig.clock.advance(const Duration(milliseconds: 1));
    await rig.settle();
    final queries = rig.pool.queries.where((q) => q.$2.containsKey('ids')).toList();
    expect(queries, hasLength(1));
    expect(queries.single.$1, [relay]);
    expect(queries.single.$2, {
      'ids': [id],
    });
    final calls = rig.factory.calls.where((c) => c.$1 == 'republish_same_bytes').toList();
    expect(calls, hasLength(1));
    expect(calls.single.$2, {'event_id': id, 'now_ms': checkAt});
  });

  test('checks an overdue commit when its accepting relay opens', () async {
    rig.factory.retainedCommits.single['check_at_ms'] = rig.clock.now().epochMs - 1;
    await rig.start();
    await rig.settle();
    expect(rig.pool.queries.where((q) => q.$2.containsKey('ids')), isEmpty);
    expect(rig.factory.calls.where((c) => c.$1 == 'republish_same_bytes'), isEmpty);
    expect(rig.pool.published, isEmpty);

    rig.pool.emit(const RelayOpened(relay));
    await rig.settle();
    final queries = rig.pool.queries.where((q) => q.$2.containsKey('ids')).toList();
    expect(queries, hasLength(1));
    expect(queries.single.$1, [relay]);
    expect(queries.single.$2, {
      'ids': [id],
    });
  });

  for (final (description, read) in [
    ('the event still exists', RelayRead([NostrEvent.fromJson(event(71))], completed: true)),
    ('the lookup did not complete', const RelayRead([], completed: false)),
  ]) {
    test('does not republish when $description', () async {
      rig.factory.retainedCommits.single['check_at_ms'] = rig.clock.now().epochMs;
      rig.pool.idReads.add(read);
      await rig.start();
      rig.pool.emit(const RelayOpened(relay));
      await rig.settle();
      expect(rig.pool.queries.where((q) => q.$2.containsKey('ids')), hasLength(1));
      expect(rig.factory.calls.where((c) => c.$1 == 'republish_same_bytes'), isEmpty);
    });
  }
}
