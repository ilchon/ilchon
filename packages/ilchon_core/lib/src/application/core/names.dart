import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../../domain/shared/web_text.dart';

/// Normalizes a typed contact name before applying its stored length limit.
String cleanCoreName(String input) {
  final cleaned = String.fromCharCodes(
    unorm
        .nfc(input)
        .runes
        .where(
          (c) =>
              !(c <= 0x1f ||
                  c >= 0x7f && c <= 0x9f ||
                  c == 0x61c ||
                  c == 0x200e ||
                  c == 0x200f ||
                  c >= 0x202a && c <= 0x202e ||
                  c >= 0x2066 && c <= 0x2069 ||
                  c >= 0x200b && c <= 0x200d ||
                  c == 0x2060 ||
                  c == 0xfeff),
        ),
  );
  return cutUtf16(cleaned.trim(), 40);
}
