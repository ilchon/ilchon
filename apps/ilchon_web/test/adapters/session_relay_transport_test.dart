import 'dart:async';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_web/adapters/session_relay_transport.dart';
import 'package:test/test.dart';

const _first = 'wss://first.example';
const _second = 'wss://second.example';
const _lookup = 'wss://lookup.example';
const _group = 'room';
const _route = 'group:room';
const _tag = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

NostrEvent _event(int number, int createdAt) => NostrEvent.fromJson({
  'id': number.toRadixString(16).padLeft(64, '0'),
  'pubkey': '1' * 64,
  'sig': '2' * 128,
  'created_at': createdAt,
  'kind': 445,
  'tags': [
    ['h', _tag],
  ],
  'content': '',
});

JsonMap _subscriptions(List<String> relays, {String revision = '0'}) => {
  'subscriptions': [
    {
      'key': _route,
      'group': _group,
      'history_revision': revision,
      'relays': relays,
      'filter': {
        'kinds': [445],
        '#h': [_tag],
      },
    },
  ],
};

void main() {
  late _RelayPool pool;
  late SessionRelayTransport transport;
  late List<({String relay, String id})> received;
  late List<String> completed;
  late int capacity;
  late int now;
  late int generation;
  late Map<String, int> savedSince;
  late List<SessionHistoryAttempt> finished;
  late List<SessionHistoryAttempt> stalled;
  late Future<SessionHistoryCursor?> Function(String group, String relay) beginHistory;
  late Future<bool> Function(SessionHistoryAttempt attempt, bool Function() isCurrent, {required bool stuck})
  endHistory;

  SessionRelayTransport buildTransport(
    _RelayPool currentPool, {
    int historyLimit = SessionRelayTransport.defaultHistoryLimit,
    List<String> writeRelays = const [_first, _second],
  }) => SessionRelayTransport(
    pool: currentPool,
    historyLimit: historyLimit,
    writeRelays: writeRelays,
    lookupRelays: const [_lookup],
    nowSeconds: () => now,
    onMessage: (relay, event) => received.add((relay: relay, id: event.id)),
    beginHistory: (group, relay) => beginHistory(group, relay),
    endHistory: (attempt, isCurrent, {required stuck}) => endHistory(attempt, isCurrent, stuck: stuck),
    onGroupHistory: completed.add,
    onConnection: (_) {},
  );

  setUp(() {
    pool = _RelayPool();
    received = [];
    completed = [];
    finished = [];
    stalled = [];
    savedSince = {};
    now = 2_000_000;
    generation = 0;
    beginHistory = (_, relay) async => (since: savedSince[relay] ?? 0, generation: (++generation).toString());
    endHistory = (attempt, isCurrent, {required stuck}) async {
      if (!isCurrent()) return false;
      (stuck ? stalled : finished).add(attempt);
      return true;
    };
    transport = buildTransport(pool);
    addTearDown(() => transport.close());
  });

  Future<void> start([List<String> relays = const [_first]]) async {
    await transport.applySubscriptions(_subscriptions(relays));
    await pumpEventQueue(times: 1);
    capacity = pool.live.first.filter['limit']! as int;
  }

  void emitPage(String relay, List<NostrEvent> events) {
    for (final event in events) {
      pool.emit(RelayReceived(relay, _route, event));
    }
    pool.emit(RelayEose(relay, _route));
  }

  List<NostrEvent> page(int from, int total) => [for (var i = from; i > from - total; i--) _event(i, i)];

  test('confines browser relay operations to configured addresses', () async {
    const alias = 'WSS://FIRST.EXAMPLE/';
    const unknown = 'wss://other.example';
    const path = 'wss://first.example/unconfigured';
    final withUserInfo = Uri.parse(_first).replace(userInfo: 'user').toString();
    await start([_lookup, unknown, path, withUserInfo, alias]);
    expect(pool.open, {_first});
    expect(pool.live.single.relay, _first);
    expect(transport.groupOpenOn(_group, alias), isTrue);
    expect(transport.groupOpenOn(_group, _lookup), isFalse);

    final groupEvent = _event(1, 100);
    emitPage(_first, [groupEvent]);
    await pumpEventQueue(times: 1);
    expect(finished.single.relay, alias);
    expect(received.single, (relay: alias, id: groupEvent.id));
    expect(transport.caughtUp(alias, groupEvent), isTrue);

    await transport.connectConfigured();
    expect(pool.open, {_first, _second, _lookup});
    expect(await transport.publish(_lookup, groupEvent), 'unreachable');
    expect(await transport.publish(unknown, groupEvent), 'unreachable');
    expect(await transport.commitMissing(_lookup, groupEvent.id), isFalse);
    expect(await transport.commitMissing(unknown, groupEvent.id), isFalse);
    expect(pool.published, isEmpty);
    expect(pool.reads, isEmpty);

    const timeout = Duration(seconds: 1);
    final privateRead = await transport.query(
      [_lookup, unknown],
      {
        'kinds': [10002, 30443],
      },
      timeout: timeout,
    );
    expect(privateRead.completed, isFalse);
    expect(pool.reads, isEmpty);

    final listRead = transport.query(
      ['WSS://LOOKUP.EXAMPLE/', unknown],
      {
        'kinds': [10002],
      },
      timeout: timeout,
    );
    expect(pool.reads.single.relay, _lookup);
    pool.reads.single.finish([]);
    expect((await listRead).completed, isTrue);

    final listEvent = NostrEvent.fromJson({...groupEvent.fields, 'kind': 10002});
    expect(await transport.publish(unknown, listEvent), 'unreachable');
    final publish = transport.publish('WSS://LOOKUP.EXAMPLE/', listEvent);
    pool.emit(RelayOk(_lookup, listEvent.id, true, 'saved'));
    expect(await publish, 'accepted');
    expect(pool.published.single, (_lookup, listEvent));
  });

  test('uses configured local test relays without accepting other loopback ports', () async {
    const local = 'ws://127.0.0.1:9000';
    const other = 'ws://127.0.0.1:9001';
    final localPool = _RelayPool();
    final localTransport = buildTransport(localPool, writeRelays: const [local]);
    addTearDown(localTransport.close);
    await localTransport.applySubscriptions(_subscriptions([other, '$local/']));
    await pumpEventQueue(times: 1);
    expect(localPool.open, {local});
    expect(localPool.live.single.relay, local);
  });

  test('checks only the approving relay and requires an empty completed commit lookup', () async {
    final commit = _event(1, 100);

    final incomplete = transport.commitMissing(_first, commit.id);
    expect(pool.reads.single.relay, _first);
    expect(pool.reads.single.filter, {
      'ids': [commit.id],
    });
    pool.reads.last.result.complete(const RelayRead([], completed: false));
    expect(await incomplete, isFalse);

    final present = transport.commitMissing(_first, commit.id);
    pool.reads.last.result.complete(RelayRead([commit], completed: true));
    expect(await present, isFalse);

    final absent = transport.commitMissing(_first, commit.id);
    pool.reads.last.result.complete(const RelayRead([], completed: true));
    expect(await absent, isTrue);

    expect(await transport.commitMissing('ws://plain.example', commit.id), isFalse);
    expect(await transport.commitMissing(_first, commit.id.substring(0, 8)), isFalse);
    expect(pool.reads, hasLength(3));
  });

  test('foreground sends yield only secondary publishes and preserve the exact retry', () async {
    pool.open.addAll([_first, _second]);
    final event = _event(1, 100);
    final required = transport.publish(_first, event);
    final secondary = transport.publish(_second, event, secondary: true);
    var requiredFinished = false;
    unawaited(
      required.then<void>((_) {
        requiredFinished = true;
      }),
    );

    transport.yieldSecondaryPublishes();
    expect(await secondary, 'no_acknowledgement');
    expect(requiredFinished, isFalse);
    pool.emit(RelayOk(_first, event.id, true, 'saved'));
    expect(await required, 'accepted');

    final retry = transport.publish(_second, event, secondary: true);
    pool.emit(RelayOk(_second, event.id, true, 'saved'));
    expect(await retry, 'accepted');
    expect(pool.published, [(_first, event), (_second, event), (_second, event)]);
  });

  test('reads per-relay pages through an exact limit while both subscriptions stay live', () async {
    await start([_first, _second]);
    final latest = capacity * 5;
    emitPage(_first, page(latest, capacity));
    emitPage(_second, page(latest - capacity, capacity));
    expect(pool.reads.map((read) => (read.relay, read.filter['until'])), [
      (_first, latest - capacity + 1),
      (_second, latest - capacity * 2 + 1),
    ]);
    expect(completed, isEmpty);
    final live = _event(latest + 1, latest + 1);
    expect(transport.caughtUp(_first, live), isFalse);
    pool.emit(RelayReceived(_first, _route, live));
    expect(received.last, (relay: _first, id: live.id));

    pool.reads[0].finish(page(latest - capacity + 1, capacity));
    pool.reads[1].finish(page(latest - capacity * 2 + 1, capacity ~/ 2));
    await pumpEventQueue(times: 1);
    expect(pool.reads.length, 3);
    expect(pool.reads.last.filter['until'], latest - capacity * 2 + 2);
    expect(completed, isEmpty);

    pool.reads.last.finish(page(latest - capacity * 2 + 2, capacity ~/ 2));
    await pumpEventQueue(times: 1);
    expect(completed, [_group]);
    expect(transport.caughtUp(_first, live), isTrue);
    expect(
      received.where((event) => event.relay == _first).map((event) => event.id).toSet().length,
      capacity * 2 + capacity ~/ 2 - 1,
    );
    expect(pool.live.map((entry) => entry.relay), [_first, _second]);
    expect(pool.unsubscribed, isEmpty);
  });

  test('refreshes the eight-day Welcome window on relay reconnect', () async {
    await transport.applySubscriptions({
      'subscriptions': [
        {
          'key': 'inbox',
          'relays': [_first],
          'filter': {
            'kinds': [1059],
            '#p': [_tag],
          },
        },
      ],
    });
    expect(pool.live.single.filter['since'], now - const Duration(days: 8).inSeconds);

    pool.open.remove(_first);
    pool.emit(const RelayDisconnected(_first));
    now += const Duration(days: 1).inSeconds;
    pool.open.add(_first);
    pool.emit(const RelayOpened(_first));
    expect(pool.live.last.filter['since'], now - const Duration(days: 8).inSeconds);
  });

  test('MC-28 replays four same-second events without saturating the healthy room', () async {
    final limit = SessionRelayTransport.configuredHistoryLimit(
      testRelays: true,
      useProductionHistoryLimit: true,
      testLimit: 4,
    );
    expect(
      SessionRelayTransport.configuredHistoryLimit(testRelays: true, useProductionHistoryLimit: false, testLimit: 4),
      4,
    );
    await transport.close();
    pool = _RelayPool();
    transport = buildTransport(pool, historyLimit: limit);
    await start();

    final tied = [for (var id = 1; id <= 4; id++) _event(id, 1796864641)];
    emitPage(_first, tied);
    if (pool.reads.isNotEmpty) pool.reads.single.finish(tied);
    await pumpEventQueue(times: 1);

    expect(transport.groupHistoryStuck(_group), isFalse);
    expect(completed, [_group]);
    expect(received.map((frame) => frame.id), tied.map((event) => event.id));
  });

  test('reports a room as stuck when a full page has no earlier timestamp', () async {
    await start();
    emitPage(_first, [for (var i = 1; i <= capacity; i++) _event(i, 42)]);
    pool.reads.single.finish([for (var i = 1; i <= capacity; i++) _event(i, 42)]);
    await pumpEventQueue(times: 1);

    expect(transport.groupHistoryStuck(_group), isTrue);
    expect(stalled.map((attempt) => attempt.relay), [_first]);
    expect(finished, isEmpty);
    expect(completed, isEmpty);
    expect(pool.reads.length, 1);
    expect(pool.unsubscribed, isEmpty);
  });

  test('starts a returning relay from its original range and discards stale reads', () async {
    await start();
    emitPage(_first, page(capacity * 2, capacity));
    final stale = pool.reads.single;
    pool.open.remove(_first);
    pool.emit(const RelayDisconnected(_first));
    pool.open.add(_first);
    pool.emit(const RelayOpened(_first));
    await pumpEventQueue(times: 1);
    expect(pool.live.last.filter['until'], isNull);
    stale.finish(page(capacity + 1, capacity));
    await pumpEventQueue(times: 1);
    expect(completed, isEmpty);
    expect(received.length, capacity);

    emitPage(_first, page(capacity * 2, capacity));
    pool.reads.last.finish(page(capacity + 1, capacity ~/ 2));
    await pumpEventQueue(times: 1);
    expect(completed, [_group]);
    expect(transport.groupHistoryStuck(_group), isFalse);
  });
  test('does not subscribe until the durable start boundary is available', () async {
    final committed = Completer<SessionHistoryCursor?>();
    beginHistory = (_, _) => committed.future;
    await transport.applySubscriptions(_subscriptions([_first]));
    expect(pool.live, isEmpty);
    expect(pool.isOpen(_first), isTrue);
    expect(transport.groupOpenOn(_group, _first), isFalse);
    committed.complete((since: 421, generation: 'persisted'));
    await pumpEventQueue(times: 1);
    expect(pool.live.single.filter['since'], 421);
    expect(transport.groupOpenOn(_group, _first), isTrue);
    emitPage(_first, [_event(1, 421)]);
    await pumpEventQueue(times: 1);
    expect(finished, [(group: _group, relay: _first, generation: 'persisted')]);
  });

  test('a closed page keeps its bound and another relay resumes from its own durable cursor', () async {
    savedSince.addAll({_first: 3, _second: 9});
    final firstEnd = endHistory;
    endHistory = (attempt, isCurrent, {required stuck}) async {
      final applied = await firstEnd(attempt, isCurrent, stuck: stuck);
      if (applied && !stuck) savedSince[attempt.relay] = 77;
      return applied;
    };
    await start([_first, _second]);
    expect(pool.live.map((request) => request.filter['since']), [3, 9]);

    emitPage(_first, [_event(1, 77)]);
    emitPage(_second, page(capacity * 2, capacity));
    pool.reads.single.finish(page(capacity + 1, 4), completed: false);
    await pumpEventQueue(times: 1);
    expect(finished.map((attempt) => attempt.relay), [_first]);
    expect(pool.reads.single.filter['since'], 9);
    await transport.close();

    pool = _RelayPool();
    transport = buildTransport(pool);
    await start([_first, _second]);
    expect(pool.live.map((request) => request.filter['since']), [77, 9]);
  });

  test('a refetch revision requests the earlier boundary and ignores the superseded page', () async {
    savedSince[_first] = 100;
    await start();
    emitPage(_first, page(capacity * 2, capacity));
    final oldPage = pool.reads.single;
    savedSince[_first] = 12;
    await transport.applySubscriptions(_subscriptions([_first], revision: '1'));
    await pumpEventQueue(times: 1);
    expect(pool.live.map((request) => request.filter['since']), [100, 12]);
    expect(pool.unsubscribed, [_first]);

    oldPage.finish(page(capacity + 1, 4));
    await pumpEventQueue(times: 1);
    expect(finished, isEmpty);
    emitPage(_first, [_event(1, 12)]);
    await pumpEventQueue(times: 1);
    expect(finished.single.generation, '2');
  });

  test('a disconnect before queued intake is durable prevents an EOSE cursor update', () async {
    savedSince[_first] = 17;
    final entered = Completer<void>();
    final release = Completer<void>();
    final original = endHistory;
    endHistory = (attempt, isCurrent, {required stuck}) async {
      entered.complete();
      await release.future;
      return original(attempt, isCurrent, stuck: stuck);
    };
    await start();
    emitPage(_first, [_event(1, 90)]);
    await entered.future;
    pool.open.remove(_first);
    pool.emit(const RelayDisconnected(_first));
    release.complete();
    await pumpEventQueue(times: 1);
    expect(finished, isEmpty);
    expect(completed, isEmpty);

    pool.open.add(_first);
    pool.emit(const RelayOpened(_first));
    await pumpEventQueue(times: 1);
    expect(pool.live.last.filter['since'], 17);
  });
}

