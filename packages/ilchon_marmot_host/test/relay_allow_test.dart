@Tags(['host-unit'])
library;

import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/testing.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const _foreign = 'wss://foreign.example';
const _lookup = 'wss://lookup.example';

final class _RecordingPool implements RelayPool {
  _RecordingPool(this.pool);

  final FakePool pool;
  final queries = <List<Object>>[];
  final socketChecks = <String>[];

  @override
  Stream<RelaySignal> get signals => pool.signals;

  @override
  bool isOpen(String relay) {
    socketChecks.add(relay);
    return pool.isOpen(relay);
  }

  @override
  int? maxEventBytes(String relay) => pool.maxEventBytes(relay);

  @override
  Future<void> connect(Set<String> relays) => pool.connect(relays);

  @override
  bool publish(String relay, NostrEvent event) => pool.publish(relay, event);

  @override
  void subscribe(String relay, String subscription, JsonMap filter) => pool.subscribe(relay, subscription, filter);

  @override
  void unsubscribe(String relay, String subscription) => pool.unsubscribe(relay, subscription);

  @override
  Future<RelayRead> query(List<String> relays, JsonMap filter, {required Duration timeout}) {
    queries.add([(filter['kinds']! as List).single as int, List.of(relays)]);
    return pool.query(relays, filter, timeout: timeout);
  }

  @override
  Future<void> close() => pool.close();
}

RelayRead _relayList(int kind, String tag, List<String> relays) => RelayRead([
  NostrEvent.fromJson(
    event(
      kind,
      kind: kind,
      pubkey: peer,
      tags: [
        for (final relay in relays) [tag, relay],
      ],
    ),
  ),
], completed: true);

final _keyPackage = RelayRead([NostrEvent.fromJson(event(81, kind: 30443, pubkey: peer))], completed: true);

