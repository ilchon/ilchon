/// The connect QR and the life of a scan.
library;

import 'dart:convert';

import '../shared/ids.dart';
import '../shared/web_text.dart';

/// What a connect QR carries. Its version is always 2.
final class ConnectPayload {
  /// The values as given; they are not checked here.
  const ConnectPayload({required this.pk, required this.code, required this.exp, required this.kp});

  /// The public key of the person who shows the QR: 64 lowercase hex characters.
  final String pk;

  /// A code for one use: 32 lowercase hex characters.
  final String code;

  /// Unix milliseconds after which a scanner must not accept the QR. Any finite number is read.
  final num exp;

  /// The KeyPackage reference of the person who shows the QR: 64 lowercase hex characters.
  final String kp;
}

const String _prefix = 'ilchon:';

/// The 64 characters of base64url, in value order. `+`, `/` and `=` are not in a connect QR.
const String _base64UrlAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

/// The QR text of [payload]: `ilchon:` followed by the unpadded base64url of the JSON object with the keys
/// `v`, `pk`, `code`, `exp` and `kp`, in that order.
String encodeConnectPayload(ConnectPayload payload) {
  final json =
      '{"v":2,"pk":${jsJsonString(payload.pk)},"code":${jsJsonString(payload.code)},"exp":${jsNumberText(payload.exp.toDouble())},"kp":${jsJsonString(payload.kp)}}';
  return '$_prefix${base64Url.encode(_latin1Bytes(json)).replaceAll('=', '')}';
}

/// The payload of a scanned or pasted [text], or null when it is not a connect QR of version 2.
/// Whitespace around the text is ignored. The body after `ilchon:` is 1 to 1024 base64url characters
/// holding a JSON object whose `v` is 2, whose `pk`, `code` and `kp` are lowercase hex of their length
/// and whose `exp` is a finite number. Other keys are ignored. Whether `exp` has passed is not checked.
ConnectPayload? decodeConnectPayload(String text) {
  final trimmed = trimJsWhitespace(text);
  if (!trimmed.startsWith(_prefix)) return null;
  final body = trimmed.substring(_prefix.length);
  if (body.isEmpty || body.length > 1024 || !_isBase64Url(body)) return null;

  final parsed = _parseBody(body);
  if (parsed is! Map<String, dynamic>) return null;

  final version = parsed['v'];
  final pk = parsed['pk'];
  final code = parsed['code'];
  final exp = parsed['exp'];
  final kp = parsed['kp'];
  // JavaScript's `2.0 === 2`. On the VM a JSON `2.0` is a double, so an `int` test would reject it
  // (`1.0 is int` is true only on the web).
  if (version is! num || version != 2) return null;
  if (pk is! String || !isHex64(pk)) return null;
  if (code is! String || !isHex32(code)) return null;
  // `1e400` is Infinity in both parsers. Dart yields Infinity instead of throwing, so finiteness is
  // checked on the value. A `NaN` or `Infinity` literal fails the parse and comes back null.
  if (exp is! num || !exp.isFinite) return null;
  if (kp is! String || !isHex64(kp)) return null;
  return ConnectPayload(pk: pk, code: code, exp: exp, kp: kp);
}

/// How long a scan of someone already connected lives, for a pairing window of [pairWindow]:
/// twice the window and one minute more.
Duration holderScanTtl(Duration pairWindow) => pairWindow * 2 + const Duration(minutes: 1);

/// The bytes of [text] as `btoa` reads them: one byte per code unit.
///
/// A code unit above 255 makes `btoa` throw. UTF-8 would split U+0080–U+00FF into two bytes, and
/// [decodeConnectPayload] reads those bytes back as single code units.
List<int> _latin1Bytes(String text) {
  final bytes = List<int>.filled(text.length, 0);
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit > 0xff) throw FormatException('code unit above Latin-1: U+${unit.toRadixString(16)}');
    bytes[i] = unit;
  }
  return bytes;
}

/// The JSON value carried by [body], or null when the base64 or the JSON cannot be read.
///
/// `atob` yields one code unit per byte. Decoding the bytes as UTF-8 would reject a value that is not
/// UTF-8, and a scan still reads that text when the bytes sit in a field that is ignored.
Object? _parseBody(String body) {
  try {
    return jsonDecode(String.fromCharCodes(_decodeBase64Url(body)));
  } on FormatException {
    return null;
  }
}

/// The bytes of unpadded base64url [body].
///
/// The decoder in `dart:convert` rejects a non-zero unused bit in the final character, and it requires
/// padding. `atob` ignores that bit and accepts a missing pad, so the bit is cleared and the pad is added.
List<int> _decodeBase64Url(String body) => base64Url.decode(base64Url.normalize(_clearUnusedBits(body)));

/// [body] with the unused bits of its last character set to zero.
///
/// Two characters encode 12 bits, so the last one has four unused bits (keep its top two). Three encode
/// 18 bits, so the last one has two unused bits (keep its top four). A multiple of four has no unused
/// bits, and a length of 1 mod 4 is not base64.
String _clearUnusedBits(String body) {
  final rest = body.length % 4;
  if (rest == 0 || rest == 1) return body;
  final last = _base64UrlValue(body.codeUnitAt(body.length - 1));
  final kept = last & (rest == 2 ? 0x30 : 0x3c);
  if (kept == last) return body;
  return '${body.substring(0, body.length - 1)}${_base64UrlAlphabet[kept]}';
}

/// The 6-bit value of a base64url character, or -1.
///
/// `+` and `/` are rejected here even though `atob` would accept them: the QR alphabet is the URL-safe
/// set only, checked before decoding.
int _base64UrlValue(int unit) {
  if (unit >= 0x41 && unit <= 0x5a) return unit - 0x41;
  if (unit >= 0x61 && unit <= 0x7a) return unit - 0x61 + 26;
  if (unit >= 0x30 && unit <= 0x39) return unit - 0x30 + 52;
  if (unit == 0x2d) return 62;
  if (unit == 0x5f) return 63;
  return -1;
}

/// Whether every character of [body] is in the base64url alphabet.
bool _isBase64Url(String body) => body.codeUnits.every((unit) => _base64UrlValue(unit) >= 0);
