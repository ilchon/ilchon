import 'dart:convert';

import '../../domain/lnaddress/lnaddress.dart' show LnurlFailure, LnurlFailureCode;
import '../../domain/shared/instant.dart';
import '../ports/clock.dart';
import '../ports/http_port.dart';
import '../ports/result.dart';

/// What the LNURL-pay answers so far lead to.
final class LnurlStep {
  /// A step after asking [requests], with an [invoice] or a [failure] when the answers settle it.
  const LnurlStep({required this.requests, this.invoice, this.failure});

  /// The URLs to ask, in order, as far as the answers given lead.
  final List<String> requests;

  /// The invoice to pay.
  final String? invoice;

  /// Why there is none, when something failed.
  final LnurlFailure? failure;
}

/// Judges the answers for paying [sats] sats to [address], or, with null [sats], whether [address] can be
/// paid. [first] and [second] are the bodies of the two answers, null for a request that failed or was not
/// made.
typedef LnurlJudge = LnurlStep Function(String address, int? sats, String? first, String? second, Instant now);

const _unreachable = LnurlFailure(LnurlFailureCode.unreachable);

/// Asks a lightning address for an invoice, making the LNURL-pay requests the judge names.
///
/// ```dart
/// final lnurl = ResolveLightningInvoiceUseCase(http: http, clock: clock, judge: judge);
/// switch (await lnurl.resolveInvoice(address: 'alice@example.com', sats: 21000)) { // public-ok
///   case Ok(:final value):
///     pay(value);
///   case Err(:final error):
///     explain(error.code);
/// }
/// ```
final class ResolveLightningInvoiceUseCase {
  /// A use case asking through [http] with [timeout] and [maxBytes], timed by [clock], judged by [judge].
  const ResolveLightningInvoiceUseCase({
    required this._http,
    required this._clock,
    required this._judge,
    this._timeout = const Duration(seconds: 6),
    this._maxBytes = 65536,
  });

  final HttpPort _http;
  final Clock _clock;
  final LnurlJudge _judge;
  final Duration _timeout;
  final int _maxBytes;

  /// Whether [address] can be paid: one request. A text that is no address fails without a request.
  Future<Result<void, LnurlFailure>> checkAddress(String address) async {
    // Before any answer the judge already names the failure of a missing answer; only an empty list of
    // requests means there is nothing to ask.
    final start = _judge(address, null, null, null, _clock.now());
    if (start.requests.isEmpty) return Err(start.failure ?? _unreachable);
    final first = await _fetchBody(start.requests.first);
    final judged = _judge(address, null, first, null, _clock.now());
    if (judged.failure case final failure?) return Err(failure);
    return const Ok<void, LnurlFailure>(null);
  }

  /// An invoice of [sats] sats from [address]: up to two requests. A text that is no address fails without a
  /// request.
  Future<Result<String, LnurlFailure>> resolveInvoice({required String address, required int sats}) async {
    final start = _judge(address, sats, null, null, _clock.now());
    if (start.requests.isEmpty) return Err(start.failure ?? _unreachable);
    final first = await _fetchBody(start.requests.first);
    final afterFirst = _judge(address, sats, first, null, _clock.now());
    // A single URL means the first answer already settled it: no second request to make.
    if (afterFirst.requests.length < 2) return Err(afterFirst.failure ?? _unreachable);
    final second = await _fetchBody(afterFirst.requests[1]);
    final judged = _judge(address, sats, first, second, _clock.now());
    if (judged.invoice case final invoice?) return Ok(invoice);
    return Err(judged.failure ?? _unreachable);
  }

  Future<String?> _fetchBody(String rawUrl) async {
    final url = Uri.tryParse(rawUrl);
    if (url == null) return null;
    final result = await _http.get(
      url,
      timeout: _timeout,
      maxBytes: _maxBytes,
      omitCredentials: true,
      refuseRedirect: true,
    );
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
}
