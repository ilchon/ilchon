import 'dart:async';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/session_messaging.dart';
import 'package:test/test.dart';

const _room = RoomId('room');
const _peer = PeerId('peer');
const _key = OutboxKey('offer:1');

const _inbound = <String, Object?>{
  'type': 'inbox',
  'id': 'delivery-key',
  'message_id': 'saved-event',
  'group': 'room',
  'sender': 'peer',
  'content': '{}',
  'created_at': 42,
  'seq': 9,
};

void main() {
  late _Port port;
  late VirtualClock clock;
  late SessionMessaging network;

  setUp(() {
    port = _Port();
    clock = VirtualClock(const Instant(0));
    network = SessionMessaging(port, clock);
    addTearDown(port.close);
  });

  test('starts only with the profile lock and passes both sets of startup recalls', () async {
    expect(await network.start(lockHeld: false), const Err<void, NetFailure>(NetFailure.profileOpenElsewhere));
    expect(port.calls, isEmpty);

    expect(
      await network.start(lockHeld: true, recallBeforePublish: {_peer}, recallRoomsBeforePublish: {_room}),
      const Ok<void, NetFailure>(null),
    );
    expect(port.calls.single.method, 'start');
    expect(port.calls.single.input, {
      'recall_peers': ['peer'],
      'recall_rooms': ['room'],
    });
    await network.stop();
  });

  test('opening an older image preserves retryable cleanup failures', () async {
    for (final (reason, expected) in [
      ('storage_unavailable', NetFailure.storageUnavailable),
      ('storage', NetFailure.storageUnavailable),
      ('persist', NetFailure.storageUnavailable),
      ('host_call', NetFailure.storageUnavailable),
      ('clock', NetFailure.storageUnavailable),
      ('storage_full', NetFailure.storageFull),
      ('storage_format', NetFailure.storageFormat),
      ('storage_corrupt', NetFailure.storageCorrupt),
      ('unrecognized', NetFailure.storageCorrupt),
      (null, NetFailure.storageCorrupt),
    ]) {
      port.handlers['start'] = (_) => throw SessionMessagingFailure.open(reason);
      expect(await network.start(lockHeld: true), Err<void, NetFailure>(expected));
    }
  });

  test('reports unavailable startup outbox reads as failures', () async {
    port.handlers['pending'] = (_) => throw const SessionMessagingFailure(NetFailure.storageUnavailable);
    await expectLater(
      network.pendingOutbox(_room),
      throwsA(isA<SessionMessagingFailure>().having((e) => e.failure, 'failure', NetFailure.storageUnavailable)),
    );

    port.handlers['pending'] = (_) => ['offer:1'];
    expect(await network.pendingOutbox(_room), {_key});
  });

  test('preserves the core handoff and reads its durable receipt', () async {
    port.handlers['send'] = (_) => {'receipt': 'receipt'};
    port.handlers['lookup'] = (_) => 'receipt';
    await network.start(lockHeld: true);

    final receipt = await network.send(
      _room,
      PeerPayload(Uint8List.fromList([123, 125])),
      _key,
      kind: 450,
      tags: [
        ['seq', '19'],
        ['scope', 'trade'],
      ],
      createdAtS: 100,
    );

    expect(receipt, const Ok<SendReceipt, NetFailure>(SendReceipt('receipt')));
    expect(port.calls.last.method, 'send');
    expect(port.calls.last.input, {
      'group': 'room',
      'key': 'offer:1',
      'text': '{}',
      'kind': 450,
      'tags': [
        ['seq', '19'],
        ['scope', 'trade'],
      ],
      'created_at': 100,
    });
    expect(await network.lookupReceipt(_key), const SendReceipt('receipt'));

    port.handlers['send'] = (_) => throw const SessionMessagingFailure(NetFailure.roomUnreadable);
    expect(
      await network.send(_room, PeerPayload(Uint8List(0)), _key, kind: 450, tags: [], createdAtS: 100),
      const Err<SendReceipt, NetFailure>(NetFailure.roomUnreadable),
    );
    await network.stop();
  });

  test('exposes committed startup state and suppresses a duplicate durable send signal', () async {
    final opened = NetworkStatus(myOpen: 2, roomOpen: {_room: 1});
    final seenStatus = expectLater(
      network.statusChanges,
      emitsInOrder([opened, NetworkStatus(myOpen: 0, roomOpen: {})]),
    );
    final seenRoom = expectLater(network.healthChanges, emitsInOrder([_room, _room]));
    final updates = <SendUpdate>[];
    final sendSub = network.sendUpdates.listen(updates.add);
    addTearDown(sendSub.cancel);

    port.handlers['start'] = (_) {
      port.emit({
        'type': 'status',
        'my_open': 2,
        'room_open': {'room': 1},
      });
      port.emit({
        'type': 'groups',
        'groups': [
          {'id': 'room', 'peer': 'peer', 'health': 'unreadable', 'joined': false},
        ],
      });
      port.emit({'type': 'my_invite_ref', 'ref': 'ref'});
      const send = {'type': 'send', 'id': 'delivery', 'receipt': 'receipt', 'state': 'published', 'key': 'outbox-key'};
      port.emit(send);
      port.emit(send);
      return null;
    };
    await network.start(lockHeld: true);

    expect(network.status, opened);
    expect(network.myInviteRef, const InviteRef('ref'));
    expect(network.health(_room), RoomHealth.unreadable);
    expect(network.peerJoined(_room), isFalse);
    expect(await network.rooms(), [const RoomEntry(id: _room, peer: null)]);
    expect(updates, [
      const SendUpdate(r: SendReceipt('receipt'), s: SendState.published, key: OutboxKey('outbox-key')),
    ]);

    await network.stop();
    await seenStatus;
    await seenRoom;
  });

  test('distinguishes stalled publication from stalled history', () async {
    await network.start(lockHeld: true);
    for (final publication in [true, false]) {
      final changed = network.healthChanges.first;
      port.emit({
        'type': 'groups',
        'groups': [
          {
            'id': 'room',
            'peer': 'peer',
            'health': 'stuck',
            'publication_stuck': publication,
            'publication_stuck_at_ms': publication ? 601000 : null,
            'joined': true,
          },
        ],
      });
      expect(await changed, _room);
      expect(network.health(_room), publication ? RoomHealth.publicationStuck : RoomHealth.stuck);
    }
    await network.stop();
  });

  test('acknowledges a replayed inbox event only after the consumer succeeds', () async {
    final acked = Completer<Object?>();
    port.handlers['ack'] = (input) => acked.complete(input['id']);
    await network.start(lockHeld: true);
    port.emit(_inbound);

    final first = Completer<void>();
    final attempted = Completer<InboundMessage>();
    network.attachInbox((message) {
      attempted.complete(message);
      return first.future;
    });
    final message = await attempted.future;
    expect(
      message,
      const InboundMessage(room: _room, sender: _peer, content: '{}', claimedAtS: 42, messageId: 'saved-event', seq: 9),
    );
    expect(acked.isCompleted, isFalse);
    first.completeError(StateError('temporary consumer failure'));
    await clock.pump();
    expect(acked.isCompleted, isFalse);

    await network.stop();
    port.handlers['start'] = (_) {
      port.emit(_inbound);
      port.emit(_inbound);
      return null;
    };
    await network.start(lockHeld: true);
    final received = <InboundMessage>[];
    network.attachInbox((message) async => received.add(message));
    expect(await acked.future, 'delivery-key');
    expect(received, [message]);
    await network.stop();
  });

  test('requests transport cancellation while startup is still pending', () async {
    final opening = Completer<Object?>();
    port.handlers['start'] = (_) => opening.future;
    final started = network.start(lockHeld: true);

    final stopped = network.stop();
    expect(port.calls.map((call) => call.method), ['start', 'stop']);
    opening.complete(null);

    await stopped;
    expect(await started, const Err<void, NetFailure>(NetFailure.offline));
    expect(network.status.myOpen, 0);
  });

  test('startup stays blocked after the ten second stop limit', () async {
    final close = Completer<void>();
    final stopEntered = Completer<void>();
    port.handlers['stop'] = (_) {
      stopEntered.complete();
      return close.future;
    };
    await network.start(lockHeld: true);
    final stopped = network.stop();
    await stopEntered.future;

    await clock.advance(const Duration(seconds: 10));
    await stopped;
    expect(await network.start(lockHeld: true), const Err<void, NetFailure>(NetFailure.reloadRequired));
    close.complete();
    expect(port.calls.map((call) => call.method), ['start', 'stop']);
  });
}

final class _Port implements SessionMessagingPort {
  final _events = StreamController<Map<String, Object?>>.broadcast(sync: true);
  final calls = <({String method, Map<String, Object?> input})>[];
  final handlers = <String, FutureOr<Object?> Function(Map<String, Object?>)>{};

  @override
  Future<Object?> call(String method, Map<String, Object?> input) async {
    calls.add((method: method, input: input));
    return handlers[method]?.call(input);
  }

  @override
  Stream<Map<String, Object?>> get events => _events.stream;

  void emit(Map<String, Object?> event) => _events.add(event);

  Future<void> close() => _events.close();
}
