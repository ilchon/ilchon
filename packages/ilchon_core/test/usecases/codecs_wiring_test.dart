@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _start = 1800000000000;
const _invoice =
    'lnbc300u1p45n5sqpp5qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurshp5cjrzzl5sycs020hlh6g7wpdcck'
    '5zvfvsw46w3xdjpl39qj7nn75sqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq'
    'qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqm548sv';

typedef _RecordedCall = ({Uri url, Duration timeout, int? maxBytes, bool omitCredentials, bool refuseRedirect});

final class _FakeHttp implements HttpPort {
  _FakeHttp(this._responder);

  final HttpResult Function(Uri url) _responder;
  final List<_RecordedCall> calls = [];

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) async {
    calls.add((
      url: url,
      timeout: timeout,
      maxBytes: maxBytes,
      omitCredentials: omitCredentials,
      refuseRedirect: refuseRedirect,
    ));
    return _responder(url);
  }
}

HttpResult _okJson(Object value) => HttpResult(
  status: 200,
  body: Uint8List.fromList(utf8.encode(jsonEncode(value))),
  redirectRefused: false,
  tooLarge: false,
  timedOut: false,
);

void main() {
  test('ExchangeRateSession wires ExchangeRateBook into FetchRatesUseCase via ilchon_core', () async {
    final http = _FakeHttp((url) {
      return switch (url.toString()) {
        'https://api.upbit.com/v1/ticker?markets=KRW-BTC' => const HttpResult(
          status: 503,
          body: null,
          redirectRefused: false,
          tooLarge: false,
          timedOut: false,
        ),
        'https://api.bithumb.com/public/ticker/BTC_KRW' => _okJson({
          'data': {'closing_price': '135000000'},
        }),
        'https://data-api.binance.vision/api/v3/ticker/price?symbol=BTCUSDT' => _okJson({
          'symbol': 'BTCUSDT',
          'price': '92000.25',
        }),
        _ => fail('unexpected URL: $url'),
      };
    });
    final clock = VirtualClock(const Instant(_start));
    final rates = FetchRatesUseCase<ExchangeRateBook, RateRequest>(
      http: http,
      clock: clock,
      session: const ExchangeRateSession(),
      initialState: const ExchangeRateBook.empty(),
    );

    final prices = await rates.refresh();
    expect(prices, {Currency.krw: 135000000.0, Currency.usd: 92000.25});
    expect(http.calls.map((c) => c.url.toString()), [
      'https://api.upbit.com/v1/ticker?markets=KRW-BTC',
      'https://data-api.binance.vision/api/v3/ticker/price?symbol=BTCUSDT',
      'https://api.bithumb.com/public/ticker/BTC_KRW',
    ]);
    for (final call in http.calls) {
      expect(call.timeout, const Duration(seconds: 6));
      expect(call.maxBytes, isNull);
      expect(call.omitCredentials, isTrue);
      expect(call.refuseRedirect, isTrue);
    }

    await clock.advance(const Duration(milliseconds: minRefreshGapMs - 1));
    expect(await rates.refresh(), prices);
    expect(http.calls, hasLength(3));

    await clock.advance(const Duration(milliseconds: maxPriceAgeMs));
    expect(rates.currentPrices(), isEmpty);
  });

  test('lnurlCodecStep wires judgeLnurl into ResolveLightningInvoiceUseCase via ilchon_core', () async {
    final http = _FakeHttp((url) {
      return switch (url.toString()) {
        'https://example.com/.well-known/lnurlp/alice' => _okJson({
          'tag': 'payRequest',
          'callback': 'https://pay.example.net/cb',
          'minSendable': 1000,
          'maxSendable': 100000000000,
          'metadata': '[["text/plain","${String.fromCharCode(0xd800)}"]]',
        }),
        'https://pay.example.net/cb?amount=30000000' => _okJson({'pr': _invoice}),
        _ => fail('unexpected URL: $url'),
      };
    });
    final clock = VirtualClock(const Instant(_start));
    final useCase = ResolveLightningInvoiceUseCase(http: http, clock: clock, judge: lnurlCodecStep);

    final check = await useCase.checkAddress('alice@example.com'); // public-ok
    expect(check, const Ok<void, LnurlFailure>(null));
    expect(http.calls, hasLength(1));

    final result = await useCase.resolveInvoice(address: 'alice@example.com', sats: 30000); // public-ok
    expect(result, const Ok<String, LnurlFailure>(_invoice));
    expect(http.calls.map((c) => c.url.toString()), [
      'https://example.com/.well-known/lnurlp/alice',
      'https://example.com/.well-known/lnurlp/alice',
      'https://pay.example.net/cb?amount=30000000',
    ]);
    for (final call in http.calls) {
      expect(call.timeout, const Duration(seconds: 6));
      expect(call.maxBytes, 65536);
      expect(call.omitCredentials, isTrue);
      expect(call.refuseRedirect, isTrue);
    }
  });
}
