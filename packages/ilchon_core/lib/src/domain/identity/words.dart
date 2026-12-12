/// Reading the 12 words from text. No function here puts the text or a word into an error.
library;

import 'dart:typed_data';

import 'package:blockchain_utils/protocol/bip/bip/bip39/bip39.dart';

import '../shared/ascii.dart';
import '../shared/web_text.dart';

/// What a restore field reports: how many words there are, and the positions, counted from 1, of the
/// words that are not in the English list.
typedef WordProblems = ({int count, List<int> unknown});

const int _wordCount = 12;

final _englishWords = Bip39Languages.english.wordList;
final _wordSet = _englishWords.toSet();
final _validator = Bip39MnemonicValidator(Bip39Languages.english);
final _encoder = Bip39MnemonicEncoder(Bip39Languages.english);

/// The pieces of [text] after folding, lower-casing and cutting at white space.
///
/// [stripNumbers] removes one leading list number (`1.`, `2)`). [normalizeWords] does that once.
/// [Mnemonic.parse] leaves it false: doing it again turns `2.leader` into `leader`, and TS
/// `secretFromMnemonic` rejects that phrase.
List<String> _pieces(String text, {bool stripNumbers = true}) {
  final pieces = <String>[];
  for (final raw in splitAtWhitespace(lowerAscii(foldAscii(text)))) {
    final piece = stripNumbers ? _dropLeadingNumber(raw) : raw;
    if (piece.isEmpty || _isDigits(piece)) continue;
    pieces.add(piece);
  }
  return pieces;
}

bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

bool _isDigits(String s) => s.isNotEmpty && s.codeUnits.every(_isDigit);

String _dropLeadingNumber(String piece) {
  var i = 0;
  while (i < piece.length && _isDigit(piece.codeUnitAt(i))) {
    i++;
  }
  if (i == 0 || i >= piece.length) return piece;
  final mark = piece.codeUnitAt(i);
  return mark == 0x2e || mark == 0x29 ? piece.substring(i + 1) : piece;
}

/// [text] as words one space apart, without checking them. A character outside ASCII whose compatibility
/// decomposition is all ASCII (a full-width letter, an ideographic space) is replaced by it; every other
/// character is kept, not decomposed. Letters are lower-cased, and list numbers (`1.`, `2)`, a number on
/// its own) are dropped.
String normalizeWords(String text) => _pieces(text).join(' ');

/// The word count and the unlisted words of [text] after [normalizeWords].
WordProblems wordProblems(String text) {
  final pieces = _pieces(text);
  return (
    count: pieces.length,
    unknown: [
      for (var i = 0; i < pieces.length; i++)
        if (!_wordSet.contains(pieces[i])) i + 1,
    ],
  );
}

bool _checksumMatches(List<String> words) {
  final mnemonic = Bip39Mnemonic.fromList(words);
  try {
    return _validator.isValid(mnemonic);
  } finally {
    mnemonic.dispose();
  }
}

/// Whether [text], after [normalizeWords], is exactly 12 words of the English list with a right checksum.
/// A longer BIP-39 phrase is not accepted.
bool validate(String text) {
  final words = _pieces(text);
  return words.length == _wordCount && words.every(_wordSet.contains) && _checksumMatches(words);
}

/// False only when [text], after [normalizeWords], is exactly 12 words of the English list whose checksum
/// is wrong. A wrong word count and an unlisted word give true: [wordProblems] reports those.
bool checksumOk(String text) {
  final words = _pieces(text);
  if (words.length != _wordCount || !words.every(_wordSet.contains)) return true;
  return _checksumMatches(words);
}

/// The English list words that start with [prefix], in list order. Empty when [prefix] is shorter than two
/// characters. The prefix is lower-cased as ASCII first.
List<String> suggestWords(String prefix) {
  if (prefix.length < 2) return const [];
  final lowered = lowerAscii(prefix);
  return [
    for (final word in _englishWords)
      if (word.startsWith(lowered)) word,
  ];
}

/// Whether [word] is in the English list, exactly as written.
bool isValidWord(String word) => _wordSet.contains(word);

/// The pieces of [text] cut at U+0020 only, as written, when there are exactly 12; otherwise null. Nothing is
/// lower-cased or stripped of numbers, and a text of any other shape fills no field.
List<String>? splitPasted(String text) {
  final pieces = text.split(' ').where((piece) => piece.isNotEmpty).toList();
  return pieces.length == _wordCount ? pieces : null;
}

/// Twelve listed words with a right checksum.
final class Mnemonic {
  Mnemonic._(List<String> words) : _words = List<String>.unmodifiable(words);

  /// The 12 listed words of [text] with a right checksum, or null.
  ///
  /// Folding, lower case, white space and a number standing alone are applied here. A list number
  /// (`1.`, `2)`) is not: [normalizeWords] removes one, and this does not remove another. So
  /// `Mnemonic.parse(normalizeWords('1.2.leader …'))` is null, the same as TS `secretFromMnemonic`.
  static Mnemonic? parse(String text) {
    // One list number was already removed by normalizeWords. Removing another accepts 1.2.leader.
    final words = _pieces(text, stripNumbers: false);
    if (words.length != _wordCount || !words.every(_wordSet.contains) || !_checksumMatches(words)) return null;
    return Mnemonic._(words);
  }

  /// The 12 words that encode the 16 bytes of [entropy].
  factory Mnemonic.fromEntropy(Uint8List entropy) {
    if (entropy.length != 16) throw ArgumentError.value(entropy.length, 'entropy.length', 'must be 16 bytes');
    final mnemonic = _encoder.encode(entropy);
    try {
      return Mnemonic._(mnemonic.toList());
    } finally {
      mnemonic.dispose();
    }
  }

  /// The 12 words in order. The list cannot be changed.
  List<String> get words => _words;

  /// A redacted description safe to include in logs.
  @override
  String toString() => 'Mnemonic(<redacted>)';

  final List<String> _words;
}
