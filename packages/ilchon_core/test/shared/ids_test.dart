@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/shared/ids.dart';
import 'package:ilchon_core/src/domain/shared/web_text.dart';
import 'package:test/test.dart';

void main() {
  const hex32 = '0123456789abcdef0123456789abcdef';
  const hex64 = '$hex32$hex32';

  test('identifiers preserve their string representations', () {
    const peer = PeerId(hex64);
    const room = RoomId('room:42');
    expect(peer.hex, hex64);
    expect(peer, const PeerId(hex64));
    expect(room.value, 'room:42');
    expect(room, const RoomId('room:42'));
  });

  test('isLowerHex accepts only nonempty lowercase ASCII hex of the requested length', () {
    expect(isLowerHex(''), isFalse);
    expect(isLowerHex('', length: 0), isFalse);
    expect(isLowerHex('abc012'), isTrue);
    expect(isLowerHex('f'), isTrue);
    expect(isLowerHex('abC'), isFalse);
    expect(isLowerHex('abg'), isFalse);
    expect(isLowerHex('０'), isFalse);
    expect(isLowerHex('abc', length: 3), isTrue);
    expect(isLowerHex('abc', length: 2), isFalse);
    expect(isLowerHex('abc', length: 4), isFalse);
  });

  test('isHex32 and isHex64 require the exact canonical length', () {
    expect(isHex32(hex32), isTrue);
    expect(isHex32(hex64), isFalse);
    expect(isHex32(hex32.toUpperCase()), isFalse);
    expect(isHex64(hex64), isTrue);
    expect(isHex64(hex32), isFalse);
    expect(isHex64('${hex64.substring(1)}g'), isFalse);
  });

  test('isJsWhitespaceUnit uses ECMAScript whitespace', () {
    for (final unit in [0x09, 0x0d, 0x00a0, 0x1680, 0x2000, 0x200a, 0x2028, 0x3000, 0xfeff]) {
      expect(isJsWhitespaceUnit(unit), isTrue, reason: 'code unit $unit');
    }
    for (final unit in [0x0085, 0x180e, 0x200b]) {
      expect(isJsWhitespaceUnit(unit), isFalse, reason: 'code unit $unit');
    }
  });

  test('trimJsWhitespace removes only ECMAScript whitespace at the edges', () {
    expect(trimJsWhitespace(''), '');
    expect(trimJsWhitespace('\uFEFF\u00A0\u3000'), '');
    expect(trimJsWhitespace('\uFEFF\u3000a\u00A0b\u2029\n'), 'a\u00A0b');
    expect(trimJsWhitespace(' \u0085\u180Ea\u200B '), '\u0085\u180Ea\u200B');
  });
}
