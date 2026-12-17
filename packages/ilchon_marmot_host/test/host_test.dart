@Tags(['host-unit'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/testing.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:test/test.dart';

import 'fakes.dart';

Future<Result<SendReceipt, NetFailure>> send(Rig r, {String key = 'one', String text = '안녕'}) => r.network.send(
  const RoomId('ab'),
  PeerPayload(Uint8List.fromList(utf8.encode(text))),
  OutboxKey(key),
  kind: 42,
  tags: [
    ['seq', '8'],
  ],
  createdAtS: 123,
);
void main() {
  late Rig r;
  setUp(() {
    r = Rig();
  });
  tearDown(() async {
    await r.dispose();
  });
  test('H8 start rejects absent lock before storage or facade access', () async {
    r.fresh();
    expect(await r.network.start(lockHeld: false), const Err<void, NetFailure>(NetFailure.profileOpenElsewhere));
    expect(r.factory.calls, isEmpty);
    expect(r.kv.writeLog, isEmpty);
  });
  test('C1 start version mismatch never calls open or deletes state', () async {
    r.factory.api = '2.0';
    r.fresh();
    expect(await r.network.start(lockHeld: true), const Err<void, NetFailure>(NetFailure.versionMismatch));
    expect(r.factory.calls.map((c) => c.$1), ['info', 'close']);
    expect(r.kv.writeLog, isEmpty);
  });
  test('T-OWN-01 H19 send preserves content metadata and stores receipt atomically', () async {
    await r.start();
    expect(await send(r), isA<Ok<SendReceipt, NetFailure>>());
    final input = r.factory.calls.lastWhere((c) => c.$1 == 'app_send').$2;
    expect(input, {
      'room_id': 'ab',
      'kind': 42,
      'content': '안녕',
      'tags': [
        ['seq', '8'],
      ],
      'created_at': 123,
    });
    final own = await r.json('mdk/own/${hexId(1010)}');
    expect(own['client_msg_id'], 'one');
    expect(own.containsKey('content'), isFalse);
    expect(r.kv.writeLog.any((keys) => keys.contains('mdk/state') && keys.contains('mdk/own/${hexId(1010)}')), isTrue);
  });
  test('T-OWN-08 INV-12 CP-19 restart returns same receipt without second F18', () async {
    await r.start();
    final first = await send(r);
    await r.network.stop();
    r.fresh();
    await r.network.start(lockHeld: true);
    final writes = r.kv.writeLog.length;
    final calls = r.factory.calls.length;
    expect(await r.network.lookupReceipt(const OutboxKey('one')), (first as Ok<SendReceipt, NetFailure>).value);
    expect(await r.network.lookupReceipt(const OutboxKey('missing')), isNull);
    expect(r.kv.writeLog, hasLength(writes));
    expect(r.factory.calls, hasLength(calls));
    expect(await send(r), first);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
  });
  test('room queries return committed state while another send is being saved', () async {
    const room = RoomId('ab');
    await r.start();
    await send(r, key: 'saved');
    await r.settle();

    final release = r.kv.stall();
    final sending = send(r, key: 'in-flight');
    List<RoomEntry>? rooms;
    try {
      await r.clock.pump();
      unawaited(r.network.rooms().then((value) => rooms = value));
      await r.clock.pump();
      expect(rooms?.map((entry) => entry.id), [room]);
    } finally {
      release();
      await sending;
    }
    expect(await r.network.pendingOutbox(room), {const OutboxKey('saved'), const OutboxKey('in-flight')});
  });
  test('welcome and superseded EOSE frames do not delay a send behind room convergence', () async {
    await r.start();
    await r.settle();
    final release = Completer<void>();
    r.factory.advanceDelay = release.future;
    r.pool.emit(const RelayEose(relay, 'welcome'));
    r.pool.emit(const RelayEose(relay, 'group:ab:superseded'));
    Result<SendReceipt, NetFailure>? result;
    final sending = send(r).then((value) => result = value);
    try {
      await r.clock.pump();
      expect(result, isA<Ok<SendReceipt, NetFailure>>());
    } finally {
      release.complete();
      await sending;
    }
  });
  test('partial EOSE releases deferred messages only in the room with received events', () async {
    const thirdRelay = 'wss://three.example';
    const targets = [relay, relay2, thirdRelay];
    r.fresh(writeRelays: targets);
    final otherGroup = 'c' * 64;
    r.factory.initial['rooms'] = [
      room()..['relays'] = targets,
      room(id: 'cd')
        ..['nostr_group_id'] = otherGroup
        ..['relays'] = targets,
    ];
    r.pool.open.addAll(targets);
    await r.network.start(lockHeld: true);
    final messages = <InboundMessage>[];
    r.network.attachInbox((message) async => messages.add(message));

    String subscription(String group) =>
        r.pool.subscriptions.firstWhere((entry) => (entry.$3['#h'] as List?)?.single == group).$2;
    void receive(String from, String group, int id) {
      r.pool.emit(
        RelayReceived(
          from,
          subscription(group),
          NostrEvent.fromJson(
            event(
              id,
              tags: [
                ['h', group],
              ],
            ),
          ),
        ),
      );
    }

    r.factory.dependsOn.addAll({hexId(71): hexId(70), hexId(81): hexId(80)});
    r.factory.inboundEffects.addAll({
      hexId(71): [delivered(71)],
      hexId(81): [delivered(81)..['room_id'] = 'cd'],
    });
    receive(relay, otherGroup, 81);
    receive(relay2, otherGroup, 80);
    receive(relay, peer, 71);
    r.pool.emit(RelayEose(relay, subscription(peer)));
    receive(relay2, peer, 70);
    await r.settle();
    expect(messages, isEmpty);

    const reply = '대기 중이던 답장';
    r.factory.queueSend = true;
    expect(await send(r, text: reply), isA<Ok<SendReceipt, NetFailure>>());
    await r.settle();
    expect(r.pool.published.where((attempt) => attempt.$2.fields['content'] == reply), isEmpty);

    r.pool.emit(RelayEose(relay2, subscription(peer)));
    await r.settle();
    expect(messages.map((message) => (message.room, message.messageId)), [(const RoomId('ab'), hexId(71))]);
    expect(r.pool.published.where((attempt) => attempt.$2.fields['content'] == reply), isNotEmpty);
  });
  test('room queries hide the peer as soon as recovery quarantines the room', () async {
    const id = RoomId('ab');
    await r.start();
    await send(r, key: 'saved');
    await r.settle();
    expect(await r.network.rooms(), [RoomEntry(id: id, peer: PeerId(peer))]);

    final release = Completer<void>();
    r.factory.roomsDelayOnOpen = release.future;
    r.factory.quarantined.add(id.value);
    r.kv.failNextWrite(failure: StorageFailure.quota);
    final sending = send(r, key: 'recovering');
    try {
      await r.clock.pump();
      expect(r.network.health(id), RoomHealth.unreadable);
      final entry = (await r.network.rooms()).single;
      expect(entry.id, id);
      expect(entry.peer, isNull);
    } finally {
      release.complete();
      await sending;
    }
  });
  test('room queries drop a quarantined room immediately after forgetting it', () async {
    const id = RoomId('ab');
    r.factory.quarantined.add(id.value);
    await r.start();
    expect(await r.network.rooms(), [const RoomEntry(id: id, peer: null)]);
    await r.network.forget(id, mintRoomOpTicketForTest());
    expect(await r.network.rooms(), isEmpty);
    expect(r.network.health(id), RoomHealth.missing);
  });
  test('C6 H17 quota failure emits no bytes and reopens without repeating F18', () async {
    await r.start();
    r.pool.open.add(relay);
    r.kv.failNextWrite(failure: StorageFailure.quota);
    expect(await send(r), const Err<SendReceipt, NetFailure>(NetFailure.storageFull));
    expect(r.pool.published, isEmpty);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
    expect(r.factory.calls.where((c) => c.$1 == 'open').length, greaterThan(1));
  });
  test('H1 C3 T-OBL-02 publication observes durable obligation and attempting marker', () async {
    await r.start();
    r.pool.onPublish = (_, e) {
      final writes = r.kv.opLog.expand((x) => x).whereType<Put>().where((p) => p.key == 'mdk/state');
      final state = jsonDecode(utf8.decode(writes.last.value.skip(26).toList())) as JsonMap;
      final o = (state['obligations']! as List).cast<JsonMap>().firstWhere((o) => o['id'] == e.id);
      expect(((o['targets']! as List).first as JsonMap)['status'], 'attempting');
    };
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    expect(r.pool.published, hasLength(1));
  });
  test('H2 T-OWN-03 F24 effects persist before published and F33', () async {
    await r.start();
    r.pool.open.add(relay);
    final updates = <SendUpdate>[];
    final sub = r.network.sendUpdates.listen(updates.add);
    addTearDown(sub.cancel);
    await send(r);
    await r.settle();
    expect(updates, isEmpty);
    r.pool.emit(RelayOk(relay, hexId(10), false, 'duplicate: private text'));
    await r.settle();
    expect(
      updates,
      hasLength(1),
      reason: 'calls=${r.factory.calls} published=${r.pool.published.map((p) => p.$2.id).toList()}',
    );
    expect(updates.single.s, SendState.published);
    expect(updates.single.key, const OutboxKey('one'));
    expect((await r.json('mdk/own/${hexId(1010)}'))['status'], 'published');
    expect(r.factory.calls.any((c) => c.$1 == 'app_published_ack'), isTrue);
    expect(jsonEncode(await r.json('mdk/meta')), isNot(contains('private text')));
    await r.network.stop();
    await r.start();
    expect(r.network.publishedKeys, contains(const OutboxKey('one')));
    expect(r.factory.calls.where((call) => call.$1 == 'app_send'), hasLength(1));
  });
  test('T-OBL-06 timeout reports unknown at 12 seconds and keeps retry duty', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    await r.clock.advance(const Duration(seconds: 11));
    await r.settle();
    expect(r.factory.calls.where((c) => c.$1 == 'attempt_report'), isEmpty);
    await r.clock.advance(const Duration(seconds: 1));
    await r.settle();
    expect(r.factory.calls.lastWhere((c) => c.$1 == 'attempt_report').$2['outcome'], {'result': 'unknown'});
    expect(r.network.health(const RoomId('ab')), RoomHealth.sending);
  });
  test('H5 T-OBL-12 restart retries byte-identical uncertain event', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    final original = r.pool.published.first.$2.fields;
    await r.network.stop();
    r.pool.open.add(relay);
    r.fresh();
    await r.network.start(lockHeld: true);
    await r.settle();
    expect(r.pool.published.last.$2.fields, original);
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
  });
  test('H8 overlapping sends and relay callbacks never overlap facade calls', () async {
    await r.start();
    await Future.wait([for (var i = 0; i < 10; i++) send(r, key: '$i')]);
    expect(r.factory.maxActive, 1);
    expect(await r.network.pendingOutbox(const RoomId('ab')), hasLength(10));
  });
  test('T-OWN-09 recall returns only unattempted keys and preserves room', () async {
    await r.start();
    await send(r, key: 'drop');
    expect(await r.network.recall(const RoomId('ab'), {const OutboxKey('drop')}), {const OutboxKey('drop')});
    expect(await r.network.recall(const RoomId('ab'), {const OutboxKey('drop')}), isEmpty);
    expect(r.network.health(const RoomId('ab')), RoomHealth.ok);
  });
  test('T-IN-01 H6 original deletion and effects share state transaction', () async {
    await r.start();
    r.factory.injected['ingest'] = [delivered(70)];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(70))));
    await r.settle();
    expect(await r.kv.get('mdk/in/${hexId(70)}'), isNull);
    expect(await r.kv.get('mdk/seen/${hexId(70)}'), isNotNull);
    final ops = r.kv.opLog.where((ops) => ops.whereType<Del>().any((d) => d.key == 'mdk/in/${hexId(70)}')).single;
    expect(ops.whereType<Put>().map((p) => p.key), containsAll(['mdk/state', 'mdk/meta']));
  });
  test('T-FX-02 H7 effect waits for consumer acknowledgement', () async {
    await r.start();
    final gate = Completer<void>();
    final received = <InboundMessage>[];
    r.network.attachInbox((m) {
      received.add(m);
      return gate.future;
    });
    r.factory.injected['ingest'] = [delivered(70)];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(70))));
    await r.settle();
    expect(received.single.messageId, hexId(70));
    expect(await r.kv.keys(prefix: 'mdk/fx/'), hasLength(1));
    gate.complete();
    await r.settle();
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
  });
  test('T-IN-03 H12 resource refusal is refetched and never terminally seen', () async {
    await r.start();
    r.factory.dispositions[hexId(80)] = 'resource_refused:capacity';
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(80, time: 12))));
    await r.settle();
    expect(await r.kv.get('mdk/seen/${hexId(80)}'), isNull);
    expect((await r.json('mdk/meta'))['refetch'], {'ab': 12});
  });
  test('T-IN-09 deferred never advances catchup and eight events arm old epoch refetch', () async {
    await r.start();
    for (var n = 100; n < 108; n++) {
      r.factory.dispositions[hexId(n)] = 'deferred';
      r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(n, time: 2000))));
    }
    await r.settle();
    final meta = await r.json('mdk/meta');
    expect((meta['catchup']! as JsonMap)['ab'], 0);
    expect((meta['refetch']! as JsonMap)['ab'], -2600);
  });
  test('T-IN-WRAP invalid gift never reaches facade', () async {
    await r.start();
    r.identity.canUnwrap = false;
    r.pool.emit(RelayReceived(relay, 'welcome', NostrEvent.fromJson(event(90, kind: 1059))));
    await r.settle();
    expect(r.factory.calls.any((c) => {'welcome_preview', 'welcome_join'}.contains(c.$1)), isFalse);
    expect((await r.json('mdk/seen/${hexId(90)}'))['code'], 'bad_input');
  });
  test('H13 H18 T-OWN-05 losing branch durably asks core to resend without F18', () async {
    await r.start();
    await send(r);
    r.factory.injected['advance'] = [
      {
        'id': 'withdrawn:aa',
        'type': 'withdrawn',
        'room_id': 'ab',
        'app_event_id': hexId(1010),
        'message_id': 'aa',
        'own': true,
        'reason': 'losing_branch',
      },
    ];
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    expect((await r.json('mdk/own/${hexId(1010)}'))['status'], 'resend_owed');
    expect(await r.kv.keys(prefix: 'mdk/fx/'), hasLength(1));
    expect(r.factory.calls.where((c) => c.$1 == 'app_send'), hasLength(1));
    await r.network.dropResend(SendReceipt(hexId(1010)));
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
  });
  test('R-REV stale writer aborts before publishing and requires reload', () async {
    await r.start();
    await r.kv.write([Put(wtokenKey, Uint8List.fromList(List.filled(16, 99)))]);
    expect(await send(r), const Err<SendReceipt, NetFailure>(NetFailure.reloadRequired));
    expect(r.pool.published, isEmpty);
  });
  test('H16 orphan snapshot is retained and unreadable survives subsequent restarts', () async {
    await r.start();
    await send(r);
    await r.network.stop();
    final original = await r.kv.get('mdk/state');
    r.factory.hydration.add('ab');
    r.fresh();
    await r.network.start(lockHeld: true);
    expect(r.network.health(const RoomId('ab')), RoomHealth.unreadable);
    expect(await r.kv.get('mdk/state.orphan'), original);
    await r.network.stop();
    r.factory.hydration.clear();
    r.fresh();
    await r.network.start(lockHeld: true);
    expect(r.network.health(const RoomId('ab')), RoomHealth.unreadable);
    expect(await send(r, key: 'new'), const Err<SendReceipt, NetFailure>(NetFailure.roomUnreadable));
  });
  test('R-BFC lost lock reloads and persisted pagehide leaves engine running', () async {
    await r.start();
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.pagehide, persisted: true));
    await r.settle();
    expect(r.factory.calls.last.$1, isNot('close'));
    r.lock.lost = true;
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.pageshow, persisted: true));
    await r.settle();
    expect(r.lifecycle.reloads, 1);
  });
  test('H20 stop timeout forbids reopening the same page', () async {
    await r.start();
    final release = r.kv.stall();
    final pending = send(r);
    await r.clock.pump();
    final stopped = r.network.stop();
    await r.clock.advance(const Duration(seconds: 10));
    await stopped;
    expect(await r.network.start(lockHeld: true), const Err<void, NetFailure>(NetFailure.reloadRequired));
    release();
    await pending;
  });
  for (final failure in ['connectivity_restored', 'storage', 'wake_plan']) {
    test('RF-15A a single $failure error during reconnect restores the engine once', () async {
      await r.start();
      final before = r.factory.engines.length;
      if (failure == 'storage') {
        r.kv.failNextWrite();
      } else {
        r.factory.errors[failure] = ['internal'];
      }
      r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
      await r.settle();
      final wakesBeforeRetry = failure == 'wake_plan' ? 1 : 0;
      expect(r.pool.wakeCount, wakesBeforeRetry);
      expect(r.factory.engines, hasLength(before + 1));
      r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
      await r.settle();
      expect(r.pool.wakeCount, wakesBeforeRetry + 1);
      expect(r.factory.engines, hasLength(before + 1));
    });
  }
  test('only network recovery interrupts socket backoff', () async {
    await r.start();
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.visible));
    await r.settle();
    expect(r.pool.wakeCount, 0);
    final before = r.factory.calls.length;
    r.lifecycle.controller.add(const LifecycleSignal(LifecycleKind.online));
    await r.settle();
    expect(r.pool.wakeCount, 1);
    expect(r.factory.calls.skip(before).where((c) => c.$1 == 'connectivity_restored'), hasLength(1));
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.pool.wakeCount, 1);
  });
  test('T-TMR-04 connectivity calls F30 before any EOSE', () async {
    await r.start();
    final before = r.factory.calls.length;
    r.pool.emit(const RelayOpened(relay));
    await r.settle();
    expect(r.factory.calls.skip(before).any((c) => c.$1 == 'connectivity_restored'), isTrue);
  });
  test('relay prefix and silence policies keep empty connections open', () {
    expect(RelayPolicy.outcome(false, 'rate-limited: hidden text'), {'result': 'rejected', 'prefix': 'rate_limited'});
    expect(RelayPolicy.shouldReconnect(awaitingReply: false, silenceMs: 60000), isFalse);
    expect(RelayPolicy.shouldReconnect(awaitingReply: true, silenceMs: 12000), isFalse);
    expect(RelayPolicy.shouldReconnect(awaitingReply: true, silenceMs: 15001), isTrue);
    expect(RelayPolicy.reconnectDelay(0, 0), 500);
    expect(RelayPolicy.reconnectDelay(100, .5), 11500);
  });
  test('T-OBL-03 subscription readback acknowledges exactly that relay target', () async {
    await r.start();
    r.pool.open.add(relay);
    await send(r);
    await r.settle();
    final published = r.pool.published.single.$2;
    r.pool.emit(RelayReceived(relay, 'group:ab', published));
    await r.settle();
    expect(r.factory.calls.lastWhere((c) => c.$1 == 'attempt_report').$2['outcome'], {'result': 'accepted_readback'});
    final targets = (r.factory.engines.last.obligations.single['targets']! as List).cast<JsonMap>();
    expect(targets.first['status'], 'accepted');
    expect(targets.last['status'], 'not_attempted');
  });
  test('T-FX-03 successful consumer deletes only its acknowledged durable effect', () async {
    await r.start();
    final gate = Completer<void>();
    final received = <String>[];
    r.network.attachInbox((m) {
      received.add(m.messageId);
      return gate.future;
    });
    r.factory.injected['ingest'] = [delivered(70)];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(70))));
    await r.settle();
    expect(await r.kv.keys(prefix: 'mdk/fx/'), hasLength(1));
    gate.complete();
    await r.settle();
    expect(received, [hexId(70)]);
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
  });
  test('inbox continues with effects admitted while an earlier consumer is still pending', () async {
    await r.start();
    final gate = Completer<void>();
    final received = <String>[];
    r.network.attachInbox((m) {
      received.add(m.messageId);
      return received.length == 1 ? gate.future : Future<void>.value();
    });
    r.factory.injected['ingest'] = [delivered(70)];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(70))));
    await r.settle();
    r.factory.injected['ingest'] = [delivered(71)];
    r.pool.emit(RelayReceived(relay, 'group:ab', NostrEvent.fromJson(event(71))));
    await r.settle();
    expect(received, [hexId(70)]);
    gate.complete();
    await r.settle();
    expect(received, [hexId(70), hexId(71)]);
    expect(await r.kv.keys(prefix: 'mdk/fx/'), isEmpty);
  });
  test('startup waits for profile unlock before reading any secure storage', () async {
    final store = CrashKv(r.kv);
    r.hostStore = store;
    r.identity.unlocked = false;
    r.identity.unlockGate = Completer<void>();
    r.fresh();
    final start = r.network.start(lockHeld: true);
    await r.clock.pump();
    expect(store.getCalls, isEmpty);
    expect(r.factory.calls, isEmpty);
    r.identity.unlocked = true;
    r.identity.unlockGate!.complete();
    expect(await start, const Ok<void, NetFailure>(null));
    expect(store.getCalls, containsAll(['mdk/state', 'mdk/meta', wtokenKey]));
  });
}
