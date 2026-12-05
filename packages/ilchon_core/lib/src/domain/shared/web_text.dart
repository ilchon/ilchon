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
