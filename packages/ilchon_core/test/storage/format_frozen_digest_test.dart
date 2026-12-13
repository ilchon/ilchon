import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import '../support/format_support.dart';
import '../vectors/records_golden.g.dart';

/// The digest of the sample's key list and the golden record texts at the time the format was frozen.
///
/// When the stored shapes change this stops matching. Raise `domainSchema`, add the move from the old format
/// and keep `store_v1` as it is; only then change the literal.
const _frozenDigest = 'efa8ae1571ffded2129a0e441006b8b89cd4270839095394dbecc25e0d13359b';

void main() {
  group('ST-NEW-14 the frozen format is pinned', () {
    test('the sample key list and the golden record texts have the frozen digest', () {
      final fixture = StoreFixture.load();
      final text = '${fixture.keyNames.join('\n')}\n--\n$recordsGoldenText';

      expect(sha256.convert(utf8.encode(text)).toString(), _frozenDigest);
      expect(domainSchema, 1);
    });

    test('the sample reads as records of the keys it names', () {
      final fixture = StoreFixture.load();

      expect(decodeRecord('meta:schema', fixture.schema), 1);
      for (final MapEntry(:key, :value) in fixture.domain.entries) {
        expect(StoredKey.of(key), isNotNull, reason: key);
        expect(utf8.decode(encodeRecord(key, decodeRecord(key, value))), utf8.decode(value), reason: key);
      }
      expect(fixture.domain.keys, containsAll(['id:record', 'rel:joined']));
      expect(fixture.domain.keys.where((k) => k.startsWith('rel:c:')), hasLength(greaterThanOrEqualTo(2)));
    });

    test('the sample lines that are golden lines are the golden text', () {
      final golden = {
        for (final line in const LineSplitter().convert(recordsGoldenText))
          line.substring(0, line.indexOf(' ')): line.substring(line.indexOf(' ') + 1),
      };
      final fixture = StoreFixture.load();

      for (final key in ['id:record', 'rel:c:${'1' * 64}', 'rel:t:${'1' * 64}', 'of:seq', 'pf:settings']) {
        expect(utf8.decode(fixture.domain[key]!), golden[key], reason: key);
      }
    });
  });
}
