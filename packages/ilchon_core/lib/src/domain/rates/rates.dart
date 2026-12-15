/// The rules for the price of one bitcoin in each currency, whatever feed it comes from.
///
/// Nothing here knows an exchange, an address or a response format, and nothing performs a request or
/// reads a clock. The caller names the feeds in the order they are tried, asks the feeds [RateBook] opens,
/// and hands every price back with the time:
///
/// ```dart
/// var (book, feeds) = const RateBook.empty(myFeeds).refresh(now);
/// for (var i = 0; i < feeds.length; i++) {
///   final price = await ask(feeds[i]); // null when it gave none
///   final (next, retry) = book.recordResult(feeds[i], price, now);
///   book = next;
///   if (retry != null) feeds = [...feeds, retry];
/// }
/// final krw = book.pricesAt(now)[Currency.krw];
/// ```
library;

import '../shared/currency.dart';
import '../shared/instant.dart';

/// How soon a finished refresh may be repeated, in milliseconds. Reaching this gap is already late enough,
/// and a refresh that got no price still counts.
const int minRefreshGapMs = 30000;

/// How long a price stays usable, in milliseconds. One this old is still shown; anything older is left out.
const int maxPriceAgeMs = 600000;

/// One place a price of [currency] can be read from. Feeds of one currency are tried in the order given.
final class RateFeed {
  /// The feed called [id], quoting in [currency].
  const RateFeed({required this.id, required this.currency});

  /// A name the caller chose for the feed. The rules only compare it.
  final String id;

  /// The currency this feed quotes in.
  final Currency currency;

  @override
  bool operator ==(Object other) => other is RateFeed && other.id == id && other.currency == currency;

  @override
  int get hashCode => Object.hash(id, currency);
}

/// The last price that arrived, and when. A later failure leaves both, so the age stays the age of the
/// success.
final class RateQuote {
  /// [price] recorded at [recordedAt].
  const RateQuote({required this.price, required this.recordedAt});

  /// The price of one bitcoin.
  final double price;

  /// When the price arrived.
  final Instant recordedAt;

  /// Whether the price is still usable at [now]: no more than [maxPriceAgeMs] old.
  bool isFreshAt(Instant now) => now.epochMs - recordedAt.epochMs <= maxPriceAgeMs;

  @override
  bool operator ==(Object other) => other is RateQuote && other.price == price && other.recordedAt == recordedAt;

  @override
  int get hashCode => Object.hash(price, recordedAt);
}

/// How usable a cached exchange rate for a currency is at a given instant.
enum RateFreshness {
  /// A rate refresh is in progress before a price is available.
  loading,

  /// A price arrived within [maxPriceAgeMs].
  fresh,

  /// A price arrived, but more than [maxPriceAgeMs] ago.
  stale,

  /// No usable price has been recorded for the currency.
  unavailable,
}

/// A currency's rate state at an instant, distinguishing missing prices from stale ones.
final class RateSnapshot {
  /// Creates a snapshot with [freshness], and optional [price] and [updatedAt].
  const RateSnapshot({required this.freshness, this.price, this.updatedAt});

  /// Freshness state of this quote.
  final RateFreshness freshness;

  /// Last recorded price of one bitcoin, even when [freshness] is [RateFreshness.stale].
  final double? price;

  /// When [price] was recorded, null when [freshness] is [RateFreshness.unavailable].
  final Instant? updatedAt;

  @override
  bool operator ==(Object other) =>
      other is RateSnapshot && other.freshness == freshness && other.price == price && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(freshness, price, updatedAt);
}

/// The last price of each currency and when the next refresh may start.
final class RateBook {
  /// No price yet and no refresh made. [feeds] are every feed, in the order they are tried; the list is kept
  /// as given, so it should be one nobody changes, such as a const list.
  const RateBook.empty(List<RateFeed> feeds)
    : this._(feeds, const <Currency, RateQuote>{}, const <Currency, RateFeed>{}, null);

  /// Stores the maps as given. A change builds a new map, so an older book stays as it was.
  const RateBook._(this._feeds, this._prices, this._pending, this._finishedAt);

