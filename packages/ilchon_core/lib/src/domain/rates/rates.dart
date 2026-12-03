/// The price of one bitcoin in KRW and USD, read from public exchange tickers.
///
/// Nothing here performs a request or reads a clock. The caller sends what
/// [RateBook] asks for and hands every answer back with the time:
///
/// ```dart
/// var (book, requests) = const RateBook.empty().refresh(now);
/// for (var i = 0; i < requests.length; i++) {
///   final body = await send(requests[i]); // null when it failed
///   final (next, retry) = book.answered(requests[i], body, now);
///   book = next;
///   if (retry != null) requests = [...requests, retry];
/// }
/// final krw = book.pricesAt(now)[Currency.krw];
/// ```
library;

import '../shared/currency.dart';
import '../shared/instant.dart';

/// An exchange ticker. Sources of one currency are tried in the order listed.
enum RateSource {
  /// Upbit, the first KRW source.
  upbit(Currency.krw),

  /// Bithumb, tried when Upbit gives no price.
  bithumb(Currency.krw),

  /// Coinbase, the first USD source.
  coinbase(Currency.usd),

  /// Kraken, tried when Coinbase gives no price.
  kraken(Currency.usd);

  const RateSource(this.currency);

  /// The currency this ticker quotes in.
  final Currency currency;
}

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

  /// Send no cookies or other stored credentials.
  final bool omitCredentials;

  /// Treat a redirect as a failure instead of following it.
  final bool refuseRedirect;
}

/// The price in a response [body] of [source], or null when it gives none.
double? parseRate(RateSource source, String body) => throw UnimplementedError();

/// The last price of each currency and when the next refresh may start.
final class RateBook {
  /// No price yet and no refresh made.
  const RateBook.empty();

  /// Starts a refresh with the first source of every currency. Every currency
  /// is asked each time, so the exchanges do not learn which one the user
  /// trades.
  ///
  /// There is nothing to send while a refresh is in progress, or less than
  /// 30 seconds after the last one finished, whether or not it got a price.
  (RateBook, List<RateRequest>) refresh(Instant now) => throw UnimplementedError();

  /// Records the answer to [request]; [body] is null when it failed. Returns
  /// the request to the next source of that currency when this one gave no
  /// price and another is left.
  (RateBook, RateRequest?) answered(RateRequest request, String? body, Instant now) => throw UnimplementedError();

  /// The prices no more than 10 minutes old at [now].
  Map<Currency, double> pricesAt(Instant now) => throw UnimplementedError();
}
