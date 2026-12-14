@TestOn('chrome')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/testing.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_mdk_web/ilchon_mdk_web.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';

const _stepLimit = Duration(seconds: 10);

Future<T> _step<T>(String label, Future<T> action, {String Function()? details}) => action.timeout(
  _stepLimit,
  onTimeout: () => throw TimeoutException(details == null ? label : '$label (${details()})', _stepLimit),
);

void main() {
  late _Relay relay;
  late WebFacadeFactory factory;

  setUp(() async {
    relay = await _Relay.open();
    addTearDown(relay.close);
    final assets = Uri.parse(relay.url).replace(scheme: 'http');
    factory = WebFacadeFactory(
      module: assets.resolve('ilchon_mdk_wasm.js'),
      wasm: assets.resolve('ilchon_mdk_wasm_bg.wasm'),
    );
  });

  test('Chrome loads the local release facade and creates independent engines', () async {
    await factory.prepare();
    expect(factory.usesWorker, isTrue);
    final a = await factory.create();
    final b = await factory.create();
    addTearDown(() => b.call('close', '{}'));
    final info = FacadeBoundary.parseOutput('info', await a.call('info', '{}'));
    expect(info.ok, isTrue);
    expect(info.value, containsPair('facade_api', '1.1'));
    expect(info.value, containsPair('features', isEmpty));
    expect(FacadeBoundary.parseOutput('close', await a.call('close', '{}')).ok, isTrue);
    final closed = FacadeBoundary.parseOutput('info', await a.call('info', '{}'));
    expect((closed.ok, closed.code, closed.retry), (false, 'closed', false));
    expect(FacadeBoundary.parseOutput('info', await b.call('info', '{}')).value, info.value);
  });

  test('missing assets fail prepare instead of falling back to the page thread', () async {
    // The page-thread path compiles only the wasm in prepare, so a missing module would pass there.
    final missingModule = WebFacadeFactory(module: factory.module.resolve('missing.js'), wasm: factory.wasm);
    await expectLater(missingModule.prepare(), throwsA(isA<StateError>()));
    final missingWasm = WebFacadeFactory(module: factory.module, wasm: factory.wasm.resolve('missing.wasm'));
    await expectLater(missingWasm.prepare(), throwsA(isA<StateError>()));
    await expectLater(missingWasm.create(), throwsA(isA<StateError>()));
  });

  test('Chrome facade engine returns the real structured bad-input error', () async {
    final engine = await factory.create();
    addTearDown(() => engine.call('close', '{}'));
    final result = FacadeBoundary.parseOutput('open', await engine.call('open', '{'));
    expect((result.ok, result.code, result.retry, result.detail), (false, 'bad_input', false, 'invalid_argument'));
  });

  test('a new facade accepts the kind-450 proof before exposing rooms', () async {
    final identity = await _Identity.open(relay, 'A');
    final engine = await factory.create();
    addTearDown(() => engine.call('close', '{}'));
    final opened = FacadeBoundary.parseOutput(
      'open',
      await engine.call(
        'open',
        jsonEncode({'state': null, 'now_ms': const _BrowserClock().now().epochMs, 'identity_pubkey': identity.pubkey}),
      ),
    );
    expect(opened.ok, isTrue);
    final requests = ((opened.value! as JsonMap)['sign_requests']! as List).cast<JsonMap>();
    final proof = SignRequest.fromJson(requests.single);
    expect(proof.fields['unsigned'], containsPair('kind', 450));
    final waiting = FacadeBoundary.parseOutput('rooms', await engine.call('rooms', '{}'));
    expect((waiting.ok, waiting.code, waiting.retry), (false, 'not_ready', false));
    expect(
      FacadeBoundary.parseOutput(
        'sign_complete',
        await engine.call(
          'sign_complete',
          jsonEncode({
            'results': await identity.sign([proof]),
          }),
        ),
      ).ok,
      isTrue,
    );
    expect(FacadeBoundary.parseOutput('rooms', await engine.call('rooms', '{}')).value, isEmpty);
  });

  test('two Marmot profiles exchange messages and resume interrupted sends from the saved facade', () async {
    const clock = _BrowserClock();
    final alice = await _step('Alice signer', _Identity.open(relay, 'A'));
    final bob = await _step('Bob signer', _Identity.open(relay, 'B'));
    final aliceStore = MemorySecureKv();
    final bobStore = MemorySecureKv();
    final calls = <String, String>{};
    String progress() =>
        '${calls.entries.map((e) => '${e.key}: ${e.value}').join(', ')}; '
        'writes A=${aliceStore.writeLog.length} B=${bobStore.writeLog.length}; '
        'pending signatures: ${relay.pendingSignatures.join(', ')}';

    MarmotNetwork network(_Identity identity, SecureKv store) {
      final lifecycle = WebHostLifecycle();
      final network = MarmotNetwork(
        factory: _TrackedFactory(factory, (call) => calls[identity._actor] = call),
        relays: WebRelayPool(
          nowMs: () => clock.now().epochMs,
          schedule: (delay, callback) => clock.after(delay, callback).cancel,
          random: () => 0,
        ),
        store: store,
        clock: clock,
        entropy: SeededEntropy(identity.pubkey),
        identity: identity,
        codec: const WebStateCodec(),
        digest: const WebHostDigest(),
        profileLock: const _HeldLock(),
        lifecycle: lifecycle,
        writeRelays: [relay.url],
        lookupRelays: [relay.url],
      );
      addTearDown(() async {
        await network.stop();
        await lifecycle.dispose();
      });
      return network;
    }

    final a = network(alice, aliceStore);
    final b = network(bob, bobStore);
    expect(
      await _step('start Alice host', a.start(lockHeld: true), details: progress),
      const Ok<void, NetFailure>(null),
    );
    expect(await _step('start Bob host', b.start(lockHeld: true), details: progress), const Ok<void, NetFailure>(null));

    Future<InviteRef> inviteRef(MarmotNetwork host) async =>
        (host.myInviteRef ?? await host.myInviteRefChanges.map((_) => host.myInviteRef).firstWhere((v) => v != null))!;

    final reference = await _step('Bob key package publication', inviteRef(b));
    final invite = b.invites.first;
    final opened = await _step(
      'Alice room creation and Welcome publication',
      a.openRoomWith(PeerId(bob.pubkey), mintRoomOpTicketForTest(), onlyRef: reference),
    );
    expect(opened, isA<Ok<RoomId, NetFailure>>());
    final room = (opened as Ok<RoomId, NetFailure>).value;
    final welcome = await _step('Bob Welcome receipt', invite);
    expect(welcome.inviter, PeerId(alice.pubkey));
    expect(
      await _step('Bob joins the room', b.accept(welcome.id, mintRoomOpTicketForTest())),
      Ok<RoomId, NetFailure>(room),
    );

    final received = Completer<InboundMessage>();
    b.attachInbox((message) async => received.complete(message));
    Future<void> send(MarmotNetwork sender, OutboxKey key, String content) async {
      final result = await _step(
        'save message ${key.value}',
        sender.send(
          room,
          PeerPayload(Uint8List.fromList(utf8.encode(content))),
          key,
          kind: 9,
          tags: const [],
          createdAtS: clock.now().epochMs ~/ 1000,
        ),
      );
      expect(result, isA<Ok<SendReceipt, NetFailure>>());
    }

    final published = a.sendUpdates.firstWhere((update) => update.s == SendState.published);
    await send(a, const OutboxKey('hello:first'), 'hello');
    final hello = await _step('Bob receives hello', received.future);
    expect((hello.room, hello.sender, hello.content), (room, PeerId(alice.pubkey), 'hello'));
    await _step('Alice gets hello publication ACK', published);
    await _step('Alice key package publication', inviteRef(a));

    final interrupted = relay.dropNextGroupEventFrom(alice.pubkey);
    await send(a, const OutboxKey('attempted'), '재개할 메시지');
    final attempted = await _step('relay sees the interrupted outgoing EVENT', interrupted);
    const recalled = OutboxKey('recall');
    await send(a, recalled, '회수할 메시지');
    expect(await _step('Alice has the second message pending', a.pendingOutbox(room)), contains(recalled));
    await _step('stop Alice before acknowledgement', a.stop());

    final afterRestart = <String>[];
    final markerReceived = Completer<void>();
    b.attachInbox((message) async {
      afterRestart.add(message.content);
      if (message.content == '마지막 메시지') markerReceived.complete();
    });
    final reopened = network(alice, aliceStore);
    final accepted = reopened.sendUpdates.firstWhere((update) => update.s == SendState.published);
    final restart = Stopwatch()..start();
    final resent = relay.observeEvent(attempted.id).then((frame) => (frame, restart.elapsed));
    expect(
      await _step(
        'restart Alice with saved outbox',
        reopened.start(lockHeld: true, recallBeforePublish: {PeerId(bob.pubkey)}),
        details: progress,
      ),
      const Ok<void, NetFailure>(null),
    );
    final (frame, sinceRestart) = await _step('relay sees the retained EVENT after restart', resent, details: progress);
    expect(sinceRestart, lessThan(_stepLimit));
    expect(frame.fields, attempted.fields);
    await _step('restarted Alice gets the retained EVENT ACK', accepted, details: progress);
    expect(await _step('restarted Alice has no pending messages', reopened.pendingOutbox(room)), isEmpty);
    await send(reopened, const OutboxKey('marker'), '마지막 메시지');
    await _step('Bob receives the final message', markerReceived.future);
    expect(afterRestart, ['재개할 메시지', '마지막 메시지']);
  }, timeout: const Timeout(Duration(minutes: 2)));
}

