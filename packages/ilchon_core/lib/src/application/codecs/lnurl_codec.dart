/// The LNURL-pay wire format behind a lightning address: the two requests, and reading what they answer.
/// Pure: the requests are made outside, and their bodies come in as text.
///
/// ```dart
/// final address = parseLnAddress(typed);
/// if (address == null) return showNotAnAddress();
///
/// // Without answers, the judgement names the first URL to ask. A body is null when the request failed.
/// var judged = judgeLnurl(address, sats, null, null, now);
/// final first = await get(judged.requests.single);
///
/// // With the first answer, it names the second URL, or says why there is none.
/// judged = judgeLnurl(address, sats, first, null, now);
/// if (judged.requests.length == 2) {
///   judged = judgeLnurl(address, sats, first, await get(judged.requests[1]), now);
/// }
///
/// final invoice = judged.invoice;
/// if (invoice != null) {
///   pay(invoice);
/// } else {
///   explain(judged.failure!);
/// }
/// ```
///
/// Passing null for `sats` only asks whether the address can be paid: one request, and a judgement with
/// neither invoice nor failure means it can.
library;

import 'dart:convert';

import '../../domain/lnaddress/lnaddress.dart';
import '../../domain/shared/ascii.dart';
import '../../domain/shared/instant.dart';
import '../../domain/shared/web_text.dart';
import '../usecases/resolve_lightning_invoice.dart';

/// What the answers so far lead to.
final class LnurlJudgement {
  /// A judgement after asking [requests].
  const LnurlJudgement(this.requests, {this.invoice, this.failure});

  /// The URLs to ask, in order, as far as the answers given lead.
  final List<String> requests;

  /// The invoice to pay.
  final String? invoice;

  /// Why there is none, when something failed.
  final LnurlFailure? failure;
}

/// Judges the answers for paying [sats] to [address], or, when [sats] is null, for whether [address] can
/// be paid. [first] and [second] are the bodies of the two answers, null for a request that failed or was
/// not made. [now] decides whether the invoice has expired.
LnurlJudgement judgeLnurl(String address, int? sats, String? first, String? second, Instant now) {
  final parsed = parseLnAddress(address);
  if (parsed == null) {
    return const LnurlJudgement(<String>[], failure: LnurlFailure(LnurlFailureCode.badAddress));
  }
  final firstUrl = lnurlPayEndpoint(parsed);
  // A null body is a request that failed. The URL is still named, so the caller knows what was asked.
  if (first == null) {
    return LnurlJudgement(<String>[firstUrl], failure: const LnurlFailure(LnurlFailureCode.unreachable));
  }
  final pay = decodeLnurlPayRequest(first);
  if (pay == null) {
    return LnurlJudgement(<String>[firstUrl], failure: const LnurlFailure(LnurlFailureCode.refused));
  }
  // No amount: the question was only whether the address can be paid.
  if (sats == null) return LnurlJudgement(<String>[firstUrl]);

  final terms = pay.terms;
  final amount = validateLnurlAmount(sats, minMsat: terms.minMsat, maxMsat: terms.maxMsat);
  final range = amount.failure;
  if (range != null) return LnurlJudgement(<String>[firstUrl], failure: range);

  final requests = <String>[firstUrl, pay.invoiceUrl(amount.amountMsat)];
  if (second == null) {
    return LnurlJudgement(requests, failure: const LnurlFailure(LnurlFailureCode.unreachable));
  }
  final answer = _readInvoice(second, amount.amountMsat, terms.metadata, now);
  if (answer.invoice != null) return LnurlJudgement(requests, invoice: answer.invoice);
  return LnurlJudgement(
    requests,
    failure: LnurlFailure(answer.refused ? LnurlFailureCode.refused : LnurlFailureCode.mismatch),
  );
}

/// Adapts [judgeLnurl] into a [LnurlStep] for [ResolveLightningInvoiceUseCase].
LnurlStep lnurlCodecStep(String address, int? sats, String? first, String? second, Instant now) {
  final judged = judgeLnurl(address, sats, first, second, now);
  return LnurlStep(requests: judged.requests, invoice: judged.invoice, failure: judged.failure);
}

/// The first URL asked for [normalizedAddress], an address as [parseLnAddress] returns it.
String lnurlPayEndpoint(String normalizedAddress) {
  final at = normalizedAddress.lastIndexOf('@');
  return 'https://${normalizedAddress.substring(at + 1)}/.well-known/lnurlp/${normalizedAddress.substring(0, at)}';
}

