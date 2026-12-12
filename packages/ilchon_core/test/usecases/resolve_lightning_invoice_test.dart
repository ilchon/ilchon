@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _address = 'alice@pay.test'; // public-ok
const _firstUrl = 'https://pay.test/.well-known/lnurlp/alice';
const _secondUrl = 'https://pay.test/cb?amount=21000000';
const _maxSats = 1000000;

/// Answers as the LNURL judge does: before the first answer it names the first URL and the failure of a
/// missing answer; after a good first answer with an amount it names both URLs.
final class _Judge {
  final List<(int?, String?, String?, Instant)> calls = [];

  LnurlStep call(String address, int? sats, String? first, String? second, Instant now) {
    calls.add((sats, first, second, now));
    const unreachable = LnurlFailure(LnurlFailureCode.unreachable);
    if (address != _address) return const LnurlStep(requests: [], failure: LnurlFailure(LnurlFailureCode.badAddress));
    if (first == null) return const LnurlStep(requests: [_firstUrl], failure: unreachable);
    if (first != 'pay') return const LnurlStep(requests: [_firstUrl], failure: LnurlFailure(LnurlFailureCode.refused));
    if (sats == null) return const LnurlStep(requests: [_firstUrl]);
    if (sats > _maxSats) {
      return const LnurlStep(
        requests: [_firstUrl],
        failure: LnurlFailure(LnurlFailureCode.range, minSats: 1, maxSats: _maxSats),
      );
    }
    if (second == null) return const LnurlStep(requests: [_firstUrl, _secondUrl], failure: unreachable);
    if (second != 'invoice') {
      return const LnurlStep(requests: [_firstUrl, _secondUrl], failure: LnurlFailure(LnurlFailureCode.mismatch));
    }
    return const LnurlStep(requests: [_firstUrl, _secondUrl], invoice: 'lnbc1invoice');
  }
}

final class _Call {
  const _Call(this.url, this.timeout, this.maxBytes, this.omitCredentials, this.refuseRedirect);

  final String url;
  final Duration timeout;
  final int? maxBytes;
  final bool omitCredentials;
  final bool refuseRedirect;
}

final class _Http implements HttpPort {
  final Map<String, HttpResult> answers = {};
  final List<_Call> calls = [];

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) async {
    calls.add(_Call(url.toString(), timeout, maxBytes, omitCredentials, refuseRedirect));
    return answers[url.toString()] ?? _result(status: null);
  }
}

HttpResult _result({int? status = 200, Uint8List? body, bool redirect = false, bool large = false}) =>
    HttpResult(status: status, body: body, redirectRefused: redirect, tooLarge: large, timedOut: false);

HttpResult _ok(String text) => _result(body: utf8.encode(text));

LnurlFailure? _failure(Result<Object?, LnurlFailure> result) => switch (result) {
  Err(:final error) => error,
  Ok() => null,
};

