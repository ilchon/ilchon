@Tags(['web', 'zone-pending-vec-lnaddress'])
library;

import 'dart:convert';

import 'package:ilchon_core/src/application/codecs/lnurl_codec.dart';
import 'package:ilchon_core/src/domain/lnaddress/lnaddress.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:test/test.dart';

const _address = 'alice@example.com';
const _firstUrl = 'https://example.com/.well-known/lnurlp/alice';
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

LnurlJudgement _judge(String first, {String? second}) => judgeLnurl(_address, _sats, first, second, _now);

void _expectRefusedCallback(String query) {
  final judged = _judge(_payRequest(callback: 'https://pay.example.net/cb$query'));
  expect(judged.requests, [_firstUrl], reason: query);
  expect(judged.failure?.code, LnurlFailureCode.refused, reason: query);
}

void main() {
  test('LN-NEW-1', () {
    for (final address in ['x@xn--p1ai.example', 'x@xn--a.example']) {
      expect(parseLnAddress(address), address);
      final judged = judgeLnurl(address, _sats, null, null, _now);
      expect(judged.failure?.code, LnurlFailureCode.unreachable, reason: address);
    }
  });

  test('LN-NEW-2', () {
    _expectRefusedCallback('?k=a+b');
  });

  test('LN-NEW-3', () {
    // An invoice for 30,000 sats whose description hash is over the metadata with U+FFFD for the surrogate.
    const invoice =
        'lnbc300u1p45n5sqpp5qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurshp5cjrzzl5sycs020hlh6g7wpdcck'
        '5zvfvsw46w3xdjpl39qj7nn75sqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq'
        'qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqm548sv';
    final judged = _judge(
      _payRequest(metadata: '[["text/plain","${String.fromCharCode(0xd800)}"]]'),
      second: jsonEncode({'pr': invoice}),
    );
    expect(judged.failure, isNull);
    expect(judged.invoice, invoice);
  });

  test('LN-NEW-4', () {
    for (final (query, asked) in [
      ('?amount=1&k=v', '?amount=30000000&k=v'),
      ('?k=v&amount=1&amount=2', '?k=v&amount=30000000'),
    ]) {
      final judged = _judge(_payRequest(callback: 'https://pay.example.net/cb$query'));
      expect(judged.requests, [_firstUrl, 'https://pay.example.net/cb$asked'], reason: query);
    }
    for (final query in ['?k=a=b', '?k', '?a=1&&b=2']) {
      _expectRefusedCallback(query);
    }
  });
}
