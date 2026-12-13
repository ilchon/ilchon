@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/rates/rates.dart';
import 'package:ilchon_core/src/domain/shared/currency.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:test/test.dart';

const _krw1 = RateFeed(id: 'krw-1', currency: Currency.krw);
const _krw2 = RateFeed(id: 'krw-2', currency: Currency.krw);
const _usd1 = RateFeed(id: 'usd-1', currency: Currency.usd);
const _usd2 = RateFeed(id: 'usd-2', currency: Currency.usd);
const _feeds = [_krw1, _krw2, _usd1, _usd2];
const _empty = RateBook.empty(_feeds);

const _start = 1700000000000;

Instant _after(int ms) => Instant(_start + ms);

/// One whole refresh at [now]. A feed absent from [prices] gives no price.
(RateBook, List<RateFeed>) _refresh(RateBook book, Instant now, Map<RateFeed, double> prices) {
  final (started, first) = book.refresh(now);
  var current = started;
  final asked = [...first];
  for (var i = 0; i < asked.length; i++) {
    final (next, retry) = current.recordResult(asked[i], prices[asked[i]], now);
    current = next;
    if (retry != null) asked.add(retry);
  }
  return (current, asked);
}

void main() {
  test('a refresh opens the first feed of every currency, in feed order', () {
    final (_, opened) = _empty.refresh(_after(0));
    expect(opened, [_krw1, _usd1]);
  });

  test('a feed without a usable price falls back to the next feed of its currency', () {
    for (final bad in <double?>[null, 0, -1, double.nan, double.infinity, double.negativeInfinity]) {
      final (open, _) = _empty.refresh(_after(0));
      final (afterBad, retry) = open.recordResult(_krw1, bad, _after(0));
      expect(retry, _krw2, reason: '$bad');
      final (done, none) = afterBad.recordResult(_krw2, 95000000, _after(0));
      expect(none, isNull, reason: '$bad');
      expect(done.pricesAt(_after(0)), {Currency.krw: 95000000}, reason: '$bad');
    }
  });

  test('every feed of a currency failing leaves no price and no retry', () {
    final (book, asked) = _refresh(_empty, _after(0), const {});
    expect(asked, [_krw1, _usd1, _krw2, _usd2]);
    expect(book.pricesAt(_after(0)), isEmpty);
  });

  test('a feed the refresh is not waiting on changes nothing', () {
    final (open, _) = _empty.refresh(_after(0));
    final (same, retry) = open.recordResult(_krw2, 1, _after(0));
    expect(identical(same, open), isTrue);
    expect(retry, isNull);
    final (idle, none) = _empty.recordResult(_krw1, 1, _after(0));
    expect(identical(idle, _empty), isTrue);
    expect(none, isNull);
  });

  test('a failure never overwrites the last good price', () {
    final (good, _) = _refresh(_empty, _after(0), {_krw1: 95000000, _usd1: 65000.5});
    final (failed, _) = _refresh(good, _after(60000), const {});
    expect(failed.pricesAt(_after(60000)), {Currency.krw: 95000000, Currency.usd: 65000.5});
  });

  test('a refresh waits for the open one and for the cooldown after it', () {
    final (open, first) = _empty.refresh(_after(0));
    final (stillOpen, none) = open.refresh(_after(minRefreshGapMs + 1));
    expect(identical(stillOpen, open), isTrue);
    expect(none, isEmpty);

    final (finished, _) = _refresh(_empty, _after(0), const {});
    final (_, early) = finished.refresh(_after(minRefreshGapMs - 1));
    final (_, again) = finished.refresh(_after(minRefreshGapMs));
    expect(early, isEmpty);
    expect(again, first);
  });

  test('a price is usable up to and including the maximum age', () {
    final (book, _) = _refresh(_empty, _after(0), {_krw1: 95000000, _usd1: 65000.5});
    expect(maxPriceAgeMs, 600000);
    expect(book.pricesAt(_after(600000)), {Currency.krw: 95000000, Currency.usd: 65000.5});
    expect(book.pricesAt(_after(600001)), isEmpty);
  });

  test('a later success replaces only the age of its own currency', () {
    final (both, _) = _refresh(_empty, _after(0), {_krw1: 95000000, _usd1: 65000.5});
    final (book, _) = _refresh(both, _after(60000), {_usd2: 65100});
    expect(book.pricesAt(_after(600000)), {Currency.krw: 95000000, Currency.usd: 65100});
    expect(book.pricesAt(_after(600001)), {Currency.usd: 65100});
  });
}
