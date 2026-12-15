import 'dart:convert';

import '../../domain/shared/currency.dart';
import '../../domain/shared/instant.dart';
import '../ports/clock.dart';
import '../ports/http_port.dart';

/// How to ask one price source over HTTP.
final class RateHttpSpec {
  /// A request to [url] with these options.
  const RateHttpSpec({
    required this.url,
    required this.omitCredentials,
    required this.refuseRedirect,
    this.timeout = const Duration(seconds: 6),
    this.maxBytes,
  });

  /// The address asked.
  final Uri url;

  /// Whether cookies, HTTP authentication and client certificates are left out.
  final bool omitCredentials;

  /// Whether a redirect ends the request instead of being followed.
  final bool refuseRedirect;

  /// The limit on the whole request, from its start to the end of the body.
  final Duration timeout;

  /// The largest body taken, or null for no limit.
  final int? maxBytes;
}

/// The rules of refreshing prices, as pure steps over a state [S] and requests [R].
abstract interface class RateSession<S, R> {
  /// The state once a refresh starts at [now], and the requests to make first, if any.
  (S, List<R>) startRefresh(S state, Instant now);

  /// How to make [request].
  RateHttpSpec toHttpSpec(R request);

  /// The state after [request] was answered with [body] at [now], and the request to fall back to, if any.
  /// [body] is null when the request failed.
  (S, R?) recordAnswer(S state, R request, String? body, Instant now);

  /// The prices that are fresh at [now], by currency.
  Map<Currency, double> freshPrices(S state, Instant now);
}

/// Refreshes the market prices: asks each source the session names, falls back as it says, and keeps the state.
///
/// ```dart
/// final rates = FetchRatesUseCase(http: http, clock: clock, session: session, initialState: state);
/// final shown = rates.currentPrices(); // what is fresh now
/// final after = await rates.refresh(); // what is fresh once the sources answered
/// ```
final class FetchRatesUseCase<S, R> {
  /// A use case asking through [http], timed by [clock], following [session] from [initialState].
  FetchRatesUseCase({required this._http, required this._clock, required this._session, required S initialState})
    : _state = initialState;

  final HttpPort _http;
  final Clock _clock;
  final RateSession<S, R> _session;
  S _state;
  Future<Map<Currency, double>>? _running;

  /// The prices that are fresh now.
  Map<Currency, double> currentPrices() => _session.freshPrices(_state, _clock.now());

  /// Asks the sources the session opens, each with its fallbacks, all at once, and returns the prices fresh
  /// afterwards. A call made while a refresh runs shares that refresh.
  Future<Map<Currency, double>> refresh() => _running ??= _refresh().whenComplete(() => _running = null);

  Future<Map<Currency, double>> _refresh() async {
    final (next, opening) = _session.startRefresh(_state, _clock.now());
    _state = next;
    if (opening.isEmpty) return currentPrices();
    await Future.wait([for (final request in opening) _drive(request)]);
    return currentPrices();
  }

  Future<void> _drive(R first) async {
    R? current = first;
    while (current != null) {
      final body = await _fetch(_session.toHttpSpec(current));
      // No await between reading and writing the state, so chains running side by side never lose an answer.
      final (next, retry) = _session.recordAnswer(_state, current, body, _clock.now());
      _state = next;
      current = retry;
    }
  }

  Future<String?> _fetch(RateHttpSpec spec) async {
    try {
      final result = await _http.get(
        spec.url,
        timeout: spec.timeout,
        maxBytes: spec.maxBytes,
        omitCredentials: spec.omitCredentials,
        refuseRedirect: spec.refuseRedirect,
      );
      return _successText(result);
    } catch (_) {
      return null;
    }
  }
}

String? _successText(HttpResult result) {
  final status = result.status;
  final body = result.body;
  if (result.timedOut || result.redirectRefused || result.tooLarge) return null;
  if (status == null || status < 200 || status >= 300 || body == null) return null;
  try {
    return utf8.decode(body);
  } on FormatException {
    return null;
  }
}