void main() {
  late VirtualClock clock;
  late _Http http;
  late _Judge judge;
  late ResolveLightningInvoiceUseCase lnurl;

  setUp(() {
    clock = VirtualClock(const Instant(1700000000000));
    http = _Http();
    judge = _Judge();
    lnurl = ResolveLightningInvoiceUseCase(http: http, clock: clock, judge: judge.call);
  });

  test('an invoice takes two requests, each without credentials or redirects, 6 s and 64 KiB at most', () async {
    http.answers[_firstUrl] = _ok('pay');
    http.answers[_secondUrl] = _ok('invoice');
    final result = await lnurl.resolveInvoice(address: _address, sats: 21000);
    expect(result, isA<Ok<String, LnurlFailure>>().having((ok) => ok.value, 'value', 'lnbc1invoice'));
    expect(http.calls.map((c) => c.url), [_firstUrl, _secondUrl]);
    for (final call in http.calls) {
      expect(call.timeout, const Duration(seconds: 6));
      expect(call.maxBytes, 65536);
      expect(call.omitCredentials, isTrue);
      expect(call.refuseRedirect, isTrue);
    }
    expect(judge.calls.last, (21000, 'pay', 'invoice', const Instant(1700000000000)));
  });

  test('checking an address takes one request', () async {
    http.answers[_firstUrl] = _ok('pay');
    expect(await lnurl.checkAddress(_address), isA<Ok<void, LnurlFailure>>());
    expect(http.calls.map((c) => c.url), [_firstUrl]);
    expect(judge.calls.map((c) => c.$1), everyElement(isNull));
  });

  test('a text that is no address fails without a request', () async {
    expect(_failure(await lnurl.checkAddress('nope'))?.code, LnurlFailureCode.badAddress);
    expect(_failure(await lnurl.resolveInvoice(address: 'nope', sats: 1))?.code, LnurlFailureCode.badAddress);
    expect(http.calls, isEmpty);
  });

  final firstFailures = {
    'no connection': _result(status: null),
    'an error status': _result(status: 404, body: utf8.encode('pay')),
    'a refused redirect': _result(status: 301, redirect: true),
    'a body too large': _result(body: utf8.encode('pay'), large: true),
    'a body that is not UTF-8': _result(body: Uint8List.fromList([0x70, 0xc3, 0x28])),
  };
  for (final MapEntry(key: name, value: answer) in firstFailures.entries) {
    test('$name on the first request is unreachable', () async {
      http.answers[_firstUrl] = answer;
      expect(_failure(await lnurl.resolveInvoice(address: _address, sats: 21000))?.code, LnurlFailureCode.unreachable);
      expect(_failure(await lnurl.checkAddress(_address))?.code, LnurlFailureCode.unreachable);
      expect(http.calls.map((c) => c.url), [_firstUrl, _firstUrl]);
      expect(judge.calls.where((c) => c.$2 != null), isEmpty);
    });
  }

  test('a first answer that cannot be paid is refused, with no second request', () async {
    http.answers[_firstUrl] = _ok('{"status":"ERROR"}');
    expect(_failure(await lnurl.resolveInvoice(address: _address, sats: 21000))?.code, LnurlFailureCode.refused);
    expect(_failure(await lnurl.checkAddress(_address))?.code, LnurlFailureCode.refused);
    expect(http.calls.map((c) => c.url), [_firstUrl, _firstUrl]);
  });

  test('an amount out of range fails with the range, with no second request', () async {
    http.answers[_firstUrl] = _ok('pay');
    final failure = _failure(await lnurl.resolveInvoice(address: _address, sats: _maxSats + 1));
    expect(failure?.code, LnurlFailureCode.range);
    expect((failure?.minSats, failure?.maxSats), (1, _maxSats));
    expect(http.calls.map((c) => c.url), [_firstUrl]);
  });

  test('a failed second request is unreachable', () async {
    http.answers[_firstUrl] = _ok('pay');
    http.answers[_secondUrl] = _result(status: 500);
    expect(_failure(await lnurl.resolveInvoice(address: _address, sats: 21000))?.code, LnurlFailureCode.unreachable);
    expect(http.calls.map((c) => c.url), [_firstUrl, _secondUrl]);
  });

  test('a second answer with another invoice is a mismatch', () async {
    http.answers[_firstUrl] = _ok('pay');
    http.answers[_secondUrl] = _ok('other');
    expect(_failure(await lnurl.resolveInvoice(address: _address, sats: 21000))?.code, LnurlFailureCode.mismatch);
  });

  test('the judge is asked with the time of each answer', () async {
    http.answers[_firstUrl] = _ok('pay');
    http.answers[_secondUrl] = _ok('invoice');
    await clock.advance(const Duration(seconds: 3));
    await lnurl.resolveInvoice(address: _address, sats: 21000);
    expect(judge.calls.map((c) => c.$4), everyElement(const Instant(1700000003000)));
  });
}
