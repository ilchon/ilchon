import 'package:blockchain_utils/encoding/base58/base58.dart';
import 'package:blockchain_utils/encoding/bech32/bech32.dart';

/// The two checksums of the bech32 family: BIP-173 (bech32) and BIP-350 (bech32m).
enum Bech32Checksum {
  /// BIP-173: segwit version 0 addresses and BOLT11 invoices.
  bech32(Bech32Encodings.bech32),

  /// BIP-350: segwit version 1 and later.
  bech32m(Bech32Encodings.bech32m);

  const Bech32Checksum(this._encoding);

  final Bech32Encodings _encoding;
}

/// A decoded bech32 string: the human-readable part (lower case) and the 5-bit data words before the checksum.
typedef Bech32Data = ({String prefix, List<int> words});

/// Decodes [text] with [checksum], or returns null when it is not a valid string of that kind.
Bech32Data? decodeBech32(String text, Bech32Checksum checksum, {int? maxLength = 90}) {
  if (text.length < 8 || (maxLength != null && text.length > maxLength)) return null;
  // Validate the original characters before the library lowercases them.
  if (text.codeUnits.any((unit) => unit < 0x21 || unit > 0x7e)) return null;

  try {
    final (prefix, words) = Bech32DecoderBase.decodeBech32(
      text,
      Bech32Const.separator,
      Bech32Const.checksumStrLen,
      (prefix, words) => Bech32Utils.verifyChecksum(prefix, words, checksum._encoding),
    );
    return (prefix: prefix, words: words);
  } on Exception {
    return null;
  }
}

/// Regroups 5-bit [words] into bytes, or returns null for noncanonical padding.
List<int>? bytesFromWords(List<int> words) {
  try {
    return Bech32BaseUtils.convertFromBase32(words);
  } on Exception {
    return null;
  }
}

/// Decodes base58check [text] and returns the payload, or null for invalid input.
List<int>? decodeBase58Check(String text) {
  try {
    return Base58Decoder.decodeWithChecksum(text);
  } on Exception {
    return null;
  }
}
