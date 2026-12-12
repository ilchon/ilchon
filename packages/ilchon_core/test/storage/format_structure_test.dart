import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import '../support/format_support.dart';

void main() {
  group('ST-NEW-9 the moves compose in order', () {
    test('two moves run as a chain give what running them one by one gives', () async {
      final fixture = StoreFixture.load();

      final chained = await Stores.seeded(fixture);
      await FormatMigrator(kv: chained.kv, lock: chained.lock, registry: testMoves, target: 3).run(from: 1);

      final stepwise = await Stores.seeded(fixture);
      await FormatMigrator(kv: stepwise.kv, lock: stepwise.lock, registry: testMoves, target: 2).run(from: 1);
      await FormatMigrator(kv: stepwise.kv, lock: stepwise.lock, registry: testMoves, target: 3).run(from: 2);

      final expectedSeq = (decodeRecord('of:seq', fixture.domain['of:seq']!)! as int) + 1;
      expect(await chained.state(), await stepwise.state());
      expect(chained.lock.schema, stepwise.lock.schema);
      expect(chained.lock.schema, encodeRecord('meta:schema', 3));
      expect((await chained.state())['of:seq'], seq(expectedSeq * 2));
      expect(await chained.state(), isNot(contains('rel:joined')));
      expect(chained.lock.snapshot, isNull);
    });

    test('the identity move returns every key with its bytes', () {
      final input = <String, Uint8List?>{
        'a': Uint8List.fromList([1, 2]),
        'b': null,
      };

      expect(migrate1To1(input), input);
    });
  });
}