final class _Read(this.relay, this.filter) {
  final String relay;
  final JsonMap filter;
  final result = Completer<RelayRead>();

  void finish(List<NostrEvent> events, {bool completed = true}) =>
      result.complete(RelayRead(events, completed: completed));
}

final class _RelayPool implements RelayPool {
  final _signals = StreamController<RelaySignal>.broadcast(sync: true);
  final open = <String>{};
  final live = <({String relay, JsonMap filter})>[];
  final reads = <_Read>[];
  final unsubscribed = <String>[];
  final published = <(String, NostrEvent)>[];

  @override
  Stream<RelaySignal> get signals => _signals.stream;

  void emit(RelaySignal signal) => _signals.add(signal);

  @override
  bool isOpen(String relay) => open.contains(relay);

  @override
  int? maxEventBytes(String relay) => null;

  @override
  Future<void> connect(Set<String> relays) async => open.addAll(relays);

  @override
  bool publish(String relay, NostrEvent event) {
    published.add((relay, event));
    return true;
  }

  @override
  void subscribe(String relay, String subscription, JsonMap filter) => live.add((relay: relay, filter: filter));

  @override
  void unsubscribe(String relay, String subscription) => unsubscribed.add(relay);

  @override
  Future<RelayRead> query(List<String> relays, JsonMap filter, {required Duration timeout}) {
    final read = _Read(relays.single, filter);
    reads.add(read);
    return read.result.future;
  }

  @override
  Future<void> close() => _signals.close();
}
