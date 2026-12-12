@TestOn('vm')
library;

import 'dart:convert';

import 'package:ilchon_core/ilchon_core.dart' show Instant;
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_mdk_web/src/relay_protocol.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import 'support/event.dart';

void main() {
  const relay = 'wss://relay.example';
  RelayFrame? frame(List<Object?> values) => RelayFrame.parse(relay, jsonEncode(values));

  test('reconnect backs off after failures and jitters above the capped base', () {
    expect(RelayPolicy.reconnectDelay(0, 0), 500);
    expect(RelayPolicy.reconnectDelay(1, .5), 1150);
    expect(RelayPolicy.reconnectDelay(3, 0), 4000);
    expect(RelayPolicy.reconnectDelay(100, .5), 11500);
  });

  test('R-SILENCE waits past fifteen seconds and ignores an idle socket', () async {
    final clock = VirtualClock(Instant(0));
    final silence = RelaySilence();
    int now() => clock.now().epochMs;
    await clock.advance(const Duration(minutes: 1));
    expect(silence.shouldReconnect(now()), isFalse);
    silence.sentEvent(event.id, now());
    await clock.advance(const Duration(seconds: 12));
    expect(silence.shouldReconnect(now()), isFalse);
    await clock.advance(const Duration(seconds: 3));
    expect(silence.shouldReconnect(now()), isFalse);
    await clock.advance(const Duration(milliseconds: 1));
    expect(silence.shouldReconnect(now()), isTrue);
  });

  test('R-SILENCE uses relay activity and keeps REQ pending through EVENT until EOSE', () async {
    final clock = VirtualClock(Instant(0));
    final silence = RelaySilence();
    int now() => clock.now().epochMs;
    silence.sentRequest('sub', now());
    await clock.advance(const Duration(seconds: 10));
    silence.received(frame(['EVENT', 'sub', eventJson])!, now());
    await clock.advance(const Duration(seconds: 6));
    expect(silence.shouldReconnect(now()), isFalse);
    await clock.advance(const Duration(seconds: 10));
    expect(silence.shouldReconnect(now()), isTrue);
    silence.received(frame(['EOSE', 'sub'])!, now());
    await clock.advance(const Duration(minutes: 1));
    expect(silence.shouldReconnect(now()), isFalse);
  });

  test('OK retains recognized prefixes and discards response text', () {
    final signal = frame(['OK', event.id, false, 'duplicate: details: private'])!.signal! as RelayOk;
    expect(signal.message, 'duplicate:');
    expect(RelayPolicy.outcome(signal.accepted, signal.message), {'result': 'accepted_duplicate'});
    expect((frame(['OK', event.id, true, 'stored privately'])!.signal! as RelayOk).message, isEmpty);
    expect((frame(['OK', event.id, false, 'private: more'])!.signal! as RelayOk).message, isEmpty);
    expect(frame(['OK', event.id, 'false', 'blocked:']), isNull);
    expect(frame(['OK', 'invalid id', false, 'blocked:']), isNull);
  });

  test('rate-limited OK accepts only a nonnegative integer millisecond parameter', () {
    int? retry(String message, Object? value) =>
        (frame(['OK', event.id, false, message, value])!.signal! as RelayOk).retryAfterMs;
    expect(retry('rate-limited: details', 2000), 2000);
    expect(retry('rate-limited: 2000', null), isNull);
    expect(retry('rate-limited:', '2000'), isNull);
    expect(retry('rate-limited:', 1.5), isNull);
    expect(retry('rate-limited:', -1), isNull);
    expect(retry('blocked:', 2000), isNull);
  });

  test('CLOSED exposes the prefix and NOTICE conveys activity without payload', () {
    final signal = frame(['CLOSED', 'sub', 'rate-limited: private'])!.signal! as RelayClosed;
    expect(signal.subscription, 'sub');
    expect(signal.prefix, 'rate-limited');
    expect((frame(['CLOSED', 'sub', 'private: sensitive'])!.signal! as RelayClosed).prefix, isEmpty);
    expect(frame(['NOTICE', 'private'])!.signal, isNull);
    expect(frame(['NOTICE', 123]), isNull);
    expect(frame(['AUTH', 'challenge']), isNull);
    expect(RelayFrame.parse(relay, '{'), isNull);
  });

  test('healthy NOTICE postpones reconnect while an unanswered EVENT is outstanding', () async {
    final clock = VirtualClock(Instant(0));
    final silence = RelaySilence();
    int now() => clock.now().epochMs;
    silence.sentEvent(event.id, now());
    await clock.advance(const Duration(seconds: 6));
    silence.received(frame(['NOTICE', 'private'])!, now());
    await clock.advance(const Duration(seconds: 10));
    expect(silence.shouldReconnect(now()), isFalse);
    await clock.advance(const Duration(seconds: 6));
    expect(silence.shouldReconnect(now()), isTrue);
  });

  test('EVENT validates id, signature, kind and tags before delivering the event', () {
    final signal = frame(['EVENT', 'sub', eventJson])!.signal! as RelayReceived;
    expect(signal.event.fields, eventJson);
    for (final invalid in <String, Object?>{
      'id': 'short',
      'pubkey': 'g' * 64,
      'sig': 'x' * 128,
      'kind': -1,
      'created_at': '100',
      'tags': [
        ['h', 7],
      ],
      'content': false,
    }.entries) {
      expect(
        frame([
          'EVENT',
          'sub',
          {...eventJson, invalid.key: invalid.value},
        ]),
        isNull,
        reason: invalid.key,
      );
    }
  });
}