/// The first answer, when it is a pay request an invoice can be asked from.
final class LnurlPayRequest {
  const LnurlPayRequest._(this._callback, this.terms);

  /// The callback, split into its parts.
  final _Callback _callback;

  /// What the receiver takes.
  final LnurlPayTerms terms;

  /// The callback as checked: `https://` + host + path, then the query when it has items.
  String get callbackUrl => _callback.items.isEmpty ? _callback.base : '${_callback.base}?${_callback.items.join('&')}';

  /// The URL that asks the callback for an invoice of [amountMsat] millisatoshis. The first `amount` item
  /// is replaced and any later one is dropped: a wallet service reads one amount.
  String invoiceUrl(BigInt amountMsat) => _setAmount(_callback, amountMsat);
}

/// The pay request in the first answer [body], or null when it is not one that can be paid: over 64 KiB, not
/// a JSON object, an error, not a `payRequest`, a callback that may not be asked, bounds that are not whole
/// numbers from 1 up, or metadata over 8 KiB.
LnurlPayRequest? decodeLnurlPayRequest(String body) {
  final json = _jsonObject(body);
  if (json == null || _isErrorStatus(json['status'])) return null;
  final tag = json['tag'];
  final callbackText = json['callback'];
  final metadata = json['metadata'];
  if (tag != 'payRequest' || callbackText is! String || metadata is! String) return null;
  final callback = _parseCallback(callbackText);
  if (callback == null) return null;
  final min = _safeInteger(json['minSendable']);
  final max = _safeInteger(json['maxSendable']);
  if (min == null || max == null || min < 1 || min > max) return null;
  if (webUtf8Encode(metadata).length > _maxMetadataBytes) return null;
  return LnurlPayRequest._(callback, LnurlPayTerms(minMsat: min, maxMsat: max, metadata: metadata));
}

/// A JSON object, or null when [body] is over 64 KiB or is not one. An oversized body is not read.
Map<String, Object?>? _jsonObject(String body) {
  if (body.length > _maxBodyBytes || webUtf8Encode(body).length > _maxBodyBytes) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final out = <String, Object?>{};
  for (final entry in decoded.entries) {
    final key = entry.key;
    if (key is! String) return null;
    out[key] = entry.value as Object?;
  }
  return out;
}

bool _isErrorStatus(Object? status) => status is String && lowerAscii(status) == 'error';

/// Whole number inside the safe integer range, or null.
///
/// jsonDecode yields an int or a double depending on the target. The numeric value, not the Dart type,
/// is what the VM, dart2js and dart2wasm have to agree on.
int? _safeInteger(Object? value) {
  if (value is! num || value.isNaN || value.isInfinite) return null;
  if (value < -_maxSafeInteger || value > _maxSafeInteger) return null;
  if (value != value.truncate()) return null;
  return value.toInt();
}

typedef _InvoiceAnswer = ({bool refused, String? invoice});

/// The second answer. A string `pr` that is too long or is not the invoice asked for is a mismatch;
/// anything that is not a JSON object with a string `pr` is refused.
_InvoiceAnswer _readInvoice(String body, BigInt asked, String metadata, Instant now) {
  const refused = (refused: true, invoice: null);
  final json = _jsonObject(body);
  if (json == null || _isErrorStatus(json['status'])) return refused;
  final pr = json['pr'];
  if (pr is! String) return refused;
  return (refused: false, invoice: verifyLnurlInvoice(pr, askedMsat: asked, metadata: metadata, now: now));
}

/// `https://` + host + path + optional query, as written. The platform URL parser would still fetch a
/// trailing dot, an upper-case name, or a dot segment, so those are refused here.
final class _Callback {
  const _Callback(this.base, this.items);

  /// `https://host/path`, with no query.
  final String base;

  /// `name=value` items. Empty when the callback had no `?`.
  final List<String> items;
}

_Callback? _parseCallback(String raw) {
  const scheme = 'https://';
  if (!raw.startsWith(scheme)) return null;
  final rest = raw.substring(scheme.length);
  final queryAt = rest.indexOf('?');
  final head = queryAt < 0 ? rest : rest.substring(0, queryAt);
  final query = queryAt < 0 ? '' : rest.substring(queryAt + 1);
  final slash = head.indexOf('/');
  if (slash <= 0) return null;
  final host = head.substring(0, slash);
  final path = head.substring(slash);
  if (!isPublicHost(host) || !_validPath(path)) return null;
  // An empty query after `?` holds no items, as the URL standard reads it.
  if (query.isNotEmpty && !_validQuery(query)) return null;
  return _Callback(scheme + host + path, query.isEmpty ? const <String>[] : query.split('&'));
}

