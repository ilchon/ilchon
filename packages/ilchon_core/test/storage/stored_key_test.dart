@Tags(['web'])
library;

import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

final _pk = '1' * 64;
final _offerId = '2' * 32;

void main() {
  test('ST-NEW-6 every stored key has exactly one damage policy', () {
    const expected = {
      'meta:snapshot': DamagePolicy.bootError,
      'meta:schema': DamagePolicy.bootError,
      'meta:replaced': DamagePolicy.bootError,
      'id:record': DamagePolicy.bootError,
      'rel:c:<pk>': DamagePolicy.recoverFromRemote,
      'rel:t:<pk>': DamagePolicy.recoverFromRemote,
      'rel:scan:<pk>': DamagePolicy.defaultValue,
      'rel:codes': DamagePolicy.safeSide,
      'rel:confirm:<pk>': DamagePolicy.defaultValue,
      'rel:joined': DamagePolicy.safeSide,
      'rel:reads:<pk>': DamagePolicy.defaultValue,
      'rel:myreads': DamagePolicy.defaultValue,
      'ch:<pk>': DamagePolicy.safeSide,
      'of:mine': DamagePolicy.safeSide,
      'of:seq': DamagePolicy.safeSide,
      'of:aud:<offerId>:<pk>': DamagePolicy.safeSide,
      'of:out:<pk>': DamagePolicy.safeSide,
      'of:ex:<pk>': DamagePolicy.safeSide,
      'of:in:<pk>': DamagePolicy.defaultValue,
      'tr:room:<pk>': DamagePolicy.defaultValue,
      'tr:step:<pk>': DamagePolicy.defaultValue,
      'in:seen': DamagePolicy.defaultValue,
      'ob:pending:<roomId>': DamagePolicy.safeSide,
      'rc:listAt': DamagePolicy.defaultValue,
      'rc:listSync': DamagePolicy.defaultValue,
      'rc:listNewer': DamagePolicy.defaultValue,
      'pf:settings': DamagePolicy.defaultValue,
      'ui:memo': DamagePolicy.defaultValue,
    };
    expect({for (final k in StoredKey.values) k.pattern: k.onDamage}, expected);
    expect(StoredKey.values.length, expected.length, reason: 'no pattern is listed twice');

    for (final kind in StoredKey.values) {
      final key = kind.pattern.replaceAll('<pk>', _pk).replaceAll('<offerId>', _offerId).replaceAll('<roomId>', 'ab12');
      final hits = StoredKey.values.where((k) => k.matches(key)).toList();
      expect(hits, [kind], reason: '$key is one kind only');
      expect(StoredKey.of(key), kind);
    }
  });

  test('keys the core does not store have no kind', () {
    for (final key in [
      '',
      'rel:c:',
      'rel:c:$_pk:b',
      'rel:x:$_pk',
      'mdk/wtoken',
      'core:wtoken',
      'of:aud:x',
      'rel:codes:x',
      'rel:c:nothex',
      'rel:c:${_pk.substring(1)}',
      'rel:c:${_pk}0',
      'rel:c:${_pk.substring(1)}A',
      'of:aud:bad:bad',
      'of:aud:${_offerId.substring(1)}:$_pk',
      'of:aud:${_offerId}0:$_pk',
      'of:aud:$_offerId:bad',
      'ob:pending:',
      'ob:pending:UPPER',
      'ob:pending:AB12',
      'ob:pending:ab12\n',
    ]) {
      expect(StoredKey.of(key), isNull, reason: key);
    }
    expect(StoredKey.of('ob:pending:a'), StoredKey.outboxPending);
    expect(() => encodeRecord('rel:t:ab', {'at': 1}), throwsArgumentError);
  });
}
