@Tags(['web', 'zone-pending-vec-lnaddress'])
library;

import 'dart:convert';

import 'package:ilchon_core/src/application/codecs/lnurl_codec.dart';
import 'package:ilchon_core/src/domain/lnaddress/lnaddress.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:test/test.dart';

const _address = 'alice@example.com'; // public-ok
const _firstUrl = 'https://example.com/.well-known/lnurlp/alice';
const _secondUrl = 'https://pay.example.net/cb?amount=30000000';
const _now = Instant(1800000000000);
const _sats = 30000;

String _payRequest({String callback = 'https://pay.example.net/cb', String metadata = '[["text/plain","x"]]'}) =>
    jsonEncode({
      'tag': 'payRequest',
      'callback': callback,
      'minSendable': 1000,
      'maxSendable': 100000000000,
      'metadata': metadata,
    });

String _payRequestRaw(String minJson, String maxJson) =>
    '{"tag":"payRequest","callback":"https://pay.example.net/cb",'
    '"minSendable":$minJson,"maxSendable":$maxJson,'
    r'"metadata":"[[\"text/plain\",\"x\"]]"}';

LnurlJudgement _judge(String first, {String? second}) => judgeLnurl(_address, _sats, first, second, _now);

void main() {
  group('parseLnAddress', () {
    test('trims web white space at either end', () {
      for (final (name, ws) in [
        ('U+FEFF', '\uFEFF'),
        ('U+000B', '\u000B'),
        ('U+1680', '\u1680'),
        ('U+2028', '\u2028'),
        ('U+2029', '\u2029'),
        ('U+00A0', '\u00A0'),
        ('U+3000', '\u3000'),
        ('tab', '\t'),
        ('space', ' '),
      ]) {
        expect(parseLnAddress('$ws$_address'), _address, reason: 'leading $name');
        expect(parseLnAddress('$_address$ws'), _address, reason: 'trailing $name');
      }
      for (final (name, ch) in [('U+0085', '\u0085'), ('U+200B', '\u200B')]) {
        expect(parseLnAddress('$ch$_address'), isNull, reason: 'leading $name');
        expect(parseLnAddress('$_address$ch'), isNull, reason: 'trailing $name');
      }
    });

    test('applies rules after NFKC folding', () {
      for (final (label, input, expected) in [
        ('two dot leader', '\u2025@example.com', null), // public-ok
        ('one dot leader', '\u2024@example.com', null), // public-ok
        ('32 fi ligatures', '${'\uFB01' * 32}@example.com', '${'fi' * 32}@example.com'),
        ('33 fi ligatures', '${'\uFB01' * 33}@example.com', null),
        ('kelvin sign', '\u212A@example.com', 'k@example.com'), // public-ok
      ]) {
        expect(parseLnAddress(input), expected, reason: label);
      }
    });

    test('rejects lone surrogate in user', () {
      expect(parseLnAddress('a${String.fromCharCode(0xd800)}@example.com'), isNull);
    });

    test('checks hex-like last label', () {
      for (final (input, expected) in [
        ('x@example.0x', null),
        ('x@example.0x1f', null),
        ('x@example.0x1g', 'x@example.0x1g'),
        ('x@example.00x1', 'x@example.00x1'),
      ]) {
        expect(parseLnAddress(input), expected, reason: input);
      }
    });

    test('enforces length bounds', () {
      final label63 = 'a' * 63;
      final label64 = 'a' * 64;
      final domain253 = '$label63.$label63.$label63.${'a' * 61}';
      final domain254 = '$label63.$label63.$label63.${'a' * 62}';
      for (final (label, input, expected) in [
        ('user 64', '${'a' * 64}@example.com', '${'a' * 64}@example.com'),
        ('user 65', '${'a' * 65}@example.com', null),
        ('label 63', 'a@$label63.com', 'a@$label63.com'),
        ('label 64', 'a@$label64.com', null),
        ('last label 63', 'a@example.$label63', 'a@example.$label63'),
        ('last label 64', 'a@example.$label64', null),
        ('domain 253', 'a@$domain253', 'a@$domain253'),
        ('domain 254', 'a@$domain254', null),
      ]) {
        expect(parseLnAddress(input), expected, reason: label);
      }
    });
  });

  group('judgeLnurl', () {
    test('accepts empty callback query', () {
      final judged = _judge(_payRequest(callback: 'https://pay.example.net/cb?'));
      expect(judged.requests, [_firstUrl, _secondUrl]);
      expect(judged.invoice, isNull);
    });

    test('refuses invalid minSendable and maxSendable', () {
      for (final (label, minJson, maxJson) in [
        ('max 2^53', '1000', '9007199254740992'),
        ('min 2^53', '9007199254740992', '100000000000'),
        ('min -2^63', '-9223372036854775808', '100000000000'),
        ('max -2^63', '1000', '-9223372036854775808'),
        ('min 1.5', '1.5', '100000000000'),
        ('max 1.5', '1000', '1.5'),
        ('min string', '"1000"', '100000000000'),
        ('max string', '1000', '"1000"'),
        ('inverted range', '2000', '1000'),
      ]) {
        final judged = _judge(_payRequestRaw(minJson, maxJson));
        expect(judged.requests, [_firstUrl], reason: label);
        expect(judged.invoice, isNull, reason: label);
        expect(judged.failure?.code, LnurlFailureCode.refused, reason: label);
      }
    });

    test('enforces body and metadata size limits', () {
      final base = _payRequest();
      final bodyAtLimit = '$base${' ' * (64 * 1024 - base.length)}';
      final bodyOverLimit = '$bodyAtLimit ';

      const prefix = '[["text/plain","';
      const suffix = '"]]';
      final pad = 8 * 1024 - prefix.length - suffix.length;
      final metaAtLimit = '$prefix${'a' * pad}$suffix';
      final metaOverLimit = '$prefix${'a' * (pad + 1)}$suffix';

      for (final (label, first) in [
        ('body 64 KiB', bodyAtLimit),
        ('metadata 8 KiB', _payRequest(metadata: metaAtLimit)),
      ]) {
        final judged = _judge(first);
        expect(judged.requests, [_firstUrl, _secondUrl], reason: label);
        expect(judged.invoice, isNull, reason: label);
      }

      for (final (label, first) in [
        ('body 64 KiB + 1', bodyOverLimit),
        ('metadata 8 KiB + 1', _payRequest(metadata: metaOverLimit)),
      ]) {
        final judged = _judge(first);
        expect(judged.requests, [_firstUrl], reason: label);
        expect(judged.invoice, isNull, reason: label);
        expect(judged.failure?.code, LnurlFailureCode.refused, reason: label);
      }
    });

    test('judges malformed or error second answer', () {
      final first = _payRequest();
      for (final (label, second, code) in [
        ('pr missing', '{}', LnurlFailureCode.refused),
        ('pr null', '{"pr":null}', LnurlFailureCode.refused),
        ('pr number', '{"pr":1}', LnurlFailureCode.refused),
        // Empty string is a string pr that fails invoice decoding, so mismatch rather than refused.
        ('pr empty', '{"pr":""}', LnurlFailureCode.mismatch),
        ('error status', '{"status":"ERROR","reason":"x"}', LnurlFailureCode.refused),
      ]) {
        final judged = _judge(first, second: second);
        expect(judged.requests, [_firstUrl, _secondUrl], reason: label);
        expect(judged.invoice, isNull, reason: label);
        expect(judged.failure?.code, code, reason: label);
      }
    });

    test('rejects non-positive sats as out of range', () {
      final first = _payRequest();
      for (final sats in [0, -1]) {
        final judged = judgeLnurl(_address, sats, first, null, _now);
        expect(judged.requests, [_firstUrl], reason: 'sats=$sats');
        expect(judged.invoice, isNull, reason: 'sats=$sats');
        expect(judged.failure?.code, LnurlFailureCode.range, reason: 'sats=$sats');
      }
    });
  });
}
