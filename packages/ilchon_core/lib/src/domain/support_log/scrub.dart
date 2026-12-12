import '../shared/web_text.dart';

/// Maximum characters retained for one support-log line.
const int supportLogMaxLineLength = 240;

/// Maximum characters retained for an error message.
const int supportLogMaxErrorLength = 120;

const String _hole = '\uE000';
final RegExp _bech32 = RegExp(
  r'(?<![A-Za-z0-9])(?:(?:nsec|npub|nprofile|nevent|naddr|note|ncryptsec|lnurl|bcrt|bc|tb)1|ln(?:bcrt|tbs|tb|bc)\d*[munp]?1)[02-9ac-hj-np-z]{6,}',
  caseSensitive: false,
);
final RegExp _qr = RegExp(r'ilchon:[A-Za-z0-9_-]{20,}={0,2}');
final RegExp _websocketUrl = RegExp(r'''wss?://[^\s"'<>()]+''', caseSensitive: false);
final RegExp _httpUrl = RegExp(r'''https?://[^\s"'<>()]+''', caseSensitive: false);
final RegExp _address = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}');
final RegExp _base58 = RegExp(r'\b[123mn][1-9A-HJ-NP-Za-km-z]{25,34}\b');
final RegExp _base64 = RegExp(r'[A-Za-z0-9_-]{32,}={0,2}');
final RegExp _hex = RegExp(r'[0-9a-fA-F]{8,}');
final RegExp _numberGroup = RegExp(r'\d+(?:[.,-]\d+)+');
final RegExp _number = RegExp(r'\d{3,}');
final RegExp _words = RegExp(
  r'(?<![A-Za-z])(?:\d{1,2}[.)]\s*)?[A-Za-z]{3,8}(?:\s+(?:\d{1,2}[.)]\s*)?[A-Za-z]{3,8}){7,}(?![A-Za-z])',
);
final RegExp _hostBech32 = RegExp(
  r'(?<![A-Za-z0-9])(?:(?:nsec|npub|nprofile|nevent|naddr|note|ncryptsec|lnurl|bcrt|bc|tb)1|ln(?:bcrt|tbs|tb|bc)\d*[munp]?1)[02-9ac-hj-np-z]{6,}',
  caseSensitive: false,
);
final RegExp _hostHex = RegExp(r'[0-9a-fA-F]{8,}');

/// Returns a safe relay label without user info, path, query, or fragment.
String relayLabel(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return '<relay>';
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'ws' && scheme != 'wss') return '<relay>';

  var host = uri.host.toLowerCase();
  if (host.contains(':') && !host.startsWith('[')) host = '[$host]';
  host = host.replaceAll(_hostBech32, '<redacted>').replaceAll(_hostHex, '<hex>');
  final port = uri.hasPort && !((scheme == 'ws' && uri.port == 80) || (scheme == 'wss' && uri.port == 443))
      ? ':${uri.port}'
      : '';
  return '$scheme://$host$port';
}

/// Redacts sensitive values, controls line length, and optionally preserves numeric versions.
String scrubSupportText(String text, {bool scrubDigits = true, int maxLength = supportLogMaxLineLength}) {
  final held = <String>[];
  var result = text;

  String hold(String replacement) {
    held.add(replacement);
    final codeUnit = 0xE001 + held.length - 1;
    return '$_hole${String.fromCharCode(codeUnit)}$_hole';
  }

  result = result.replaceAllMapped(_websocketUrl, (match) => hold(relayLabel(match[0]!)));
  result = result.replaceAllMapped(_httpUrl, (_) => hold('<url>'));
  result = result.replaceAllMapped(_bech32, (_) => hold('<redacted>'));
  result = result.replaceAllMapped(_qr, (_) => hold('<redacted>'));
  result = result.replaceAllMapped(_address, (_) => hold('<address>'));
  result = result.replaceAllMapped(_base58, (_) => hold('<redacted>'));
  result = result.replaceAllMapped(_base64, (_) => hold('<b64>'));
  result = result.replaceAllMapped(_hex, (_) => hold('<hex>'));
  if (scrubDigits) {
    result = result.replaceAllMapped(_numberGroup, (_) => hold('<num>'));
    result = result.replaceAllMapped(_number, (_) => hold('<num>'));
  }
  result = result.replaceAllMapped(_words, (_) => hold('<words>'));
  for (var index = 0; index < held.length; index++) {
    final token = '$_hole${String.fromCharCode(0xE001 + index)}$_hole';
    result = result.replaceAll(token, held[index]);
  }
  result = result.replaceAll(RegExp(r'[\u0000-\u001f\u007f]+'), ' ');
  if (maxLength <= 0) return '';
  if (result.length <= maxLength) return result;
  return '${cutUtf16(result, maxLength - 1)}…';
}
