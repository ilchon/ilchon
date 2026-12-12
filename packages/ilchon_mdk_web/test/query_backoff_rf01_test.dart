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
  const filter = {
    'kinds': [10002],
  };
  const timeout = Duration(seconds: 4);
  late VirtualClock clock;
  late WebRelayPool pool;
  late StreamChannel<Object?> harness;
  late StreamIterator<Object?> replies;
  late String base;

  Future<List<Object?>> next(String type) async {
    while (await replies.moveNext()) {
      final message = replies.current! as List<Object?>;
      if (message.first == type) return message;
    }
    throw StateError('No harness message of type $type');
  }

  Future<int> open(String path) async {
    final relay = '$base/$path';
    final opened = pool.signals.firstWhere((signal) => signal is RelayOpened && signal.relay == relay);
    await pool.connect({relay});
    final message = await next('open');
    expect(message[2], '/$path');
    await opened;
    return (message[1]! as num).toInt();
  }

  Future<void> drop(String path, int socket) async {
    final closed = pool.signals.firstWhere((signal) => signal is RelayDisconnected && signal.relay == '$base/$path');
    harness.sink.add(['drop', socket]);
    await closed;
  }

  Future<(int, List<Object?>)> request(String type) async {
    final message = await next('frame');
    final frame = message[2]! as List<Object?>;
    expect(frame.first, type);
    return ((message[1]! as num).toInt(), frame);
  }

  void respond(int socket, Object? subscription, {bool includeEvent = false}) {
    if (includeEvent) {
      harness.sink.add([
        'send',
        socket,
        ['EVENT', subscription, eventJson],
      ]);
    }
    harness.sink.add([
      'send',
      socket,
      ['EOSE', subscription],
    ]);
  }

  setUp(() async {
    clock = VirtualClock(Instant(0));
    pool = WebRelayPool(
      nowMs: () => clock.now().epochMs,
      schedule: (delay, callback) => clock.after(delay, callback).cancel,
      random: () => 0,
    );
    harness = spawnHybridUri('support/relay_harness.dart');
    replies = StreamIterator(harness.stream);
    addTearDown(harness.sink.close);
    addTearDown(replies.cancel);
    addTearDown(pool.close);
    expect(await replies.moveNext(), isTrue);
    base = replies.current! as String;
  });

  test('answered read waits for open, connecting and new targets but omits backoff', () async {
    final down = await open('down');
    final healthy = await open('healthy');
    await drop('down', down);
    final newConnection = pool.connect({'$base/connecting'});
    RelayRead? completed;
    final read = pool.query(
      ['$base/down', '$base/healthy', '$base/connecting', '$base/new', '$base/healthy'],
      filter,
      timeout: timeout,
    );
    unawaited(read.then((result) => completed = result));
    await newConnection;

    final requests = [for (var i = 0; i < 3; i++) await request('REQ')];
    expect(requests.map((request) => request.$1).toSet(), hasLength(3));
    expect(requests.map((request) => request.$1), contains(healthy));
    expect(requests.map((request) => request.$1), isNot(contains(down)));
    expect(requests.map((request) => request.$2[2]), everyElement(filter));
    for (final (socket, frame) in requests.take(2)) {
      respond(socket, frame[1]);
      await request('CLOSE');
    }
    expect(completed, isNull);

    final (lastSocket, lastFrame) = requests.last;
    respond(lastSocket, lastFrame[1], includeEvent: true);
    await request('CLOSE');
    await clock.pump();
    expect(completed?.completed, isTrue, reason: 'the read must finish without advancing the reconnect clock');
    expect(completed?.events.map((value) => value.id), [event.id]);
    expect(clock.now().epochMs, 0);

    final reopened = pool.signals.firstWhere((signal) => signal is RelayOpened && signal.relay == '$base/down');
    await clock.advance(const Duration(milliseconds: 499));
    expect(pool.isOpen('$base/down'), isFalse);
    await clock.advance(const Duration(milliseconds: 1));
    await reopened;
    expect(pool.publish('$base/down', event), isTrue);
    final (replacement, frame) = await request('EVENT');
    expect(replacement, isNot(down));
    expect(frame[1], eventJson);
  });

  test('all selected targets still await reconnect when only an unrelated socket is open', () async {
    await open('unrelated');
    final first = await open('first');
    final second = await open('second');
    await drop('first', first);
    await drop('second', second);
    var completed = false;
    final read = pool.query(['$base/first', '$base/second'], filter, timeout: timeout);
    unawaited(read.then((_) => completed = true));
    await clock.advance(const Duration(milliseconds: 499));
    expect(completed, isFalse);
    expect(pool.isOpen('$base/first'), isFalse);
    expect(pool.isOpen('$base/second'), isFalse);
    await clock.advance(const Duration(milliseconds: 1));
    final requests = [await request('REQ'), await request('REQ')];
    expect(requests.map((request) => request.$1).toSet(), hasLength(2));
    for (final (socket, frame) in requests) {
      respond(socket, frame[1], includeEvent: true);
    }
    final received = await read;
    expect(received.completed, isTrue);
    expect(received.events.map((value) => value.id), [event.id]);
  });
}
