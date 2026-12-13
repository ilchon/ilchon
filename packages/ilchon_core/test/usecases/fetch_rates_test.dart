@Tags(['web'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _cooldown = Duration(minutes: 1);
const _freshFor = Duration(minutes: 5);

const _sources = {
  Currency.krw: ['https://a.test/krw', 'https://b.test/krw'],
  Currency.usd: ['https://a.test/usd', 'https://b.test/usd'],
};

final class _Request {
  const _Request(this.currency, this.source);

  final Currency currency;
  final int source;
}

final class _State {
  const _State({this.prices = const {}, this.startedAt});

  final Map<Currency, (double, Instant)> prices;
  final Instant? startedAt;
}

/// Asks the first source of each currency, falls back to the next one on a failed or unreadable answer, opens
/// nothing within [_cooldown] of the last start, and keeps a price fresh for [_freshFor].
final class _Session implements RateSession<_State, _Request> {
  @override
  (_State, List<_Request>) startRefresh(_State state, Instant now) {
    final started = state.startedAt;
    if (started != null && now.epochMs - started.epochMs < _cooldown.inMilliseconds) return (state, const []);
    return (
      _State(prices: state.prices, startedAt: now),
      [for (final currency in _sources.keys) _Request(currency, 0)],
    );
  }

  @override
  RateHttpSpec toHttpSpec(_Request request) => RateHttpSpec(
    url: Uri.parse(_sources[request.currency]![request.source]),
    omitCredentials: true,
    refuseRedirect: true,
  );

  @override
  (_State, _Request?) recordAnswer(_State state, _Request request, String? body, Instant now) {
    final price = body == null ? null : double.tryParse(body);
    if (price != null) {
      return (_State(prices: {...state.prices, request.currency: (price, now)}, startedAt: state.startedAt), null);
    }
    final next = request.source + 1;
    return (state, next < _sources[request.currency]!.length ? _Request(request.currency, next) : null);
  }

  @override
  Map<Currency, double> freshPrices(_State state, Instant now) => {
    for (final MapEntry(key: currency, value: (price, at)) in state.prices.entries)
      if (now.epochMs - at.epochMs <= _freshFor.inMilliseconds) currency: price,
  };
}

final class _Call {
  const _Call(this.url, this.timeout, this.maxBytes, this.omitCredentials, this.refuseRedirect);

  final Uri url;
  final Duration timeout;
  final int? maxBytes;
  final bool omitCredentials;
  final bool refuseRedirect;
}

final class _Http implements HttpPort {
  final Map<String, HttpResult> answers = {};
  final Map<String, Completer<HttpResult>> held = {};
  final List<_Call> calls = [];

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) {
    calls.add(_Call(url, timeout, maxBytes, omitCredentials, refuseRedirect));
    final key = url.toString();
    final hold = held[key];
    if (hold != null) return hold.future;
    return Future.value(answers[key] ?? _failed());
  }
}

HttpResult _result({
  int? status = 200,
  Uint8List? body,
  bool redirect = false,
  bool large = false,
  bool timedOut = false,
}) => HttpResult(status: status, body: body, redirectRefused: redirect, tooLarge: large, timedOut: timedOut);

HttpResult _ok(String text) => _result(body: utf8.encode(text));

HttpResult _failed() => _result(status: null);

void main() {
  late VirtualClock clock;
  late _Http http;
  late FetchRatesUseCase<_State, _Request> rates;

  setUp(() {
    clock = VirtualClock(const Instant(1700000000000));
    http = _Http();
    rates = FetchRatesUseCase(http: http, clock: clock, session: _Session(), initialState: const _State());
  });

  test('every currency is asked at once, before any answer arrives', () async {
    final krw = http.held['https://a.test/krw'] = Completer();
    final usd = http.held['https://a.test/usd'] = Completer();
    final done = rates.refresh();
    await clock.pump();
    expect(http.calls.map((c) => c.url.toString()), ['https://a.test/krw', 'https://a.test/usd']);

    usd.complete(_ok('1.25'));
    krw.complete(_ok('1400'));
    expect(await done, {Currency.krw: 1400.0, Currency.usd: 1.25});
  });

  test('the request carries the options of the spec', () async {
    http.answers['https://a.test/krw'] = _ok('1400');
    http.answers['https://a.test/usd'] = _ok('1.25');
    await rates.refresh();
    for (final call in http.calls) {
      expect(call.timeout, const Duration(seconds: 6));
      expect(call.maxBytes, isNull);
      expect(call.omitCredentials, isTrue);
      expect(call.refuseRedirect, isTrue);
    }
  });

  final failures = {
    'no connection': _failed(),
    'an error status': _result(status: 503, body: utf8.encode('1400')),
    'a time-out': _result(body: utf8.encode('1400'), timedOut: true),
    'a refused redirect': _result(status: 302, redirect: true),
    'a body too large': _result(body: utf8.encode('1400'), large: true),
    'a body that is not UTF-8': _result(body: Uint8List.fromList([0x31, 0xff, 0x30])),
    'an unreadable price': _ok('n/a'),
  };
  for (final MapEntry(key: name, value: failure) in failures.entries) {
    test('$name falls back to the next source', () async {
      http.answers['https://a.test/krw'] = failure;
      http.answers['https://b.test/krw'] = _ok('1401');
      http.answers['https://a.test/usd'] = _ok('1.25');
      expect(await rates.refresh(), {Currency.krw: 1401.0, Currency.usd: 1.25});
      expect(http.calls.map((c) => c.url.toString()), contains('https://b.test/krw'));
    });
  }

  test('when every source fails, the currency has no price and nothing throws', () async {
    http.answers['https://a.test/usd'] = _ok('1.25');
    expect(await rates.refresh(), {Currency.usd: 1.25});
    expect(http.calls, hasLength(3));
  });

  test('a refresh within the cooldown asks nothing', () async {
    http.answers['https://a.test/krw'] = _ok('1400');
    http.answers['https://a.test/usd'] = _ok('1.25');
    await rates.refresh();
    await clock.advance(const Duration(seconds: 30));
    expect(await rates.refresh(), {Currency.krw: 1400.0, Currency.usd: 1.25});
    expect(http.calls, hasLength(2));

    await clock.advance(const Duration(seconds: 31));
    await rates.refresh();
    expect(http.calls, hasLength(4));
  });

  test('a call made while a refresh runs shares it', () async {
    final krw = http.held['https://a.test/krw'] = Completer();
    http.answers['https://a.test/usd'] = _ok('1.25');
    final first = rates.refresh();
    final second = rates.refresh();
    await clock.pump();
    krw.complete(_ok('1400'));
    expect(await first, await second);
    expect(http.calls, hasLength(2));
  });

  test('a price leaves currentPrices once it is no longer fresh', () async {
    expect(rates.currentPrices(), isEmpty);
    http.answers['https://a.test/krw'] = _ok('1400');
    http.answers['https://a.test/usd'] = _ok('1.25');
    await rates.refresh();
    await clock.advance(_freshFor);
    expect(rates.currentPrices(), {Currency.krw: 1400.0, Currency.usd: 1.25});
    await clock.advance(const Duration(milliseconds: 1));
    expect(rates.currentPrices(), isEmpty);
  });
}
