import 'codec.dart';
import 'messages.dart';

/// The [escapedLen] of a padded [OfferMsg], [Withdraw] or [Done], and of a [Reads] that fits in it.
const int padLen = 384;

/// The [escapedLen] bucket size for a padded [Chat], sized to cover typical messages, addresses and invoices.
const int _chatPadUnit = 1536;

/// How many bytes [content] takes as the body of a JSON string, which is how the encryption layer carries
/// it: `"`, `\` and the control characters with a short escape (backspace, form feed, line feed, carriage
/// return, tab) take 2, the other characters below U+0020 take 6, and every other character its UTF-8
/// bytes. [content] holds no unpaired surrogate, as nothing [encodeWire] writes does.
int escapedLen(String content) {
  var total = 0;
  for (final rune in content.runes) {
    if (rune == 0x22 || rune == 0x5c) {
      total += 2;
    } else if (rune < 0x20) {
      total += switch (rune) {
        0x08 || 0x09 || 0x0a || 0x0c || 0x0d => 2,
        _ => 6,
      };
    } else if (rune <= 0x7f) {
      total += 1;
    } else if (rune <= 0x7ff) {
      total += 2;
    } else if (rune <= 0xffff) {
      total += 3;
    } else {
      total += 4;
    }
  }
  return total;
}

/// The text to send for [m]: `encodeWire(m)` followed by spaces, so that its [escapedLen] is
/// - [padLen] for [OfferMsg], [Withdraw] and [Done],
/// - the smallest multiple of [padLen] that holds it for [Reads],
/// - the smallest multiple of 1536 that holds it for [Chat].
///
/// A [Hello] is not padded.
String padWire(WireMessage m) => switch (m) {
  Hello() => encodeWire(m),
  OfferMsg() || Withdraw() || Done() => padNotice(encodeWire(m)),
  Reads() => _padToMultiple(encodeWire(m), padLen),
  Chat() => _padToMultiple(encodeWire(m), _chatPadUnit),
  UnknownWire() => throw ArgumentError.value(m, 'm', 'cannot pad an unknown wire message'),
};

/// [encoded], the text of an offer, a withdrawal or a completed trade, followed by spaces until its
/// [escapedLen] is [padLen]. Throws an [ArgumentError] when it is already longer: a notice is never cut
/// short.
String padNotice(String encoded) {
  final len = escapedLen(encoded);
  if (len > padLen) {
    throw ArgumentError.value(encoded, 'encoded', 'escaped length $len exceeds $padLen');
  }
  return len == padLen ? encoded : '$encoded${' ' * (padLen - len)}';
}

/// Appends ASCII spaces so [encoded]'s [escapedLen] reaches the smallest multiple of [unit] that fits it.
String _padToMultiple(String encoded, int unit) {
  final len = escapedLen(encoded);
  final rem = len % unit;
  if (rem == 0) return encoded;
  return '$encoded${' ' * (unit - rem)}';
}
