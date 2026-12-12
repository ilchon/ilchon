import '../shared/ascii.dart';
import '../shared/web_text.dart';
import 'host.dart';

/// The lightning address [text] spells (ASCII-folded, trimmed, lower-cased), or null when it is not one that may be
/// asked: malformed, an IP address, or a name that only exists on a private network.
String? parseLnAddress(String text) {
  final address = lowerAscii(trimWhitespace(foldAscii(text)));
  if (!_isVisibleAscii(address)) return null;
  final at = address.indexOf('@');
  if (at <= 0 || at != address.lastIndexOf('@') || at == address.length - 1) return null;
  final user = address.substring(0, at);
  // `.` and `..` would leave the `/.well-known/lnurlp/` path.
  if (!_user.hasMatch(user) || user == '.' || user == '..') return null;
  if (!isPublicHost(address.substring(at + 1))) return null;
  return address;
}

bool _isVisibleAscii(String text) {
  if (text.isEmpty) return false;
  for (final unit in text.codeUnits) {
    if (unit < 0x21 || unit > 0x7e) return false;
  }
  return true;
}

final RegExp _user = RegExp(r'^[a-z0-9._+-]{1,64}$');