final class _TrackedFactory implements FacadeFactory {
  _TrackedFactory(this._factory, this._record);

  final WebFacadeFactory _factory;
  final void Function(String) _record;

  @override
  Future<FacadeEngine> create() async {
    _record('creating facade');
    return _TrackedEngine(await _factory.create(), _record);
  }
}

final class _TrackedEngine implements FacadeEngine {
  _TrackedEngine(this._engine, this._record);

  final FacadeEngine _engine;
  final void Function(String) _record;

  @override
  Future<String> call(String method, String inputJson) async {
    _record('calling $method');
    final response = await _engine.call(method, inputJson);
    _record('returned $method');
    return response;
  }
}

final class _Relay {
  _Relay(this._channel, this._messages, this.url) {
    unawaited(_handleMessages());
  }

  final StreamChannel<Object?> _channel;
  final StreamIterator<Object?> _messages;
  final String url;
  final _events = <String, NostrEvent>{};
  final _subscriptions = <(int, String), JsonMap>{};
  final _signing = <int, (String, Completer<Object?>)>{};
  final _watching = <String, Completer<NostrEvent>>{};
  final _socketAuthors = <int, String>{};
  (String, Completer<NostrEvent>)? _dropGroup;
  int _serial = 0;

  static Future<_Relay> open() async {
    final channel = spawnHybridUri('../support/relay_harness.dart', message: 'facade');
    final messages = StreamIterator(channel.stream);
    if (!await messages.moveNext()) throw StateError('The relay harness did not start');
    return _Relay(channel, messages, messages.current! as String);
  }