  /// Every feed, in the order they are tried.
  final List<RateFeed> _feeds;

  /// Last successful price of a currency. A failure never replaces it.
  final Map<Currency, RateQuote> _prices;

  /// The feed of each currency this refresh is still waiting on.
  /// Empty unless a refresh is in progress: a waiting currency has one feed open.
  final Map<Currency, RateFeed> _pending;

  /// When the last refresh finished. Absent until the first one does.
  final Instant? _finishedAt;

  /// Starts a refresh with the first feed of every currency, in the order of the feeds. Every currency is
  /// asked each time, so the feeds do not learn which one the user trades.
  ///
  /// There is nothing to ask while a refresh is in progress, or less than [minRefreshGapMs] after the last
  /// one finished, whether or not it got a price.
  (RateBook, List<RateFeed>) refresh(Instant now) {
    // An open refresh blocks a new one even when the previous finish is already old enough.
    if (_pending.isNotEmpty) return (this, const <RateFeed>[]);
    final finishedAt = _finishedAt;
    if (finishedAt != null && now.epochMs - finishedAt.epochMs < minRefreshGapMs) {
      return (this, const <RateFeed>[]);
    }
    final pending = <Currency, RateFeed>{};
    for (final feed in _feeds) {
      pending.putIfAbsent(feed.currency, () => feed);
    }
    return (RateBook._(_feeds, _prices, pending, _finishedAt), List<RateFeed>.unmodifiable(pending.values));
  }

  /// Records what [feed] gave at [now]; [price] is null when it gave none. Only a finite price above zero
  /// counts. Returns the next feed of that currency when this one gave no price and another is left.
  ///
  /// A feed this refresh is not waiting on changes nothing.
  (RateBook, RateFeed?) recordResult(RateFeed feed, double? price, Instant now) {
    final currency = feed.currency;
    if (_pending[currency] != feed) return (this, null);

    if (price != null && price.isFinite && price > 0) {
      final prices = <Currency, RateQuote>{..._prices, currency: RateQuote(price: price, recordedAt: now)};
      return (_advance(currency, prices: prices, now: now), null);
    }

    final next = _nextFeed(feed);
    return (_advance(currency, retry: next, now: now), next);
  }

  /// The prices no more than [maxPriceAgeMs] old at [now]. A currency without a price is absent.
  Map<Currency, double> pricesAt(Instant now) => {
    for (final entry in _prices.entries)
      if (entry.value.isFreshAt(now)) entry.key: entry.value.price,
  };

  /// The [RateSnapshot] for [currency] at [now], keeping stale prices distinct from unavailable ones.
  RateSnapshot snapshotAt(Currency currency, Instant now) {
    final quote = _prices[currency];
    if (quote == null) return const RateSnapshot(freshness: RateFreshness.unavailable);
    if (quote.isFreshAt(now)) {
      return RateSnapshot(freshness: RateFreshness.fresh, price: quote.price, updatedAt: quote.recordedAt);
    }
    return RateSnapshot(freshness: RateFreshness.stale, price: quote.price, updatedAt: quote.recordedAt);
  }

  /// The feed tried after [feed] for the same currency, when one is left.
  RateFeed? _nextFeed(RateFeed feed) {
    for (var i = _feeds.indexOf(feed) + 1; i < _feeds.length; i++) {
      final candidate = _feeds[i];
      if (candidate.currency == feed.currency) return candidate;
    }
    return null;
  }

  /// Moves the open refresh past [currency]. [retry] is the next feed, when one remains.
  /// Nothing left open means the refresh finished at [now]. A miss does not change [_prices].
  RateBook _advance(Currency currency, {Map<Currency, RateQuote>? prices, RateFeed? retry, required Instant now}) {
    final pending = <Currency, RateFeed>{
      for (final entry in _pending.entries)
        if (entry.key != currency) entry.key: entry.value,
      currency: ?retry,
    };
    return RateBook._(_feeds, prices ?? _prices, pending, pending.isEmpty ? now : _finishedAt);
  }
}
