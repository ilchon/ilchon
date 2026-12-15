@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _krw1 = RateFeed(id: 'krw-1', currency: Currency.krw);
const _krw2 = RateFeed(id: 'krw-2', currency: Currency.krw);
const _usd1 = RateFeed(id: 'usd-1', currency: Currency.usd);
const _feeds = [_krw1, _krw2, _usd1];
const _book = RateBook.empty(_feeds);

const _start = 1700000000000;

Instant _after(int ms) => Instant(_start + ms);

/// One whole refresh at [now]. A feed absent from [prices] gives no price.
RateBook _refresh(RateBook book, Instant now, Map<RateFeed, double?> prices) {
  final (started, first) = book.refresh(now);
  var current = started;
  final asked = [...first];
  for (var i = 0; i < asked.length; i++) {
    final (next, retry) = current.recordResult(asked[i], prices[asked[i]], now);
    current = next;
    if (retry != null) asked.add(retry);
  }
  return current;
}

void main() {
  group('RateBook.snapshotAt', () {
    test('is unavailable for a currency without any valid price', () {
      for (final currency in Currency.values) {
        final snapshot = _book.snapshotAt(currency, _after(0));
        expect(snapshot.freshness, RateFreshness.unavailable, reason: currency.code);
        expect(snapshot.price, isNull, reason: currency.code);
        expect(snapshot.updatedAt, isNull, reason: currency.code);
      }
    });

    test('stays unavailable when every feed of the currency failed or gave an unusable price', () {
      for (final bad in <double?>[null, 0, -1, double.nan, double.infinity]) {
        final book = _refresh(_book, _after(0), {_krw1: bad, _krw2: bad, _usd1: 1.25});
        final snapshot = book.snapshotAt(Currency.krw, _after(0));
        expect(snapshot.freshness, RateFreshness.unavailable, reason: '$bad');
        expect(snapshot.price, isNull, reason: '$bad');
        expect(snapshot.updatedAt, isNull, reason: '$bad');
        expect(book.snapshotAt(Currency.usd, _after(0)).freshness, RateFreshness.fresh, reason: '$bad');
      }
    });

    test('is fresh with its price and time up to and including the age limit', () {
      final book = _refresh(_book, _after(1000), {_krw1: 95000000});
      for (final age in [0, 1, maxPriceAgeMs - 1, maxPriceAgeMs]) {
        final snapshot = book.snapshotAt(Currency.krw, _after(1000 + age));
        expect(snapshot.freshness, RateFreshness.fresh, reason: 'age $age');
        expect(snapshot.price, 95000000, reason: 'age $age');
        expect(snapshot.updatedAt, _after(1000), reason: 'age $age');
      }
      expect(book.pricesAt(_after(1000 + maxPriceAgeMs)), {Currency.krw: 95000000});
    });

    test('is stale once the age limit passed, and still holds the price and when it arrived', () {
      final book = _refresh(_book, _after(1000), {_krw1: 95000000});
      for (final age in [maxPriceAgeMs + 1, maxPriceAgeMs * 3]) {
        final snapshot = book.snapshotAt(Currency.krw, _after(1000 + age));
        expect(snapshot.freshness, RateFreshness.stale, reason: 'age $age');
        expect(snapshot.price, 95000000, reason: 'age $age');
        expect(snapshot.updatedAt, _after(1000), reason: 'age $age');
      }
      // The shown prices leave out what is stale; the snapshot is what tells it apart from nothing.
      expect(book.pricesAt(_after(1000 + maxPriceAgeMs + 1)), isEmpty);
    });

    test('stays stale with the old price after a later refresh found no price', () {
      var book = _refresh(_book, _after(0), {_krw1: 95000000, _usd1: 1.25});
      final later = _after(maxPriceAgeMs + minRefreshGapMs + 1);
      book = _refresh(book, later, const {});
      final krw = book.snapshotAt(Currency.krw, later);
      expect((krw.freshness, krw.price, krw.updatedAt), (RateFreshness.stale, 95000000, _after(0)));
      final usd = book.snapshotAt(Currency.usd, later);
      expect((usd.freshness, usd.price, usd.updatedAt), (RateFreshness.stale, 1.25, _after(0)));
    });

    test('turns fresh again with the new price and time after a later success', () {
      var book = _refresh(_book, _after(0), {_krw1: 95000000});
      final later = _after(maxPriceAgeMs + minRefreshGapMs + 1);
      book = _refresh(book, later, {_krw1: 96000000});
      final snapshot = book.snapshotAt(Currency.krw, later);
      expect((snapshot.freshness, snapshot.price, snapshot.updatedAt), (RateFreshness.fresh, 96000000, later));
    });

    test('tells each currency apart', () {
      final book = _refresh(_book, _after(0), {_krw1: 95000000});
      expect(book.snapshotAt(Currency.krw, _after(0)).freshness, RateFreshness.fresh);
      expect(book.snapshotAt(Currency.usd, _after(0)).freshness, RateFreshness.unavailable);
      expect(book.snapshotAt(Currency.jpy, _after(0)).freshness, RateFreshness.unavailable);
    });

    test('is the same through ExchangeRateBook', () {
      const book = ExchangeRateBook.empty();
      for (final currency in Currency.values) {
        final snapshot = book.snapshotAt(currency, _after(0));
        expect((snapshot.freshness, snapshot.price, snapshot.updatedAt), (RateFreshness.unavailable, null, null));
      }
    });
  });

  group('RateSnapshot', () {
    test('holds the freshness and, when there is one, the price and its time', () {
      const none = RateSnapshot(freshness: RateFreshness.unavailable);
      expect((none.price, none.updatedAt), (null, null));
      const known = RateSnapshot(freshness: RateFreshness.stale, price: 95000000, updatedAt: Instant(_start));
      expect((known.freshness, known.price, known.updatedAt), (RateFreshness.stale, 95000000, const Instant(_start)));
      expect(
        RateFreshness.values,
        containsAll(<RateFreshness>[
          RateFreshness.loading,
          RateFreshness.fresh,
          RateFreshness.stale,
          RateFreshness.unavailable,
        ]),
      );
    });
  });

  group('FetchRatesUseCase when the HTTP port throws', () {
    late VirtualClock clock;
    late _Http http;

    setUp(() {
      clock = VirtualClock(const Instant(_start));
      http = _Http();
    });

    FetchRatesUseCase<RateBook, RateFeed> make(List<RateFeed> feeds) =>
        FetchRatesUseCase(http: http, clock: clock, session: _BookSession(), initialState: RateBook.empty(feeds));

    for (final mode in _Throw.values) {
      test('a ${mode.label} throw on the first source falls back to the next source', () async {
        final rates = make(_feeds);
        http.throwing[_krw1.id] = mode;
        http.answers[_krw2.id] = _ok('95000000');
        http.answers[_usd1.id] = _ok('1.25');

        expect(await rates.refresh(), {Currency.krw: 95000000.0, Currency.usd: 1.25});
        expect(http.calls, containsAll([_krw1.id, _krw2.id, _usd1.id]));
      });

      test('a ${mode.label} throw leaves the other currency alone and the refresh finished', () async {
        final rates = make([_krw1, _usd1]);
        http.throwing[_krw1.id] = mode;
        http.answers[_usd1.id] = _ok('1.25');

        expect(await rates.refresh(), {Currency.usd: 1.25});
        expect(rates.currentPrices(), {Currency.usd: 1.25});
      });

      test('a ${mode.label} throw from every source does not wedge the next refresh', () async {
        final rates = make(_feeds);
        http.throwing[_krw1.id] = mode;
        http.throwing[_krw2.id] = mode;
        http.answers[_usd1.id] = _ok('1.25');
        expect(await rates.refresh(), {Currency.usd: 1.25});

        // Within the gap the book may stay closed, but past it the same call must ask again and succeed.
        http.throwing.clear();
        http.answers[_krw1.id] = _ok('95000000');
        await clock.advance(const Duration(milliseconds: minRefreshGapMs + 1));
        final before = http.calls.length;
        expect(await rates.refresh(), {Currency.krw: 95000000.0, Currency.usd: 1.25});
        expect(http.calls.length, greaterThan(before));
      });

      test('a ${mode.label} throw on the only source is retried by a later refresh', () async {
        final rates = make([_krw1]);
        http.throwing[_krw1.id] = mode;
        expect(await rates.refresh(), isEmpty);

        http.throwing.clear();
        http.answers[_krw1.id] = _ok('95000000');
        await clock.advance(const Duration(milliseconds: minRefreshGapMs + 1));
        expect(await rates.refresh(), {Currency.krw: 95000000.0});
      });
    }

    test('a call made while a throwing refresh runs shares it and also finishes', () async {
      final rates = make([_krw1]);
      http.throwing[_krw1.id] = _Throw.async;
      final first = rates.refresh();
      final second = rates.refresh();
      expect(await first, isEmpty);
      expect(await second, isEmpty);
      expect(http.calls, [_krw1.id]);
    });
  });
}