  Future<Object?> sign(JsonMap request) {
    final id = ++_serial;
    final reply = Completer<Object?>();
    _signing[id] = ('${request['actor']} ${request['operation']}', reply);
    _channel.sink.add(['sign', id, jsonEncode(request)]);
    return reply.future;
  }

  Iterable<String> get pendingSignatures => _signing.values.map((request) => request.$1);

  Future<NostrEvent> observeEvent(String id) => (_watching[id] = Completer<NostrEvent>()).future;

  Future<NostrEvent> dropNextGroupEventFrom(String author) {
    final dropped = Completer<NostrEvent>();
    _dropGroup = (author, dropped);
    return dropped.future;
  }

  Future<void> _handleMessages() async {
    while (await _messages.moveNext()) {
      final message = (_messages.current! as List).cast<Object?>();
      final id = (message[1]! as num).toInt();
      switch (message.first) {
        case 'frame':
          _frame(id, (jsonDecode(message[2]! as String) as List).cast<Object?>());
        case 'signed':
          _signing.remove(id)!.$2.complete(jsonDecode(message[2]! as String));
        case 'closed':
          _subscriptions.removeWhere((key, _) => key.$1 == id);
          _socketAuthors.remove(id);
      }
    }
  }

  void _frame(int socket, List<Object?> frame) {
    switch (frame.first) {
      case 'EVENT':
        final event = NostrEvent.fromJson((frame[1]! as Map).cast<String, Object?>());
        _watching.remove(event.id)?.complete(event);
        if (event.kind == 30443) _socketAuthors[socket] = event.pubkey;
        final drop = _dropGroup;
        if (event.kind == 445 && drop != null && _socketAuthors[socket] == drop.$1) {
          _dropGroup = null;
          drop.$2.complete(event);
          return;
        }
        final novel = !_events.containsKey(event.id);
        _events[event.id] = event;
        _send(socket, ['OK', event.id, novel, novel ? '' : 'duplicate: already stored']);
        if (!novel) return;
        for (final entry in _subscriptions.entries) {
          if (_matches(event, entry.value)) _send(entry.key.$1, ['EVENT', entry.key.$2, event.fields]);
        }
      case 'REQ':
        final sub = frame[1]! as String;
        final filter = (frame[2]! as Map).cast<String, Object?>();
        _subscriptions[(socket, sub)] = filter;
        for (final event in _events.values.where((event) => _matches(event, filter))) {
          _send(socket, ['EVENT', sub, event.fields]);
        }
        _send(socket, ['EOSE', sub]);
      case 'CLOSE':
        _subscriptions.remove((socket, frame[1]! as String));
    }
  }

