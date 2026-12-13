@Tags(['host-unit'])
library;

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  const restricted = RoomId('ab');
  const unaffected = RoomId('cd');
  final unaffectedGroup = hexId(301);
  const servers = [relay, relay2];
  late Rig rig;
  late List<RoomId> healthChanges;
  late Map<String, String> unaffectedSubscriptions;

  String subscription(String server, String group) => rig.pool.subscriptions
      .lastWhere((request) => request.$1 == server && (request.$3['#h'] as List?)?.contains(group) == true)
      .$2;

  Map<String, String> restrictedSubscriptions() => {for (final server in servers) server: subscription(server, peer)};

  void expectUnaffected() {
    expect(rig.network.health(unaffected), RoomHealth.ok);
    for (final server in servers) {
      final original = unaffectedSubscriptions[server]!;
      expect(subscription(server, unaffectedGroup), original);
      expect(rig.pool.unsubscriptions, isNot(contains((server, original))));
    }
  }

  setUp(() async {
    rig = Rig();
    addTearDown(rig.dispose);
    rig.factory.initial['rooms'] = [
      room(id: restricted.value),
      room(id: unaffected.value)
        ..['nostr_group_id'] = unaffectedGroup
        ..['members'] = [me, 'c' * 64],
    ];
    await rig.start();
    for (final server in servers) {
      rig.pool.emit(RelayOpened(server));
    }
    await rig.settle();
    final initial = restrictedSubscriptions();
    unaffectedSubscriptions = {for (final server in servers) server: subscription(server, unaffectedGroup)};
    for (final server in servers) {
      rig.pool.emit(RelayEose(server, initial[server]!));
      rig.pool.emit(RelayEose(server, unaffectedSubscriptions[server]!));
    }
    await rig.settle();
    expect(rig.network.health(restricted), RoomHealth.ok);
    expectUnaffected();
    healthChanges = [];
    final events = rig.network.healthChanges.listen(healthChanges.add);
    addTearDown(events.cancel);
  });

  test('RF-19 one denied subscription retries without marking either room stuck', () async {
    final initial = restrictedSubscriptions();
    rig.pool.emit(RelayClosed(relay, initial[relay]!, 'restricted: test'));
    await rig.settle();
    expect(rig.network.health(restricted), RoomHealth.ok);

    await rig.clock.advance(const Duration(seconds: 5));
    await rig.settle();
    final retry = restrictedSubscriptions();
    expect(retry[relay], isNot(initial[relay]));
    expect(retry[relay2], initial[relay2]);
    rig.pool.emit(RelayEose(relay, retry[relay]!));
    await rig.settle();

    expect(rig.network.health(restricted), RoomHealth.ok);
    expect(healthChanges, isEmpty);
    expectUnaffected();
  });

  test('RF-19 denial on both relays marks only that room stuck until its retry receives EOSE', () async {
    final initial = restrictedSubscriptions();
    rig.pool.emit(RelayClosed(relay, initial[relay]!, 'restricted: test'));
    rig.pool.emit(RelayClosed(relay2, initial[relay2]!, 'rate-limited: test'));
    await rig.settle();

    await rig.clock.advance(const Duration(milliseconds: 4999));
    await rig.settle();
    expect(rig.network.health(restricted), RoomHealth.ok);
    expect(healthChanges, isEmpty);
    expectUnaffected();

    await rig.clock.advance(const Duration(milliseconds: 1));
    await rig.settle();
    final deniedRetry = restrictedSubscriptions();
    expect(deniedRetry[relay], isNot(initial[relay]));
    expect(deniedRetry[relay2], isNot(initial[relay2]));
    expect(rig.network.health(restricted), RoomHealth.stuck);
    expect(healthChanges, [restricted]);
    expectUnaffected();

    rig.pool.emit(RelayClosed(relay, deniedRetry[relay]!, 'restricted: test'));
    rig.pool.emit(RelayClosed(relay2, deniedRetry[relay2]!, 'rate-limited: test'));
    await rig.settle();
    await rig.clock.advance(const Duration(seconds: 5));
    await rig.settle();
    final recoveredRetry = restrictedSubscriptions();
    expect(recoveredRetry[relay], isNot(deniedRetry[relay]));
    expect(recoveredRetry[relay2], isNot(deniedRetry[relay2]));
    expect(rig.network.health(restricted), RoomHealth.stuck);
    expect(healthChanges, [restricted]);

    for (final server in servers) {
      rig.pool.emit(RelayEose(server, recoveredRetry[server]!));
    }
    await rig.settle();
    expect(rig.network.health(restricted), RoomHealth.ok);
    expect(healthChanges, [restricted, restricted]);
    expectUnaffected();
  });
}
