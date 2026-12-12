@Tags(['web', 'zone-pending-vec-rates'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart' show HttpPort, HttpResult;
import 'package:ilchon_core/src/application/codecs/rates_codec.dart';
import 'package:ilchon_core/src/domain/shared/currency.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:test/test.dart';

const _upbitUrl = 'https://api.upbit.com/v1/ticker?markets=KRW-BTC';
const _bithumbUrl = 'https://api.bithumb.com/public/ticker/BTC_KRW';
const _binanceUrl = 'https://data-api.binance.vision/api/v3/ticker/price?symbol=BTCUSDT';
const _krakenUrl = 'https://api.kraken.com/0/public/Ticker?pair=XBTUSD';
const _kraken = '{"result":{"XXBTZUSD":{"c":["65001.75","1"]}}}';
const _coinbaseUrl = 'https://api.coinbase.com/v2/prices/BTC-USD/spot';

const _upbit = '[{"trade_price":95000000}]';
const _bithumb = '{"data":{"closing_price":"96000000"}}';
const _binance = '{"symbol":"BTCUSDT","price":"65000.25000000"}';
const _coinbase = '{"data":{"amount":"65000.5"}}';

const _start = 1700000000000;

Instant _after(int ms) => Instant(_start + ms);

typedef _HttpCall = ({String url, Duration timeout, bool omitCredentials, bool refuseRedirect});

final class _RecordingHttp implements HttpPort {
  _RecordingHttp(this.bodies);

  final Map<String, String> bodies;
  final calls = <_HttpCall>[];

  List<String> get urls => [for (final call in calls) call.url];

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) async {
    calls.add((
      url: url.toString(),
      timeout: timeout,
      omitCredentials: omitCredentials,
      refuseRedirect: refuseRedirect,
    ));
    final body = bodies[url.toString()];
    return HttpResult(
      status: body == null ? null : 200,
      body: body == null ? null : Uint8List.fromList(utf8.encode(body)),
      redirectRefused: false,
      tooLarge: false,
      timedOut: false,
    );
  }
}

Future<ExchangeRateBook> _refresh(ExchangeRateBook book, Instant now, HttpPort http) async {
  final (started, first) = book.refresh(now);
  var current = started;
  final pending = [...first];
  for (var i = 0; i < pending.length; i++) {
    final request = pending[i];
    final response = await http.get(
      Uri.parse(request.url),
      timeout: request.timeout,
      maxBytes: null,
      omitCredentials: request.omitCredentials,
      refuseRedirect: request.refuseRedirect,
    );
    final bytes = response.body;
    final (next, retry) = current.answered(request, bytes == null ? null : utf8.decode(bytes), now);
    current = next;
    if (retry != null) pending.add(retry);
  }
  return current;
}

void main() {
  test('RT-NEW-1 keeps a failed currency cached only through 10 minutes since its last success', () async {
    final both = await _refresh(
      const ExchangeRateBook.empty(),
      _after(0),
      _RecordingHttp({_upbitUrl: _upbit, _binanceUrl: _binance}),
    );
    final book = await _refresh(both, _after(60000), _RecordingHttp({_binanceUrl: _binance}));

    expect(book.pricesAt(_after(600000)), {Currency.krw: 95000000, Currency.usd: 65000.25});
    expect(book.pricesAt(_after(600001)), {Currency.usd: 65000.25});
  });

  group('RT-NEW-2 queries both currencies and falls back only for the failing currency', () {
    const scenarios = {
      'both first sources answer': (
        {_upbitUrl: _upbit, _binanceUrl: _binance},
        [_upbitUrl, _binanceUrl],
        {Currency.krw: 95000000, Currency.usd: 65000.25},
      ),
      'only Upbit fails': (
        {_bithumbUrl: _bithumb, _binanceUrl: _binance},
        [_upbitUrl, _binanceUrl, _bithumbUrl],
        {Currency.krw: 96000000, Currency.usd: 65000.25},
      ),
      'only Binance returns an invalid quote': (
        {_upbitUrl: _upbit, _binanceUrl: '{"price":"1e3"}', _coinbaseUrl: _coinbase},
        [_upbitUrl, _binanceUrl, _coinbaseUrl],
        {Currency.krw: 95000000, Currency.usd: 65000.5},
      ),
      'Binance and Coinbase fail before Kraken answers': (
        {_upbitUrl: _upbit, _krakenUrl: _kraken},
        [_upbitUrl, _binanceUrl, _coinbaseUrl, _krakenUrl],
        {Currency.krw: 95000000, Currency.usd: 65001.75},
      ),
      'invalid Binance and Coinbase quotes fall back to Kraken': (
        {_upbitUrl: _upbit, _binanceUrl: '{"price":0}', _coinbaseUrl: '{"data":{"amount":"NaN"}}', _krakenUrl: _kraken},
        [_upbitUrl, _binanceUrl, _coinbaseUrl, _krakenUrl],
        {Currency.krw: 95000000, Currency.usd: 65001.75},
      ),
      'all USD sources fail': (
        {_upbitUrl: _upbit},
        [_upbitUrl, _binanceUrl, _coinbaseUrl, _krakenUrl],
        {Currency.krw: 95000000},
      ),
      'both first sources fail': (
        {_bithumbUrl: _bithumb, _coinbaseUrl: _coinbase},
        [_upbitUrl, _binanceUrl, _bithumbUrl, _coinbaseUrl],
        {Currency.krw: 96000000, Currency.usd: 65000.5},
      ),
    };
    for (final entry in scenarios.entries) {
      test(entry.key, () async {
        final (bodies, urls, prices) = entry.value;
        final http = _RecordingHttp(bodies);
        final book = await _refresh(const ExchangeRateBook.empty(), _after(0), http);

        expect(http.urls, urls);
        expect(book.pricesAt(_after(0)), prices);
      });
    }
  });

  test('RT-NEW-3 uses fixed URLs and a 6000 ms timeout, omits credentials and refuses redirects', () async {
    final first = _RecordingHttp({});
    final later = _RecordingHttp({});
    final failed = await _refresh(const ExchangeRateBook.empty(), _after(0), first);
    await _refresh(failed, _after(3600000), later);

    for (final http in [first, later]) {
      expect(http.urls, [_upbitUrl, _binanceUrl, _bithumbUrl, _coinbaseUrl, _krakenUrl]);
      for (final request in http.calls) {
        expect(request.timeout, const Duration(milliseconds: 6000));
        expect(request.omitCredentials, isTrue);
        expect(request.refuseRedirect, isTrue);
      }
    }
  });

  test('RT-NEW-4 waits 30 seconds after a refresh in which every source fails', () async {
    final first = _RecordingHttp({});
    final early = _RecordingHttp({});
    final again = _RecordingHttp({});
    final failed = await _refresh(const ExchangeRateBook.empty(), _after(0), first);
    final stillWaiting = await _refresh(failed, _after(29999), early);
    await _refresh(stillWaiting, _after(30000), again);

    expect(early.urls, isEmpty);
    expect(again.urls, first.urls);
  });
}