  bool _matches(NostrEvent event, JsonMap filter) => filter.entries.every(
    (entry) => switch (entry.key) {
      'kinds' => (entry.value! as List).contains(event.kind),
      'authors' => (entry.value! as List).contains(event.pubkey),
      'ids' => (entry.value! as List).contains(event.id),
      'since' => event.createdAt >= (entry.value! as int),
      'until' => event.createdAt <= (entry.value! as int),
      '#p' || '#h' => event.tags.any(
        (tag) => tag.length >= 2 && tag.first == entry.key.substring(1) && (entry.value! as List).contains(tag[1]),
      ),
      _ => true,
    },
  );

  void _send(int socket, List<Object?> frame) => _channel.sink.add(['send', socket, jsonEncode(frame)]);

  Future<void> close() async {
    await _messages.cancel();
    await _channel.sink.close();
  }
}

final class _Identity implements HostIdentity {
  _Identity(this._relay, this._actor, this.pubkey);

  final _Relay _relay;
  final String _actor;
  @override
  final String pubkey;

  static Future<_Identity> open(_Relay relay, String actor) async =>
      _Identity(relay, actor, (await relay.sign({'actor': actor, 'operation': 'public'}))! as String);

  @override
  bool get unlocked => true;

  @override
  Future<void> waitUntilUnlocked() async {}

  @override
  Future<List<JsonMap>> sign(List<SignRequest> requests) async => [
    for (final request in requests)
      {
        'request_id': request.fields['request_id'],
        if (request.fields['purpose'] == 'welcome_wrap')
          'wrap': await _relay.sign({'actor': _actor, 'operation': 'wrap', ...request.fields})
        else
          'sig': await _relay.sign({'actor': _actor, 'operation': 'sign', ...request.fields}),
      },
  ];

  @override
  Future<JsonMap?> unwrap(NostrEvent wrap) async {
    final decoded = await _relay.sign({'actor': _actor, 'operation': 'unwrap', 'event': wrap.fields}) as Map;
    return {'wrap_id': wrap.id, ...decoded.cast<String, Object?>()};
  }
}

final class _HeldLock implements ProfileLock {
  const _HeldLock();

  @override
  bool get supported => true;
  @override
  bool get held => true;
  @override
  bool get lost => false;
  @override
  Future<bool> verifyHeld() async => true;
}

final class _BrowserClock implements Clock {
  const _BrowserClock();

  @override
  Instant now() => Instant(DateTime.now().millisecondsSinceEpoch);

  @override
  Cancelable after(Duration delay, void Function() callback) => _Timer(Timer(delay, callback));
}

final class _Timer implements Cancelable {
  const _Timer(this._timer);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}
