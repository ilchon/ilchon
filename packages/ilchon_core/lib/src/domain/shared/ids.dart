/// A counterparty public key represented by 64 lowercase hexadecimal characters.
extension type const PeerId(String hex) {}

/// An opaque room identifier.
extension type const RoomId(String value) {}

/// Whether [value] is nonempty lowercase ASCII hexadecimal text of the optional exact [length].
bool isLowerHex(String value, {int? length}) {
  if (value.isEmpty || (length != null && value.length != length)) return false;
  for (final unit in value.codeUnits) {
    final digit = unit >= 0x30 && unit <= 0x39;
    final lower = unit >= 0x61 && unit <= 0x66;
    if (!digit && !lower) return false;
  }
  return true;
}

/// Whether [value] consists of exactly 32 lowercase hexadecimal characters.
bool isHex32(String value) => isLowerHex(value, length: 32);

/// Whether [value] consists of exactly 64 lowercase hexadecimal characters.
bool isHex64(String value) => isLowerHex(value, length: 64);
