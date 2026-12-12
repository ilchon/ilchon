import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

void main() {
  test('TXT-NEW-1: names use canonical NFC before filtering, web trimming and UTF-16 truncation', () async {
    final r = Rig();
    addTearDown(r.close);
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final bp = b.me.current!.pubkey;
    final ap = a.me.current!.pubkey;
    const cases = <String, String>{
      '\u1100\u1161\u11a8': '각',
      '가\u11a8': '각',
      '\ud7a4': '\ud7a4',
      'e\u0301': 'é',
      'A\u030a\u0301': 'Ǻ',
      '\u212b': 'Å',
      '\u2126': 'Ω',
      'a\u0315\u0300': 'à\u0315',
      'a\u0305\u0301': 'a\u0305\u0301',
      '\u0344': '\u0308\u0301',
      '\u0958': '\u0915\u093c',
      '\u09c7\u09be': '\u09cb',
      '\u0b92\u0bd7': '\u0b94',
      '\u{1d15e}': '\u{1d157}\u{1d165}',
      '\u{1f600}': '\u{1f600}',
      '\u{105d2}\u0307': '\u{105c9}',
      '\u{1611e}\u{1611e}': '\u{16121}',
      '\u202f\u1100\u1161\u202e\u200b\u0007\ufeff\u00a0': '가',
      '\u0000\u001f\u007f\u009f\u061c\u200e\u200f\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069\u200b\u200c\u200d\u2060\ufeff':
          '',
      '\u0085name\u0085': 'name',
    };
    final offset = r.relay.sent.length;
    for (final c in cases.entries) {
      expect(await a.renameContact(bp, c.key), isA<Ok<void, IlchonFailure>>());
      expect(a.contacts.current.single.name, c.value, reason: c.key.runes.map((c) => c.toRadixString(16)).join(' '));
    }
    await a.renameContact(bp, '${'e\u0301' * 40}x');
    expect(a.contacts.current.single.name, 'é' * 40);
    await a.renameContact(bp, '${'가' * 39}😀');
    expect(a.contacts.current.single.name, '가' * 39);
    await r.settle();
    expect(r.relay.sent.skip(offset), isEmpty);
    expect(b.contacts.current.single.name, '');
    await a.dispose();
    a = await r.make(wordsA);
    expect(a.contacts.current.single.peer, bp);
    expect(a.contacts.current.single.name, '가' * 39);
    expect(b.contacts.current.single.peer, ap);
  });
}
