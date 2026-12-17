@TestOn('chrome')
library;

import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart' show Instant;
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_mdk_web/ilchon_mdk_web.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';

import 'support/event.dart';

void main() {
  late VirtualClock clock;
  late WebRelayPool pool;
  late StreamChannel<Object?> harness;
  late StreamIterator<Object?> replies;
  late List<RelaySignal> signals;
  late String relay;

  Future<List<Object?>> next(String type) async {
    while (await replies.moveNext()) {
      final message = replies.current! as List<Object?>;
      if (message.first == type) return message;
    }
    throw StateError('No harness message of type $type');
  }

  Future<(int, List<Object?>)> request(String name) async {
    final message = await next('frame');
    final frame = message[2]! as List<Object?>;
    expect(frame.first, name);
    return ((message[1]! as num).toInt(), frame);
  }

  Future<int> open() async {
    final opened = pool.signals.where((s) => s is RelayOpened).first;
    await pool.connect({relay});
    final message = await next('open');
    expect((await opened).relay, relay);
    return (message[1]! as num).toInt();
  }

  Future<int> publish() async {
    expect(pool.publish(relay, event), isTrue);
    final (socket, frame) = await request('EVENT');
    expect(frame[1], eventJson);
    return socket;
  }

  void send(int socket, List<Object?> frame) => harness.sink.add(['send', socket, frame]);

  setUp(() async {
    clock = VirtualClock(Instant(0));
    pool = WebRelayPool(
      nowMs: () => clock.now().epochMs,
      schedule: (delay, callback) => clock.after(delay, callback).cancel,
      random: () => 0,
    );
    signals = [];
    final signalsSubscription = pool.signals.listen(signals.add);
    addTearDown(signalsSubscription.cancel);
    addTearDown(pool.close);
    harness = spawnHybridUri('support/relay_harness.dart');
    replies = StreamIterator(harness.stream);
    addTearDown(harness.sink.close);
    addTearDown(replies.cancel);
    expect(await replies.moveNext(), isTrue);
    relay = replies.current! as String;
  });

  test('RF-03 open socket without a reply still reports that EVENT was sent', () async {
    await open();
    await publish();
    await clock.advance(const Duration(seconds: 12));
    expect(signals.whereType<RelayOk>(), isEmpty);
    expect(pool.isOpen(relay), isTrue);
  });

  test('RF-05 delayed OK arrives while the socket remains open', () async {
    await open();
    final socket = await publish();
    final ok = pool.signals.whereType<RelayOk>().first;
    await clock.advance(const Duration(milliseconds: 1500));
    expect(signals.whereType<RelayOk>(), isEmpty);
    send(socket, ['OK', event.id, true, 'saved']);
    expect((await ok).accepted, isTrue);
    expect(pool.isOpen(relay), isTrue);
  });

  for (final (number, prefix, retryMs, result) in [
    ('06', 'blocked', null, {'result': 'rejected', 'prefix': 'blocked'}),
    ('07', 'rate-limited', 2000, {'result': 'rejected', 'prefix': 'rate_limited'}),
    ('08', 'auth-required', null, {'result': 'rejected', 'prefix': 'auth_required'}),
    ('09', 'duplicate', null, {'result': 'accepted_duplicate'}),
  ]) {
    test('RF-$number publish ack forwards the $prefix policy input without text', () async {
      await open();
      final socket = await publish();
      final ok = pool.signals.whereType<RelayOk>().first;
      send(socket, ['OK', event.id, false, '$prefix: free-form detail', ?retryMs]);
      final reply = await ok;
      expect(reply.eventId, event.id);
      expect(reply.message, '$prefix:');
      expect(reply.retryAfterMs, retryMs);
      expect(RelayPolicy.outcome(reply.accepted, reply.message), result);
    });
  }

  test('RF-13 disconnect after write gives a signal and reconnect accepts a host retry', () async {
    await open();
    final socket = await publish();
    final disconnected = pool.signals.whereType<RelayDisconnected>().first;
    harness.sink.add(['drop', socket]);
    expect((await disconnected).relay, relay);
    expect(pool.isOpen(relay), isFalse);
    expect(pool.publish(relay, event), isFalse);
    expect(signals.whereType<RelayOk>(), isEmpty);
    final opened = pool.signals.whereType<RelayOpened>().first;
    await clock.advance(const Duration(milliseconds: 499));
    expect(pool.isOpen(relay), isFalse);
    await clock.advance(const Duration(milliseconds: 1));
    expect((await opened).relay, relay);
    final other = await publish();
    expect(other, isNot(socket));
    final ok = pool.signals.whereType<RelayOk>().first;
    send(other, ['OK', event.id, true, '']);
    expect((await ok).accepted, isTrue);
  });

  test('network recovery interrupts only a pending reconnect and never opens a second socket', () async {
    final socket = await open();
    pool.wakeDisconnectedRelays();
    expect(await publish(), socket);

    final disconnected = pool.signals.whereType<RelayDisconnected>().first;
    harness.sink.add(['drop', socket]);
    await disconnected;
    final reopened = pool.signals.whereType<RelayOpened>().first;
    pool.wakeDisconnectedRelays();
    pool.wakeDisconnectedRelays();
    expect((await reopened).relay, relay);
    expect(clock.now().epochMs, 0);
    final replacement = await publish();
    expect(replacement, isNot(socket));
    await clock.advance(const Duration(milliseconds: 500));
    expect(await publish(), replacement);
    expect(signals.whereType<RelayOpened>(), hasLength(2));

    await pool.close();
    pool.wakeDisconnectedRelays();
    await clock.advance(const Duration(seconds: 1));
    expect(pool.isOpen(relay), isFalse);
    expect(signals.whereType<RelayOpened>(), hasLength(2));
  });

  test('RF-14 CLOSED exposes rate-limited and another relay completes the read', () async {
    await open();
    pool.subscribe(relay, 'group', const {
      'kinds': [445],
    });
    final (socket, req) = await request('REQ');
    expect(req[2], {
      'kinds': [445],
    });
    final closed = pool.signals.whereType<RelayClosed>().first;
    send(socket, ['CLOSED', req[1], 'rate-limited: private note']);
    expect((await closed).prefix, 'rate-limited');

    final alt = '$relay/other';
    final read = pool.query(
      [relay, alt],
      const {
        'kinds': [445],
      },
      timeout: const Duration(seconds: 15),
    );
    final first = await request('REQ');
    final second = await request('REQ');
    final ((_, primary), (otherSocket, other)) = first.$1 == socket ? (first, second) : (second, first);
    expect(otherSocket, isNot(socket));
    send(socket, ['CLOSED', primary[1], 'rate-limited: private note']);
    send(otherSocket, ['EVENT', other[1], eventJson]);
    send(otherSocket, ['EOSE', other[1]]);
    final received = await read;
    expect(received.completed, isTrue);
    expect(received.events.map((value) => value.id), [event.id]);
    expect(signals.whereType<RelayReceived>(), isEmpty);
    final (closedSocket, close) = await request('CLOSE');
    expect((closedSocket, close[1]), (otherSocket, other[1]));
  });

  test('a relay in reconnect backoff does not delay a completed directory read', () async {
    final primary = await open();
    final alt = '$relay/other';
    final altOpened = pool.signals.where((signal) => signal is RelayOpened && signal.relay == alt).first;
    await pool.connect({alt});
    final altSocket = (await next('open'))[1]! as int;
    await altOpened;

    final disconnected = pool.signals.whereType<RelayDisconnected>().first;
    harness.sink.add(['drop', primary]);
    await disconnected;
    const filter = {
      'kinds': [10002, 10050],
    };
    final directory = {...eventJson, 'kind': 10002};
    final read = pool.query([relay, alt], filter, timeout: const Duration(seconds: 15));
    RelayRead? result;
    unawaited(
      read.then<void>((value) {
        result = value;
      }),
    );
    final (socket, req) = await request('REQ');
    expect(socket, altSocket);
    expect(req[2], filter);
    send(socket, ['EVENT', req[1], directory]);
    send(socket, ['EOSE', req[1]]);
    await request('CLOSE');
    await clock.pump();
    expect(result?.completed, isTrue);
    expect(clock.now().epochMs, 0);
    expect(result?.events.map((value) => value.id), [event.id]);

    final reopened = pool.signals.where((signal) => signal is RelayOpened && signal.relay == relay).first;
    await clock.advance(const Duration(milliseconds: 500));
    await reopened;
    final recovered = (await next('open'))[1]! as int;
    final nextRead = pool.query([relay, alt], filter, timeout: const Duration(seconds: 15));
    final requests = [await request('REQ'), await request('REQ')];
    expect(requests.map((request) => request.$1), unorderedEquals([recovered, altSocket]));
    for (final (socket, req) in requests) {
      send(socket, [
        'EVENT',
        req[1],
        if (socket == recovered) {...directory, 'id': 'b' * 64, 'kind': 10050} else directory,
      ]);
      send(socket, ['EOSE', req[1]]);
    }
    expect((await nextRead).events.map((value) => value.id), unorderedEquals([event.id, 'b' * 64]));
  });

  test('a verified exact match closes other reads without waiting for their EOSE', () async {
    final primary = await open();
    final alternate = '$relay/other';
    final future = pool.hasVerified(
      [relay, alternate],
      {
        'ids': [event.id],
      },
      verify: (sample) async => sample.id == event.id,
      timeout: const Duration(seconds: 15),
    );
    final left = await request('REQ');
    final right = await request('REQ');
    final verifiedQuery = left.$1 == primary ? left : right;
    final other = verifiedQuery.$1 == left.$1 ? right : left;

    send(primary, ['EVENT', verifiedQuery.$2[1], eventJson]);
    send(primary, ['EOSE', verifiedQuery.$2[1]]);
    expect(await future, isTrue);
    expect(clock.now().epochMs, 0);
    final closed = [await request('CLOSE'), await request('CLOSE')];
    expect(
      closed.map((request) => (request.$1, request.$2[1])),
      unorderedEquals([(primary, verifiedQuery.$2[1]), (other.$1, other.$2[1])]),
    );
    expect(pool.isOpen(relay), isTrue);
  });

  test('an exact read proves absence only when every relay reaches EOSE', () async {
    final primary = await open();
    final alternate = '$relay/other';
    Future<bool?> query({required bool complete}) async {
      final result = pool.hasVerified(
        [relay, alternate],
        {
          'ids': [event.id],
        },
        verify: (sample) async => sample.id == event.id,
        timeout: const Duration(seconds: 15),
      );
      final queries = [await request('REQ'), await request('REQ')];
      for (final (socket, req) in queries) {
        if (socket == primary || complete) {
          send(socket, ['EOSE', req[1]]);
        } else {
          send(socket, ['CLOSED', req[1], 'rate-limited: retry later']);
        }
      }
      final value = await result;
      await request('CLOSE');
      if (complete) await request('CLOSE');
      return value;
    }

    expect(await query(complete: false), isNull);
    expect(await query(complete: true), isFalse);
  });

  test('RF-16 no reconnect during 60 seconds of idle connection', () async {
    final socket = await open();
    await clock.advance(const Duration(seconds: 60));
    expect(signals.whereType<RelayDisconnected>(), isEmpty);
    expect(signals.whereType<RelayOpened>(), hasLength(1));
    expect(await publish(), socket);
  });

  test('RF-17 keeps the socket at the 12-second host deadline and reopens after silence', () async {
    final socket = await open();
    await publish();
    await clock.advance(const Duration(milliseconds: 11999));
    expect(signals.whereType<RelayDisconnected>(), isEmpty);
    await clock.advance(const Duration(milliseconds: 1));
    expect(signals.whereType<RelayOk>(), isEmpty);
    expect(pool.isOpen(relay), isTrue);
    await clock.advance(const Duration(seconds: 3));
    expect(pool.isOpen(relay), isTrue);
    final disconnected = pool.signals.whereType<RelayDisconnected>().first;
    await clock.advance(const Duration(seconds: 3));
    await disconnected;
    expect(pool.isOpen(relay), isFalse);
    final opened = pool.signals.whereType<RelayOpened>().first;
    await clock.advance(const Duration(milliseconds: 500));
    await opened;
    expect(await publish(), isNot(socket));
  });

  test('bounded kind 445 query sends CLOSE through the same socket without authentication', () async {
    final socket = await open();
    final read = pool.query(
      [relay],
      {
        'kinds': [445],
        'ids': [event.id],
      },
      timeout: const Duration(seconds: 5),
    );
    final (readSocket, req) = await request('REQ');
    expect(readSocket, socket);
    send(socket, ['AUTH', 'challenge']);
    send(socket, [
      'EVENT',
      req[1],
      {...eventJson, 'sig': 'bad'},
    ]);
    send(socket, ['EVENT', req[1], eventJson]);
    send(socket, ['EOSE', req[1]]);
    expect((await request('CLOSE')).$2, ['CLOSE', req[1]]);
    final received = await read;
    expect(received.completed, isTrue);
    expect(received.events.map((value) => value.id), [event.id]);
  });

  test('timed-out reads close a temporary subscription and release the socket', () async {
    final read = pool.query(
      [relay],
      const {
        'kinds': [445],
      },
      timeout: const Duration(seconds: 4),
    );
    final (socket, req) = await request('REQ');
    await clock.advance(const Duration(seconds: 4));
    expect((await read).completed, isFalse);
    final (closedSocket, close) = await request('CLOSE');
    expect(closedSocket, socket);
    expect(close, ['CLOSE', req[1]]);
    expect((await next('closed'))[1], socket);
    expect(pool.isOpen(relay), isFalse);
  });

  test('connect shares sockets, unsubscribes live REQs, and can reopen after close', () async {
    final socket = await open();
    await pool.connect({relay});
    pool.subscribe(relay, 'group', const {
      'kinds': [445],
    });
    final (subSocket, req) = await request('REQ');
    expect(subSocket, socket);
    final received = pool.signals.whereType<RelayReceived>().first;
    send(socket, ['EVENT', req[1], eventJson]);
    final delivery = await received;
    expect(delivery.event.id, event.id);
    expect(delivery.subscription, 'group');
    final eose = pool.signals.whereType<RelayEose>().first;
    send(socket, ['EOSE', req[1]]);
    expect((await eose).subscription, 'group');
    pool.unsubscribe(relay, 'group');
    final (closedSocket, close) = await request('CLOSE');
    expect(closedSocket, socket);
    expect(close, ['CLOSE', req[1]]);
    await pool.close();
    expect(pool.isOpen(relay), isFalse);
    expect(await open(), isNot(socket));
  });

  test('multi-relay query completes after grace window when one relay stalls with or without events', () async {
    final fastRelay = relay;
    final silentRelay = '$relay/silent';
    await open();

    // Event present -> completes after 2s grace instead of waiting full 15s timeout.
    final withEventFuture = pool.query(
      [fastRelay, silentRelay],
      const {
        'kinds': [10002],
      },
      timeout: const Duration(seconds: 15),
    );
    final req1A = await request('REQ');
    await request('REQ');
    final fastSocket1 = req1A.$1;
    final sub1Fast = req1A.$2[1];
    send(fastSocket1, ['EVENT', sub1Fast, eventJson]);
    send(fastSocket1, ['EOSE', sub1Fast]);
    await clock.advance(const Duration(seconds: 1));
    var settled = false;
    unawaited(withEventFuture.whenComplete(() => settled = true));
    await pumpEventQueue();
    expect(settled, isFalse);
    await clock.advance(const Duration(seconds: 1));
    final withEvent = await withEventFuture;
    expect(withEvent.completed, isTrue);
    expect(withEvent.events.map((e) => e.id), [event.id]);

    // Empty EOSE -> completes after 4s grace.
    final emptyFuture = pool.query(
      [fastRelay, '$relay/silent2'],
      const {
        'kinds': [10050],
      },
      timeout: const Duration(seconds: 15),
    );
    final req2A = await request('REQ');
    await request('REQ');
    send(req2A.$1, ['EOSE', req2A.$2[1]]);
    await clock.advance(const Duration(seconds: 3));
    var emptySettled = false;
    unawaited(emptyFuture.whenComplete(() => emptySettled = true));
    await pumpEventQueue();
    expect(emptySettled, isFalse);
    await clock.advance(const Duration(seconds: 1));
    final emptyResult = await emptyFuture;
    expect(emptyResult.completed, isTrue);
    expect(emptyResult.events, isEmpty);
  });
}

extension on Stream<RelaySignal> {
  Stream<T> whereType<T extends RelaySignal>() => where((s) => s is T).cast<T>();
}
