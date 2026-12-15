/// The exchange tickers behind the price of one bitcoin: where each is asked, and how its answer is read.
///
/// Nothing here performs a request or reads a clock. The caller sends what [ExchangeRateBook] asks for and
/// hands every answer back with the time:
///
/// ```dart
/// var (book, requests) = const ExchangeRateBook.empty().refresh(now);
/// for (var i = 0; i < requests.length; i++) {
///   final body = await send(requests[i]); // null when it failed
///   final (next, retry) = book.answered(requests[i], body, now);
///   book = next;
///   if (retry != null) requests = [...requests, retry];
/// }
/// final krw = book.pricesAt(now)[Currency.krw];
/// ```
library;

import 'dart:convert';

import '../../domain/rates/rates.dart';
import '../../domain/shared/currency.dart';
import '../../domain/shared/instant.dart';
import '../usecases/fetch_rates.dart';

/// An exchange ticker. Sources of one currency are tried in the order listed.
enum RateSource {
  /// Upbit, the first KRW source.
  upbit(Currency.krw),

  /// Bithumb, tried when Upbit gives no price.
  bithumb(Currency.krw),

  /// Binance, the first USD source, with USDT treated as USD.
  binance(Currency.usd),

  /// Coinbase, tried when Binance gives no price.
  coinbase(Currency.usd),

  /// Kraken, tried when Coinbase gives no price.
  kraken(Currency.usd);

  const RateSource(this.currency);

  /// The currency this ticker quotes in.
  final Currency currency;

  /// The feed this ticker is to the rate rules: its name and currency.
  RateFeed get feed => RateFeed(id: name, currency: currency);
}

/// Every ticker as a feed, in [RateSource] order.
const List<RateFeed> defaultRateFeeds = [
  RateFeed(id: 'upbit', currency: Currency.krw),
  RateFeed(id: 'bithumb', currency: Currency.krw),
  RateFeed(id: 'binance', currency: Currency.usd),
  RateFeed(id: 'coinbase', currency: Currency.usd),
  RateFeed(id: 'kraken', currency: Currency.usd),
];

/// One GET the caller has to send.
final class RateRequest {
  /// A request for the ticker of [source].
  const RateRequest({
    required this.source,
    required this.url,
    required this.omitCredentials,
    required this.refuseRedirect,
  });

  /// The ticker asked.
  final RateSource source;

  /// The fixed address of the ticker.
  final String url;

  /// The time limit for the full request, including reading the response body.
  Duration get timeout => const Duration(seconds: 6);

  /// Send no cookies or other stored credentials.
  final bool omitCredentials;

  /// Treat a redirect as a failure instead of following it.
  final bool refuseRedirect;

  @override
  bool operator ==(Object other) =>
      other is RateRequest &&
      other.source == source &&
      other.url == url &&
      other.omitCredentials == omitCredentials &&
      other.refuseRedirect == refuseRedirect;

  @override
  int get hashCode => Object.hash(source, url, omitCredentials, refuseRedirect);
}

/// The one request [source] is ever asked with. The query is fixed; nothing is added to it.
RateRequest rateRequestFor(RateSource source) {
  final url = switch (source) {
    RateSource.upbit => 'https://api.upbit.com/v1/ticker?markets=KRW-BTC',
    RateSource.bithumb => 'https://api.bithumb.com/public/ticker/BTC_KRW',
    RateSource.binance => 'https://data-api.binance.vision/api/v3/ticker/price?symbol=BTCUSDT',
    RateSource.coinbase => 'https://api.coinbase.com/v2/prices/BTC-USD/spot',
    RateSource.kraken => 'https://api.kraken.com/0/public/Ticker?pair=XBTUSD',
  };
  return RateRequest(source: source, url: url, omitCredentials: true, refuseRedirect: true);
}

/// The price in a response [body] of [source], or null when it gives none.
double? parseRate(RateSource source, String body) {
  final Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    return null;
  }
  return switch (source) {
    RateSource.upbit => _upbitPrice(json),
    RateSource.bithumb => _dataPrice(json, 'closing_price'),
    RateSource.binance => json is Map<String, Object?> ? _price(json['price']) : null,
    RateSource.coinbase => _dataPrice(json, 'amount'),
    RateSource.kraken => _krakenPrice(json),
  };
}

/// The last price of each currency, kept by the rate rules over the [RateSource] tickers.
final class ExchangeRateBook {
  /// No price yet and no refresh made.
  const ExchangeRateBook.empty() : this._(const RateBook.empty(defaultRateFeeds));

  /// Wraps [book], whose feeds are [defaultRateFeeds].
  const ExchangeRateBook._(this._book);

  /// The prices and the open refresh.
  final RateBook _book;