void main() {
  late Rig r;
  late _RecordingPool transport;

  setUp(() {
    r = Rig();
    transport = _RecordingPool(r.pool);
    r.network = MarmotNetwork(
      factory: r.factory,
      relays: transport,
      store: r.kv,
      clock: r.clock,
      entropy: SeededEntropy('host'),
      identity: r.identity,
      codec: r.stateCodec,
      digest: FakeDigest(),
      profileLock: r.lock,
      lifecycle: r.lifecycle,
      writeRelays: const [relay, relay2],
      lookupRelays: const [_lookup],
    );
  });
  tearDown(() => r.dispose());

  Future<void> start() async {
    expect(await r.network.start(lockHeld: true), const Ok<void, NetFailure>(null));
    await r.settle();
  }

  Future<Result<RoomId, NetFailure>> openRoom() =>
      r.network.openRoomWith(const PeerId(peer), mintRoomOpTicketForTest());

  Future<void> reinvite(int n, List<RelayRead> reads) async {
    r.pool.reads.addAll(reads);
    final id = 'pending_resolved:${hexId(n)}';
    r.factory.injected['advance'] = [
      {
        'id': id,
        'type': 'pending_resolved',
        'room_id': 'ab',
        'obligation_id': hexId(n),
        'result': 'superseded',
        'intent': 'reinvite_required',
      },
    ];
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    expect((await r.json('mdk/meta'))['handled_reinvites'], contains(id));
  }

  test(
    'RELAY-ALLOW invited room connects only to relays overlapping writeRelays and marks disjoint room stuck',
    () async {
      r.factory.initial['rooms'] = [
        room(id: 'cd')..['relays'] = [relay, _foreign],
        room(id: 'ef')..['relays'] = [_foreign, _lookup],
      ];
      r.pool.open.addAll([relay, relay2, _foreign, _lookup]);
      await start();

      expect(r.pool.connections.expand((targets) => targets).toSet(), {relay, relay2});
      final groups = r.pool.subscriptions.where((sub) => sub.$2.startsWith('group:'));
      expect(groups.map((sub) => sub.$1), [relay]);
      expect(r.network.status.roomOpen, {const RoomId('cd'): 1, const RoomId('ef'): 0});
      expect(r.network.health(const RoomId('cd')), RoomHealth.ok);
      expect(r.network.health(const RoomId('ef')), RoomHealth.stuck);
      expect(r.factory.engines.last.rooms.first['relays'], [relay, _foreign]);
    },
  );

  test('RELAY-ALLOW openRoomWith never queries foreign kind 10002 or publishes to foreign kind 10050 relays', () async {
    await start();
    r.pool.open.addAll([relay, _foreign]);
    r.pool.reads.addAll([
      _relayList(10002, 'r', [_foreign]),
      const RelayRead([], completed: true),
    ]);
    expect(await openRoom(), const Err<RoomId, NetFailure>(NetFailure.peerInviteRefNotFound));
    expect(transport.queries, [
      [
        10002,
        [_lookup],
      ],
      [
        10002,
        [relay, relay2],
      ],
    ]);

    transport.queries.clear();
    r.pool.reads.addAll([
      _relayList(10002, 'r', [_foreign, relay2, _lookup]),
      _keyPackage,
      _relayList(10050, 'relay', [_foreign, _lookup]),
      const RelayRead([], completed: true),
    ]);
    expect(await openRoom(), const Err<RoomId, NetFailure>(NetFailure.inviteNotDelivered));
    expect(transport.queries, [
      [
        10002,
        [_lookup],
      ],
      [
        30443,
        [relay2],
      ],
      [
        10050,
        [_lookup],
      ],
      [
        10050,
        [relay, relay2],
      ],
    ]);
    expect(r.factory.calls.where((call) => call.$1 == 'room_create'), isEmpty);
    expect(r.pool.published, isEmpty);

    r.pool.reads.addAll([
      _relayList(10002, 'r', [relay2]),
      _keyPackage,
      _relayList(10050, 'relay', [_foreign, relay, _lookup]),
    ]);
    final opening = openRoom();
    await r.settle();
    final (target, welcome) = r.pool.published.single;
    expect(target, relay);
    expect(welcome.kind, 1059);
    r.pool.emit(RelayOk(target, welcome.id, true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 20));
    expect(await opening, const Ok<RoomId, NetFailure>(RoomId('cd')));
  });

  test('RELAY-ALLOW reinvite never queries foreign kind 10002 or invites foreign kind 10050 relays', () async {
    await start();
    await reinvite(3, [
      _relayList(10002, 'r', [_foreign, _lookup]),
      const RelayRead([], completed: true),
    ]);
    expect(transport.queries, [
      [
        10002,
        [_lookup],
      ],
      [
        10002,
        [relay, relay2],
      ],
    ]);

    transport.queries.clear();
    await reinvite(4, [
      _relayList(10002, 'r', [_foreign, relay2]),
      _keyPackage,
      _relayList(10050, 'relay', [_foreign, _lookup]),
      const RelayRead([], completed: true),
    ]);
    expect(transport.queries, [
      [
        10002,
        [_lookup],
      ],
      [
        30443,
        [relay2],
      ],
      [
        10050,
        [_lookup],
      ],
      [
        10050,
        [relay, relay2],
      ],
    ]);
    expect(r.factory.calls.where((call) => call.$1 == 'room_invite'), isEmpty);

    await reinvite(5, [
      _relayList(10002, 'r', [relay2]),
      _keyPackage,
      _relayList(10050, 'relay', [_foreign, relay, _lookup]),
    ]);
    final invite = r.factory.calls.singleWhere((call) => call.$1 == 'room_invite');
    expect(invite.$2['inbox_targets'], {
      peer: [relay],
    });
  });

  test(
    'RELAY-ALLOW flush blocks foreign room and welcome targets while allowing lookupRelays for relay_list',
    () async {
      r.factory.initial['obligations'] = [
        obligation(3, kind: 'commit', relays: [_foreign, _lookup, relay]),
        obligation(4, kind: 'welcome', relays: [_foreign, _lookup]),
        obligation(5, kind: 'relay_list', roomId: null, relays: [_foreign, _lookup]),
      ];
      r.pool.open.addAll([relay, _foreign, _lookup]);
      await start();

      expect(r.pool.connections.expand((targets) => targets).toSet(), {relay, relay2, _lookup});
      expect(transport.socketChecks, isNot(contains(_foreign)));
      expect(r.pool.published.map((p) => (p.$1, p.$2.id)), [(relay, hexId(3)), (_lookup, hexId(5))]);
      final attempts = r.factory.calls.where((call) => call.$1 == 'attempts_begin').map((call) => call.$2);
      expect(attempts.map((input) => [input['obligation_id'], input['target_indexes']]), [
        [
          hexId(3),
          [2],
        ],
        [
          hexId(5),
          [1],
        ],
      ]);
    },
  );

  test('RELAY-ALLOW relay URL matching normalizes case and trailing slash', () async {
    const alias = 'WSS://ONE.EXAMPLE/';
    r.factory.initial['rooms'] = [
      room()..['relays'] = [alias, relay],
    ];
    r.factory.initial['obligations'] = [
      obligation(3, relays: [alias]),
    ];
    r.pool.open.add(relay);
    await start();

    expect(r.pool.connections.expand((targets) => targets).toSet(), {relay, relay2});
    expect(r.network.status.roomOpen[const RoomId('ab')], 1);
    expect(r.pool.subscriptions.where((sub) => sub.$2.startsWith('group:')).map((sub) => sub.$1), [relay]);
    expect(r.pool.published.single.$1, relay);
    final sent = r.pool.published.single.$2;
    r.pool.emit(RelayReceived(relay, 'group:ab', sent));
    await r.settle();
    final report = r.factory.calls.firstWhere((call) => call.$1 == 'attempt_report');
    expect(report.$2['outcome'], {'result': 'accepted_readback'});
  });

  test('lookupRelays offline falls back to writeRelays for openRoomWith and reinvite', () async {
    await start();
    r.pool.open.addAll([relay, relay2]);
    r.pool.reads.addAll([
      const RelayRead([], completed: false),
      _relayList(10002, 'r', [relay]),
      _keyPackage,
      const RelayRead([], completed: false),
      _relayList(10050, 'relay', [relay]),
    ]);
    final opening = openRoom();
    await r.settle();
    final (target, welcome) = r.pool.published.single;
    expect(target, relay);
    r.pool.emit(RelayOk(target, welcome.id, true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 20));
    expect(await opening, const Ok<RoomId, NetFailure>(RoomId('cd')));
    expect(transport.queries, [
      [
        10002,
        [_lookup],
      ],
      [
        10002,
        [relay, relay2],
      ],
      [
        30443,
        [relay],
      ],
      [
        10050,
        [_lookup],
      ],
      [
        10050,
        [relay, relay2],
      ],
    ]);

    transport.queries.clear();
    await reinvite(6, [
      const RelayRead([], completed: false),
      _relayList(10002, 'r', [relay2]),
      _keyPackage,
      const RelayRead([], completed: false),
      _relayList(10050, 'relay', [relay2]),
    ]);
    final invite = r.factory.calls.singleWhere((call) => call.$1 == 'room_invite');
    expect(invite.$2['inbox_targets'], {
      peer: [relay2],
    });
    expect(transport.queries, [
      [
        10002,
        [_lookup],
      ],
      [
        10002,
        [relay, relay2],
      ],
      [
        30443,
        [relay2],
      ],
      [
        10050,
        [_lookup],
      ],
      [
        10050,
        [relay, relay2],
      ],
    ]);
  });

  test('lookupRelays hit never sends fallback lookup queries to writeRelays', () async {
    await start();
    r.pool.open.addAll([relay, relay2]);
    r.pool.reads.addAll([
      _relayList(10002, 'r', [relay2]),
      _keyPackage,
      _relayList(10050, 'relay', [relay]),
    ]);
    final opening = openRoom();
    await r.settle();
    final (target, welcome) = r.pool.published.single;
    r.pool.emit(RelayOk(target, welcome.id, true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 20));
    expect(await opening, const Ok<RoomId, NetFailure>(RoomId('cd')));
    expect(transport.queries, [
      [
        10002,
        [_lookup],
      ],
      [
        30443,
        [relay2],
      ],
      [
        10050,
        [_lookup],
      ],
    ]);
  });

  test('verifyEvent ignores forged kind 10002 and 10050 events and keeps verified ones', () async {
    await start();
    final prev = r.network;
    await prev.stop();
    final valid10002 = _relayList(10002, 'r', [relay]).events.single;
    final forged10002 = NostrEvent.fromJson({
      ...valid10002.fields,
      'id': 'f' * 64,
      'created_at': valid10002.createdAt + 10,
      'tags': [
        ['r', relay2],
      ],
    });
    final valid10050 = _relayList(10050, 'relay', [relay]).events.single;
    final forged10050 = NostrEvent.fromJson({
      ...valid10050.fields,
      'id': 'e' * 64,
      'created_at': valid10050.createdAt + 10,
      'tags': [
        ['relay', relay2],
      ],
    });

    r.network = MarmotNetwork(
      factory: prev.factory,
      relays: prev.relays,
      store: prev.store,
      clock: prev.clock,
      entropy: prev.entropy,
      identity: prev.identity,
      codec: prev.codec,
      digest: prev.digest,
      profileLock: prev.profileLock,
      lifecycle: prev.lifecycle,
      writeRelays: prev.writeRelays,
      lookupRelays: prev.lookupRelays,
      verifyEvent: (ev, {required expectedPubkey, required expectedKind}) async =>
          expectedPubkey == peer && ev.id != forged10002.id && ev.id != forged10050.id,
    );
    await r.network.start(lockHeld: true);
    r.pool.open.addAll([relay, relay2]);
    r.pool.reads.addAll([
      RelayRead([forged10002, valid10002], completed: true),
      _keyPackage,
      RelayRead([forged10050, valid10050], completed: true),
    ]);
    final opening = openRoom();
    await r.settle();
    final (target, welcome) = r.pool.published.single;
    expect(target, relay);
    r.pool.emit(RelayOk(target, welcome.id, true, ''));
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 20));
    expect(await opening, const Ok<RoomId, NetFailure>(RoomId('cd')));
    expect(transport.queries[1], [
      30443,
      [relay],
    ]);
  });

  test('peer relay lists created more than one day in the future are rejected', () async {
    await start();
    final valid10002 = _relayList(10002, 'r', [relay]).events.single;
    final future10002 = NostrEvent.fromJson({
      ...valid10002.fields,
      'created_at': r.clock.now().epochMs ~/ 1000 + 86401,
    });
    r.pool.reads.addAll([
      RelayRead([future10002], completed: true),
      RelayRead([future10002], completed: true),
    ]);
    expect(await openRoom(), const Err<RoomId, NetFailure>(NetFailure.peerInviteRefNotFound));
  });
}