enum _Throw {
  sync('synchronous'),
  async('asynchronous');

  const _Throw(this.label);

  final String label;
}

/// Asks the first feed of each currency through a real [RateBook], so a refresh left open shows.
final class _BookSession implements RateSession<RateBook, RateFeed> {
  @override
  (RateBook, List<RateFeed>) startRefresh(RateBook state, Instant now) => state.refresh(now);

  @override
  RateHttpSpec toHttpSpec(RateFeed request) =>
      RateHttpSpec(url: Uri.parse('https://${request.id}.test/'), omitCredentials: true, refuseRedirect: true);

  @override
  (RateBook, RateFeed?) recordAnswer(RateBook state, RateFeed request, String? body, Instant now) =>
      state.recordResult(request, body == null ? null : double.tryParse(body), now);

  @override
  Map<Currency, double> freshPrices(RateBook state, Instant now) => state.pricesAt(now);
}

final class _Http implements HttpPort {
  final Map<String, HttpResult> answers = {};
  final Map<String, _Throw> throwing = {};
  final List<String> calls = [];

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) {
    final id = url.host.replaceFirst('.test', '');
    calls.add(id);
    switch (throwing[id]) {
      case _Throw.sync:
        throw Exception('connection broke before a future existed');
      case _Throw.async:
        return Future.error(Exception('connection broke while waiting'));
      case null:
        return Future.value(answers[id] ?? _failed());
    }
  }
}

HttpResult _ok(String text) => HttpResult(
  status: 200,
  body: Uint8List.fromList(utf8.encode(text)),
  redirectRefused: false,
  tooLarge: false,
  timedOut: false,
);

HttpResult _failed() =>
    const HttpResult(status: null, body: null, redirectRefused: false, tooLarge: false, timedOut: false);