/// The first `amount` item is replaced and any later one is dropped: a wallet service reads one amount.
String _setAmount(_Callback callback, BigInt msat) {
  final amount = 'amount=$msat';
  if (callback.items.isEmpty) return '${callback.base}?$amount';
  final kept = <String>[];
  var replaced = false;
  for (final item in callback.items) {
    final name = item.substring(0, item.indexOf('='));
    if (name != 'amount') {
      kept.add(item);
    } else if (!replaced) {
      kept.add(amount);
      replaced = true;
    }
  }
  if (!replaced) kept.add(amount);
  return '${callback.base}?${kept.join('&')}';
}

bool _validPath(String path) {
  if (path.isEmpty || path.codeUnitAt(0) != 0x2f) return false;
  final segments = path.split('/');
  for (var i = 1; i < segments.length; i++) {
    final segment = segments[i];
    if (!_validSegment(segment) || _isDotSegment(segment)) return false;
  }
  return true;
}

bool _validSegment(String segment) {
  for (var i = 0; i < segment.length;) {
    final unit = segment.codeUnitAt(i);
    if (unit == 0x25) {
      if (i + 2 >= segment.length || !_isHex(segment.codeUnitAt(i + 1)) || !_isHex(segment.codeUnitAt(i + 2))) {
        return false;
      }
      i += 3;
    } else if (!_isPathChar(unit)) {
      return false;
    } else {
      i++;
    }
  }
  return true;
}

/// `.` or `..`, including a segment made only of dots and `%2e` / `%2E`.
bool _isDotSegment(String segment) {
  var dots = 0;
  for (var i = 0; i < segment.length;) {
    final unit = segment.codeUnitAt(i);
    if (unit == 0x2e) {
      dots++;
      i++;
      continue;
    }
    final encodedDot =
        i + 2 < segment.length &&
        unit == 0x25 &&
        segment.codeUnitAt(i + 1) == 0x32 &&
        (segment.codeUnitAt(i + 2) == 0x65 || segment.codeUnitAt(i + 2) == 0x45);
    if (!encodedDot) return false;
    dots++;
    i += 3;
  }
  return dots == 1 || dots == 2;
}

bool _validQuery(String query) {
  for (final item in query.split('&')) {
    if (item.isEmpty) return false;
    final eq = item.indexOf('=');
    if (eq <= 0 || item.indexOf('=', eq + 1) >= 0) return false;
    if (!_isQueryToken(item.substring(0, eq), allowEmpty: false)) return false;
    if (!_isQueryToken(item.substring(eq + 1), allowEmpty: true)) return false;
  }
  return true;
}

bool _isQueryToken(String text, {required bool allowEmpty}) {
  if (text.isEmpty) return allowEmpty;
  for (final unit in text.codeUnits) {
    if (!_isQueryChar(unit)) return false;
  }
  return true;
}

bool _isPathChar(int unit) {
  if (unit >= 0x30 && unit <= 0x39) return true;
  if (unit >= 0x41 && unit <= 0x5a) return true;
  if (unit >= 0x61 && unit <= 0x7a) return true;
  return switch (unit) {
    0x21 ||
    0x24 ||
    0x26 ||
    0x27 ||
    0x28 ||
    0x29 ||
    0x2a ||
    0x2b ||
    0x2c ||
    0x2d ||
    0x2e ||
    0x3a ||
    0x3b ||
    0x3d ||
    0x40 ||
    0x5f ||
    0x7e => true,
    _ => false,
  };
}

bool _isQueryChar(int unit) {
  if (unit >= 0x30 && unit <= 0x39) return true;
  if (unit >= 0x41 && unit <= 0x5a) return true;
  if (unit >= 0x61 && unit <= 0x7a) return true;
  return unit == 0x2e || unit == 0x5f || unit == 0x2a || unit == 0x2d;
}

bool _isHex(int unit) =>
    (unit >= 0x30 && unit <= 0x39) || (unit >= 0x41 && unit <= 0x46) || (unit >= 0x61 && unit <= 0x66);

const int _maxBodyBytes = 64 * 1024;
const int _maxMetadataBytes = 8 * 1024;

/// 2^53 − 1. A shift would not mean 53 bits on the web.
const int _maxSafeInteger = 9007199254740991;
