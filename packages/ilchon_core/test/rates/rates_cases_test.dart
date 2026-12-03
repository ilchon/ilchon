@Tags(['web', 'zone-pending-vec-rates'])
library;

import 'package:ilchon_core/src/domain/rates/rates.dart';
import 'package:ilchon_core/src/domain/shared/currency.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:test/test.dart';

const _addresses = {
  RateSource.upbit: 'https://api.upbit.com/v1/ticker?markets=KRW-BTC',
  RateSource.bithumb: 'https://api.bithumb.com/public/ticker/BTC_KRW',
  RateSource.coinbase: 'https://api.coinbase.com/v2/prices/BTC-USD/spot',
  RateSource.kraken: 'https://api.kraken.com/0/public/Ticker?pair=XBTUSD',
};

const _upbit = '[{"trade_price":95000000}]';
const _coinbase = '{"data":{"amount":"65000.5"}}';
const _bothAnswer = {RateSource.upbit: _upbit, RateSource.coinbase: _coinbase};
const _allFail = <RateSource, String>{};

const _start = 1700000000000;

Instant _after(int ms) => Instant(_start + ms);

/// One whole refresh at [now]. A source absent from [bodies] fails.
(RateBook, List<RateRequest>) _refresh(RateBook book, Instant now, Map<RateSource, String> bodies) {
  var (current, first) = book.refresh(now);
  final sent = [...first];
  for (var i = 0; i < sent.length; i++) {
    final (next, retry) = current.answered(sent[i], bodies[sent[i].source], now);
    current = next;
    if (retry != null) sent.add(retry);
  }
  return (current, sent);
}

List<String> _urls(List<RateRequest> requests) => [for (final request in requests) request.url];

void main() {
  test('RT-NEW-1', () {
    final (both, _) = _refresh(const RateBook.empty(), _after(0), _bothAnswer);
    final (book, _) = _refresh(both, _after(60000), {RateSource.coinbase: _coinbase});

    expect(book.pricesAt(_after(600000)), {Currency.krw: 95000000, Currency.usd: 65000.5});
    expect(book.pricesAt(_after(600001)), {Currency.usd: 65000.5});
  });

  test('RT-NEW-2', () {
    for (final bodies in [_bothAnswer, _allFail]) {
      final sentByOfferCurrency = <Currency, List<String>>{};
      for (final offered in [Currency.krw, Currency.usd]) {
        final (book, sent) = _refresh(const RateBook.empty(), _after(0), bodies);
        expect(book.pricesAt(_after(0))[offered], bodies.isEmpty ? isNull : isNotNull);
        sentByOfferCurrency[offered] = _urls(sent);
      }

      expect(sentByOfferCurrency[Currency.krw], sentByOfferCurrency[Currency.usd]);
      expect(
        sentByOfferCurrency[Currency.krw],
        unorderedEquals([for (final source in bodies.isEmpty ? RateSource.values : bodies.keys) _addresses[source]]),
      );
    }
  });

  test('RT-NEW-3', () {
    final (failed, first) = _refresh(const RateBook.empty(), _after(0), _allFail);
    final (_, later) = _refresh(failed, _after(3600000), _allFail);

    for (final sent in [first, later]) {
      expect(sent, hasLength(_addresses.length));
      expect(_urls(sent), unorderedEquals(_addresses.values));
      for (final request in sent) {
        expect(request.url, _addresses[request.source]);
        expect(request.omitCredentials, isTrue);
        expect(request.refuseRedirect, isTrue);
      }
    }
  });

  test('RT-NEW-4', () {
    final (failed, first) = _refresh(const RateBook.empty(), _after(0), _allFail);
    final (stillWaiting, early) = _refresh(failed, _after(29999), _allFail);
    final (_, again) = _refresh(stillWaiting, _after(30000), _allFail);

    expect(early, isEmpty);
    expect(_urls(again), _urls(first));
  });
}
