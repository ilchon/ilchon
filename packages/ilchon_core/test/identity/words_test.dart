@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:blockchain_utils/protocol/bip/bip/bip39/bip39.dart';
import 'package:crypto/crypto.dart';
import 'package:ilchon_core/src/domain/identity/identity.dart';
import 'package:test/test.dart';

const _words = 'leader monkey parrot ring guide accident before fence cannon height naive bean';
const _stacked = '1.2.leader monkey parrot ring guide accident before fence cannon height naive bean';

String _numbered(String mark, String separator) {
  final parts = _words.split(' ');
  return [for (var i = 0; i < parts.length; i++) '${i + 1}$mark${parts[i]}'].join(separator);
}

void _staysTwelve(List<String> words) {
  final before = words.join(' ');
  expect(() => words.removeLast(), throwsUnsupportedError);
  expect(() => words.add('abandon'), throwsUnsupportedError);
  expect(() => words[0] = 'abandon', throwsUnsupportedError);
  expect(words, hasLength(12));
  expect(words.join(' '), before);
}

void main() {
  test('the English word list matches the canonical BIP-39 list in order', () {
    final words = Bip39Languages.english.wordList;
    expect(words, hasLength(2048));
    expect(
      sha256.convert(utf8.encode('${words.join('\n')}\n')).toString(),
      '2f5eed53a4727b4bf8880d8f3f199efc90e58503646d9ff8eff3a2ed3b24dbda',
    );
  });

  test('a stacked list number is removed once and does not become a mnemonic', () {
    final once = normalizeWords(_stacked);
    expect(once, '2.leader monkey parrot ring guide accident before fence cannon height naive bean');
    expect(normalizeWords(once), _words);
    expect(Mnemonic.parse(once), isNull);
    expect(Mnemonic.parse(_stacked), isNull);
    expect(validate(_stacked), isFalse);
    expect(wordProblems(_stacked).count, 12);
    expect(wordProblems(_stacked).unknown, [1]);
  });

  test('one list number is removed by normalizeWords and those words parse', () {
    for (final raw in [_numbered('. ', ' '), _numbered('.', '\n'), _numbered(') ', ' ')]) {
      expect(normalizeWords(raw), _words, reason: raw);
      final parsed = Mnemonic.parse(normalizeWords(raw));
      expect(parsed, isNotNull, reason: raw);
      expect(parsed!.words, _words.split(' '), reason: raw);
      expect(validate(raw), isTrue, reason: raw);
    }
  });

  test('the word list of a mnemonic cannot be changed', () {
    final parsed = Mnemonic.parse(_words)!;
    expect(parsed.words, _words.split(' '));
    _staysTwelve(parsed.words);

    final made = Mnemonic.fromEntropy(Uint8List(16));
    expect(validate(made.words.join(' ')), isTrue);
    _staysTwelve(made.words);
  });

  test('Mnemonic.parse checks word count and checksum', () {
    const badChecksum = 'leader monkey parrot ring guide accident before fence cannon height naive beauty';
    expect(Mnemonic.parse(badChecksum), isNull);
    expect(validate(badChecksum), isFalse);
    expect(checksumOk(badChecksum), isFalse);

    final twentyFour = '${'abandon ' * 23}art';
    expect(Mnemonic.parse(twentyFour), isNull);
    expect(validate(twentyFour), isFalse);
    expect(checksumOk(twentyFour), isTrue);

    const unknown = 'notaword monkey parrot ring guide accident before fence cannon height naive bean';
    expect(Mnemonic.parse(unknown), isNull);
    expect(validate(unknown), isFalse);
    expect(checksumOk(unknown), isTrue);
    expect(wordProblems(unknown).count, 12);
    expect(wordProblems(unknown).unknown, [1]);

    const eleven = 'leader monkey parrot ring guide accident before fence cannon height naive';
    expect(Mnemonic.parse(eleven), isNull);
    expect(validate(eleven), isFalse);
    expect(wordProblems(eleven).count, 11);
  });

  test('Mnemonic.parse folds, lower-cases, splits white space and drops standalone digits, not list numbers', () {
    const mixed = 'LEADER  Monkey\tparrot\nring guide accident before fence cannon height naive bean';
    expect(Mnemonic.parse(mixed)!.words, _words.split(' '));

    const fullwidth = '\uff4ceader monkey parrot ring guide accident before fence cannon height naive bean';
    final folded = Mnemonic.parse(fullwidth);
    expect(folded, isNotNull);
    expect(folded!.words.first, 'leader');

    const standaloneDigits =
        '1 leader 2 monkey 3 parrot 4 ring 5 guide 6 accident 7 before 8 fence 9 cannon 10 height 11 naive 12 bean';
    expect(Mnemonic.parse(standaloneDigits), isNotNull);

    final numbered = _numbered('. ', ' ');
    expect(Mnemonic.parse(numbered), isNull);
    expect(Mnemonic.parse(normalizeWords(numbered)), isNotNull);
  });

  test('Mnemonic.fromEntropy matches BIP-39 vectors and rejects other lengths', () {
    const vectors = <(int, String)>[
      (0x00, 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about'),
      (0x7f, 'legal winner thank year wave sausage worth useful legal winner thank yellow'),
      (0x80, 'letter advice cage absurd amount doctor acoustic avoid letter advice cage above'),
      (0xff, 'zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo wrong'),
    ];
    for (final (byte, expected) in vectors) {
      final entropy = Uint8List(16)..fillRange(0, 16, byte);
      final mnemonic = Mnemonic.fromEntropy(entropy);
      final phrase = mnemonic.words.join(' ');
      expect(phrase, expected);
      expect(Mnemonic.parse(phrase)?.words, mnemonic.words);
    }

    for (final length in [15, 17, 32, 0]) {
      expect(() => Mnemonic.fromEntropy(Uint8List(length)), throwsArgumentError);
    }
  });

  test('Mnemonic.toString does not leak any of its words', () {
    for (final mnemonic in [Mnemonic.parse(_words)!, Mnemonic.fromEntropy(Uint8List(16))]) {
      final asString = mnemonic.toString();
      final interpolated = '$mnemonic';
      for (final word in mnemonic.words) {
        expect(asString.contains(word), isFalse, reason: word);
        expect(interpolated.contains(word), isFalse, reason: word);
      }
    }
  });

  test('parenthesis list numbers and step order in normalizeWords', () {
    const stackedParen = '1)2)leader monkey parrot ring guide accident before fence cannon height naive bean';
    expect(
      normalizeWords(stackedParen),
      '2)leader monkey parrot ring guide accident before fence cannon height naive bean',
    );
    expect(validate(stackedParen), isFalse);

    const mixedStacked = '1.2)leader monkey parrot ring guide accident before fence cannon height naive bean';
    expect(normalizeWords(mixedStacked).split(' ').first, '2)leader');
    expect(validate(mixedStacked), isFalse);

    final parenAttached = _numbered(')', ' ');
    expect(normalizeWords(parenAttached), _words);
    expect(validate(parenAttached), isTrue);

    const dotDigits = '1.2 leader monkey parrot ring guide accident before fence cannon height naive bean';
    expect(normalizeWords(dotDigits), _words);
    expect(validate(dotDigits), isTrue);

    const twoDigitAttached = 'leader monkey parrot ring guide accident before fence cannon 10.height naive bean';
    expect(normalizeWords(twoDigitAttached), _words);
    expect(normalizeWords(_numbered('.', ' ')), _words);
  });

  test('suggestWords matches case-insensitive prefixes of length two or more', () {
    final upper = suggestWords('AB');
    expect(upper, isNotEmpty);
    expect(upper.every((word) => word.startsWith('ab')), isTrue);
    expect(upper, contains('abandon'));
    expect(upper, suggestWords('ab'));

    expect(suggestWords('a'), isEmpty);
    expect(suggestWords(''), isEmpty);
    expect(suggestWords('zz'), isEmpty);
    expect(suggestWords('zo'), ['zone', 'zoo']);
  });

  test('isValidWord requires an exact lower-case match in the English list', () {
    expect(isValidWord('abandon'), isTrue);
    expect(isValidWord('Abandon'), isFalse);
    expect(isValidWord(' abandon'), isFalse);
    expect(isValidWord('abandonx'), isFalse);
    expect(isValidWord(''), isFalse);
  });

  test('splitPasted splits on U+0020 only and returns 12 raw pieces or null', () {
    expect(splitPasted(_words), _words.split(' '));
    expect(splitPasted('LEADER  Monkey parrot ring guide accident before fence cannon height naive bean '), [
      'LEADER',
      'Monkey',
      'parrot',
      'ring',
      'guide',
      'accident',
      'before',
      'fence',
      'cannon',
      'height',
      'naive',
      'bean',
    ]);
    expect(splitPasted(_words.replaceAll(' ', '\n')), isNull);
    expect(splitPasted(_words.replaceAll(' ', '\t')), isNull);
    expect(splitPasted(_numbered('. ', ' ')), isNull);

    final attachedNumbers = _numbered('.', ' ');
    expect(splitPasted(attachedNumbers), attachedNumbers.split(' '));

    expect(splitPasted(_words.split(' ').take(11).join(' ')), isNull);
    expect(splitPasted('$_words abandon'), isNull);
  });
}