  /// Starts a refresh with the first source of every currency. Every currency is asked each time, so the
  /// exchanges do not learn which one the user trades.
  ///
  /// There is nothing to send while a refresh is in progress, or less than 30 seconds after the last one
  /// finished, whether or not it got a price.
  (ExchangeRateBook, List<RateRequest>) refresh(Instant now) {
    final (book, feeds) = _book.refresh(now);
    if (identical(book, _book)) return (this, const <RateRequest>[]);
    return (ExchangeRateBook._(book), [for (final feed in feeds) _requestOf(feed)]);
  }

  /// Records the answer to [request]; [body] is null when it failed. Returns the request to the next source
  /// of that currency when this one gave no price and another is left.
  ///
  /// A request this refresh does not have out changes nothing, and neither does one whose address or
  /// settings differ from the request of its source.
  (ExchangeRateBook, RateRequest?) answered(RateRequest request, String? body, Instant now) {
    if (request != rateRequestFor(request.source)) return (this, null);
    final price = body == null ? null : parseRate(request.source, body);
    final (book, next) = _book.recordResult(request.source.feed, price, now);
    if (identical(book, _book)) return (this, null);
    return (ExchangeRateBook._(book), next == null ? null : _requestOf(next));
  }

  /// The prices no more than 10 minutes old at [now].
  Map<Currency, double> pricesAt(Instant now) => _book.pricesAt(now);

  /// The rate snapshot for [currency] at [now], keeping stale prices distinct from unavailable ones.
  RateSnapshot snapshotAt(Currency currency, Instant now) => _book.snapshotAt(currency, now);
}

/// Connects [ExchangeRateBook] and [RateRequest] to [FetchRatesUseCase].
final class ExchangeRateSession implements RateSession<ExchangeRateBook, RateRequest> {
  /// A session with an optional request [timeout] (six seconds by default) and [maxBytes].
  const ExchangeRateSession({this.timeout = const Duration(seconds: 6), this.maxBytes});

  /// The limit on each HTTP ticker request.
  final Duration timeout;

  /// The largest ticker body accepted, or null for no limit.
  final int? maxBytes;

  @override
  (ExchangeRateBook, List<RateRequest>) startRefresh(ExchangeRateBook state, Instant now) => state.refresh(now);

  @override
  RateHttpSpec toHttpSpec(RateRequest request) => RateHttpSpec(
    url: Uri.parse(request.url),
    omitCredentials: request.omitCredentials,
    refuseRedirect: request.refuseRedirect,
    timeout: timeout,
    maxBytes: maxBytes,
  );

  @override
  (ExchangeRateBook, RateRequest?) recordAnswer(
    ExchangeRateBook state,
    RateRequest request,
    String? body,
    Instant now,
  ) => state.answered(request, body, now);

  @override
  Map<Currency, double> freshPrices(ExchangeRateBook state, Instant now) => state.pricesAt(now);
}

/// The request of the ticker [feed] names. Only feeds of [defaultRateFeeds] reach here.
RateRequest _requestOf(RateFeed feed) => rateRequestFor(RateSource.values.byName(feed.id));

/// Digits with an optional fraction. A loose conversion would accept `1e3`, `0x10` and surrounding spaces.
final RegExp _plainDecimal = RegExp(r'^[0-9]+(\.[0-9]+)?$');

/// A finite price above zero. A string counts only when it is a plain decimal, not a general number.
double? _price(Object? value) {
  final double n;
  if (value is num) {
    n = value.toDouble();
  } else if (value is String && _plainDecimal.hasMatch(value)) {
    n = double.parse(value);
  } else {
    return null;
  }
  return n.isFinite && n > 0 ? n : null;
}

/// Upbit sends a list of tickers. Only the first is the quote; a later one must not fill in.
double? _upbitPrice(Object? json) {
  if (json is! List<Object?> || json.isEmpty) return null;
  final ticker = json[0];
  if (ticker is! Map<String, Object?>) return null;
  return _price(ticker['trade_price']);
}

/// Bithumb and Coinbase both nest the price under `data`; the key is the only difference.
double? _dataPrice(Object? json, String key) {
  if (json is! Map<String, Object?>) return null;
  final data = json['data'];
  if (data is! Map<String, Object?>) return null;
  return _price(data[key]);
}

/// Kraken may list several pairs. Only the first, in the order the document writes them, is read.
/// Decoding keeps that order, and a later pair does not stand in when the first has no price.
double? _krakenPrice(Object? json) {
  if (json is! Map<String, Object?>) return null;
  final result = json['result'];
  if (result is! Map<String, Object?> || result.isEmpty) return null;
  final pair = result.values.first;
  if (pair is! Map<String, Object?>) return null;
  final last = pair['c'];
  if (last is! List<Object?> || last.isEmpty) return null;
  return _price(last[0]);
}
