/// Text rules of the web platform that data exchanged between devices depends on: both sides must write the
/// same characters and bytes for the same value.
///
/// ```dart
/// final line = '{"n":${jsNumberText(1e21)},"s":${jsJsonString('a\nb')}}'; // {"n":1e+21,"s":"a\nb"}
/// final bytes = webUtf8Encode(line);
/// final shown = cutUtf16('hi \u{1F600}', 4); // 'hi ', not half of the emoji
/// ```
library;

import 'dart:convert';
import 'dart:typed_data';

final _whitespace = RegExp(r'\s+');
final _lastNonWhitespace = RegExp(r'\S\s*$');

/// Trims ECMAScript whitespace, which includes U+FEFF and excludes U+0085 on all targets.
String trimWhitespace(String text) {
  final last = _lastNonWhitespace.firstMatch(text);
  if (last == null) return '';
  return text.substring(_whitespace.matchAsPrefix(text)?.end ?? 0, last.start + 1);
}

/// Splits at runs of ECMAScript whitespace. Retaining separators gives back the original text when joined.
List<String> splitAtWhitespace(String text, {bool keepSeparators = false}) {
  if (!keepSeparators) return text.split(_whitespace);
  final parts = <String>[];
  var start = 0;
  for (final separator in _whitespace.allMatches(text)) {
    parts.add(text.substring(start, separator.start));
    parts.add(separator.group(0)!);
    start = separator.end;
  }
  parts.add(text.substring(start));
  return parts;
}

/// [n] written as JavaScript's `String(n)` writes it: `1` for `1.0`, `0` for `-0.0`, `1e+21`, `1e-7`.
String jsNumberText(double n) {
  if (n == 0) return '0';
  final text = n.toString();
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

/// [s] as a quoted JSON string, written as JavaScript's `JSON.stringify(s)` writes it.
String jsJsonString(String s) => jsonEncode(s);

/// The UTF-8 bytes of [s] as the web's `TextEncoder` gives them: a surrogate without its pair becomes U+FFFD.
Uint8List webUtf8Encode(String s) => utf8.encode(s);

/// The first [max] UTF-16 units of [s], one unit shorter when they would end in a high surrogate without its
/// pair, also when [max] reaches past the end of [s]. [max] is not negative.
String cutUtf16(String s, int max) {
  var end = max < 0 ? (s.length + max).clamp(0, s.length) : max.clamp(0, s.length);
  if (end > 0) {
    final last = s.codeUnitAt(end - 1);
    if (last >= 0xd800 && last <= 0xdbff) end--;
  }
  return s.substring(0, end);
}

/// Whether [unit] is whitespace matched by ECMAScript `String.prototype.trim` and `\s`.
bool isJsWhitespaceUnit(int unit) => switch (unit) {
  0x09 || 0x0a || 0x0b || 0x0c || 0x0d || 0x20 || 0xa0 || 0x1680 => true,
  0x2028 || 0x2029 || 0x202f || 0x205f || 0x3000 || 0xfeff => true,
  _ => unit >= 0x2000 && unit <= 0x200a,
};

/// Trims leading and trailing ECMAScript whitespace from [text].
String trimJsWhitespace(String text) {
  var start = 0;
  var end = text.length;
  while (start < end && isJsWhitespaceUnit(text.codeUnitAt(start))) {
    start++;
  }
  while (end > start && isJsWhitespaceUnit(text.codeUnitAt(end - 1))) {
    end--;
  }
  return text.substring(start, end);
}
