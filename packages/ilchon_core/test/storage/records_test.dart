@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

const _pk = '1111111111111111111111111111111111111111111111111111111111111111';
const _offerId = '22222222222222222222222222222222';
const _words = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
const _scan = {'pk': _pk, 'code': '00112233445566778899aabbccddeeff', 'at': 1, 'inviter': true};
const _incoming = {'seenN': 1, 'room': 'ab12'};
const _done = {
  'id': '33333333333333333333333333333333',
  'contactId': _pk,
  'at': 1,
  'kind': 'done',
  'amountMinor': 100,
  'currency': 'KRW',
  'offerId': _offerId,
};
const _notice = {
  'id': _offerId,
  'n': 1,
  'side': 'buy',
  'currency': 'KRW',
  'amountMinor': 100,
  'feePct': 0,
  'methods': ['lightning'],
  'createdAt': 1,
};

final _damaged = throwsA(isA<StorageException>().having((e) => e.failure.code, 'code', 'storage-damaged'));

void _rejectRecord(String key, Object? value) {
  final json = jsonEncode(value);
  expect(() => encodeRecord(key, value), throwsArgumentError, reason: '$key $json');
  expect(() => decodeRecord(key, _bytes(json)), _damaged, reason: '$key $json');
}

void main() {
  test('integers past 2^53 are written as {"\$i"} and read back as BigInt', () {
    final big = BigInt.parse('9007199254740993');
    expect(utf8.decode(encodeRecord('of:seq', big)), '{"\$i":"9007199254740993"}');
    expect(decodeRecord('of:seq', encodeRecord('of:seq', big)), big);
    expect(utf8.decode(encodeRecord('of:seq', 9007199254740991)), '9007199254740991');
    expect(utf8.decode(encodeRecord('of:seq', 9007199254740992)), '9007199254740992');
  });

  test('finite doubles round trip with the same JavaScript number text', () {
    for (final (value, text) in [
      (-0.0, '0'),
      (-2.5, '-2.5'),
      (1e-7, '1e-7'),
      (9007199254740994.0, '9007199254740994'),
      (1000000000000000100.0, '1000000000000000100'),
      (1e21, '1e+21'),
    ]) {
      expect(encodeRecord('of:seq', value), _bytes(text));
      final decoded = decodeRecord('of:seq', _bytes(text));
      expect(decoded, value);
      expect(encodeRecord('of:seq', decoded), _bytes(text));
    }
  });

  test('the minimum native integer, when available, is tagged without overflow', () {
    const digits = '-9223372036854775808';
    final exact = BigInt.parse(digits);
    const json = '{"\$i":"$digits"}';
    expect(encodeRecord('of:seq', exact), _bytes(json));
    expect(decodeRecord('of:seq', _bytes(json)), exact);
    if (!identical(0, 0.0)) {
      expect(encodeRecord('of:seq', int.parse(digits)), _bytes(json));
    }
  });

  test('nonfinite numbers and lossy untagged integer literals are damaged', () {
    for (final json in ['1e999', '-1e999', '9007199254740993', '-9007199254740993']) {
      expect(() => decodeRecord('of:seq', _bytes(json)), _damaged, reason: json);
      expect(() => decodeRecord('ch:$_pk', _bytes('{"moves":[$json]}')), _damaged, reason: json);
    }
    const text = r'escaped "quote" and digits 9007199254740993';
    final record = {'tab': 'b', 'room': null, 'draft': text};
    expect(decodeRecord('ui:memo', encodeRecord('ui:memo', record)), record);
  });

  test('a value that does not fit its record is refused when written', () {
    for (final value in [double.nan, double.infinity, double.negativeInfinity]) {
      expect(() => encodeRecord('of:seq', value), throwsArgumentError);
    }
    expect(() => encodeRecord('rel:t:$_pk', <String, Object?>{}), throwsArgumentError, reason: 'missing field');
    expect(() => encodeRecord('rel:t:$_pk', {'at': 1, 'x': 2}), throwsArgumentError, reason: 'unknown field');
    expect(
      () => encodeRecord('ui:memo', {'tab': 'a', 'room': null}),
      throwsArgumentError,
      reason: 'null is not omitted',
    );
    expect(() => encodeRecord('nope', 1), throwsArgumentError);
  });

  test('a read ignores field order and a wrong shape is damaged', () {
    expect(decodeRecord('rel:t:$_pk', _bytes('{"at":3}')), {'at': 3});
    expect(decodeRecord('ui:memo', _bytes('{"draft":"","room":null,"tab":"b"}')), {
      'draft': '',
      'room': null,
      'tab': 'b',
    });
    for (final bad in ['{"at":"3"}', '{}', '[]', 'x', '']) {
      expect(() => decodeRecord('rel:t:$_pk', _bytes(bad)), _damaged, reason: bad);
    }
  });

  test('meta:schema is a plain decimal number', () {
    expect(encodeRecord('meta:schema', 1), [0x31]);
    expect(encodeRecord('meta:schema', 1.0), [0x31]);
    expect(encodeRecord('meta:schema', 9999999999), _bytes('9999999999'));
    expect(decodeRecord('meta:schema', _bytes('9999999999')), 9999999999);
    expect(decodeRecord('meta:schema', _bytes('2')), 2);
    for (final value in [-1, -0.0, 1.5, double.infinity, double.nan, 10000000000]) {
      expect(() => encodeRecord('meta:schema', value), throwsArgumentError, reason: '$value');
    }
    for (final bad in ['', '01', '1 ', '1\n', '{"v":1}', '12345678901']) {
      expect(() => decodeRecord('meta:schema', _bytes(bad)), _damaged, reason: bad);
    }
  });

  test('meta:snapshot carries the count and digest of its keys', () {
    final keys = {
      'of:mine': Uint8List.fromList([1, 2, 3]),
      'pf:settings': Uint8List.fromList([4, 5]),
    };
    final digest = snapshotDigest(keys);
    expect(digest, 'bafe17e99317fd45e2c1653861b804ff4ec7ceaa093be899df97f8a69266af25');
    final good = {'from': 1, 'count': 2, 'sha256': digest, 'keys': keys};
    expect(decodeRecord('meta:snapshot', encodeRecord('meta:snapshot', good)), good);

    for (final bad in [
      {...good, 'count': 1},
      {...good, 'sha256': '0' * 64},
    ]) {
      expect(() => encodeRecord('meta:snapshot', bad), throwsArgumentError);
    }
    const keysText = '{"of:mine":{"\$b":"AQID"},"pf:settings":{"\$b":"BAU"}}';
    for (final text in [
      '{"from":1,"count":3,"sha256":"$digest","keys":$keysText}',
      '{"from":1,"count":2,"sha256":"${'0' * 64}","keys":$keysText}',
      '{"from":1,"count":2,"sha256":"$digest","keys":{"of:mine":{"\$b":"AQIE"},"pf:settings":{"\$b":"BAU"}}}',
    ]) {
      expect(
        () => decodeRecord('meta:snapshot', _bytes(text)),
        throwsA(isA<StorageException>().having((e) => e.failure, 'failure', StorageFailure.damaged)),
        reason: text,
      );
    }
  });

  test('true-only fields reject false when read or written', () {
    _rejectRecord('meta:replaced', false);
    _rejectRecord('rc:listNewer', false);
    _rejectRecord('ch:$_pk', {'pending': false});
    _rejectRecord('rc:listSync', {
      'merged': {'a': false},
      'pending': <String>[],
    });
    expect(encodeRecord('ch:$_pk', {'pending': true}), _bytes('{"pending":true}'));
  });

  test('byte tags cannot stand in for arrays', () {
    expect(() => decodeRecord('tr:room:$_pk', _bytes(r'{"$b":""}')), _damaged);
    expect(() => decodeRecord('ch:$_pk', _bytes(r'{"moves":{"$b":"AQ"}}')), _damaged);
    expect(() => encodeRecord('tr:room:$_pk', Uint8List(0)), throwsArgumentError);
    expect(() => encodeRecord('ch:$_pk', {'moves': _bytes('1')}), throwsArgumentError);
    expect(decodeRecord('tr:room:$_pk', _bytes('[]')), isEmpty);
  });

  test('tags require unpadded base64url and decimal integer text', () {
    final one = snapshotDigest({
      'a': Uint8List.fromList([251]),
    });
    for (final tag in ['+w==', '%5Fw%3D%3D', '-w==']) {
      final json = '{"from":1,"count":1,"sha256":"$one","keys":{"a":{"\$b":"$tag"}}}';
      expect(() => decodeRecord('meta:snapshot', _bytes(json)), _damaged, reason: json);
    }
    final keys = {
      'a': Uint8List.fromList([251]),
      'b': Uint8List(0),
    };
    final digest = snapshotDigest(keys);
    final snapshot = {'from': 1, 'count': 2, 'sha256': digest, 'keys': keys};
    final bytes = _bytes('{"from":1,"count":2,"sha256":"$digest","keys":{"a":{"\$b":"-w"},"b":{"\$b":""}}}');
    expect(encodeRecord('meta:snapshot', snapshot), bytes);
    expect(decodeRecord('meta:snapshot', bytes), snapshot);
    for (final tag in ['0x20000000000001', '+9007199254740993', '1e+21']) {
      expect(() => decodeRecord('of:seq', _bytes('{"\$i":"$tag"}')), _damaged, reason: tag);
    }
  });

  test('optional fields are omitted on write and cannot be null on read unless declared nullable', () {
    expect(() => decodeRecord('ch:$_pk', _bytes('{"room":null}')), _damaged);
    expect(() => decodeRecord('ch:$_pk', _bytes('{"answerFrom":{"tries":null}}')), _damaged);
    expect(encodeRecord('ch:$_pk', {'room': null}), _bytes('{}'));
    expect(decodeRecord('ch:$_pk', _bytes('{}')), isEmpty);
  });

  test('channel and scan fields have their declared scalar types', () {
    _rejectRecord('ch:$_pk', {'moving': 'soon'});
    const invalid = {
      'replied': 'true',
      'bypassUsed': 1,
      'kp': true,
      'holder': 'true',
      'provedIn': 1,
      'acked': 'false',
      'fired': false,
      'shaped': false,
      'lapsed': false,
    };
    for (final entry in invalid.entries) {
      _rejectRecord('rel:scan:$_pk', {..._scan, entry.key: entry.value});
    }
    final valid = {
      ..._scan,
      'replied': false,
      'bypassUsed': false,
      'kp': 'ab12',
      'holder': true,
      'provedIn': 'ab12',
      'acked': true,
      'fired': true,
      'shaped': true,
      'lapsed': true,
    };
    expect(decodeRecord('rel:scan:$_pk', encodeRecord('rel:scan:$_pk', valid)), valid);
    expect(decodeRecord('ch:$_pk', encodeRecord('ch:$_pk', {'moving': 1})), {'moving': 1});
  });

  test('each incoming offer state requires its own fields', () {
    for (final fields in <Map<String, Object?>>[
      {'state': 'invalid'},
      {'state': 'shown'},
      {'state': 'shown', 'notice': _notice},
      {'state': 'shown', 'receivedAt': 1},
      {'state': 'gone'},
      {'state': 'none', 'receivedAt': 1},
      {'state': 'gone', 'id': _offerId, 'notice': _notice},
    ]) {
      _rejectRecord('of:in:$_pk', {..._incoming, ...fields});
    }
    for (final fields in <Map<String, Object?>>[
      {'state': 'none'},
      {'state': 'shown', 'notice': _notice, 'receivedAt': 1},
      {'state': 'gone', 'id': _offerId},
      {'state': 'gone', 'id': _offerId, 'lastNotice': _notice},
    ]) {
      final valid = {..._incoming, ...fields};
      expect(decodeRecord('of:in:$_pk', encodeRecord('of:in:$_pk', valid)), valid);
    }
  });

  test('only a peer completion can carry a nullable basisOfferId', () {
    for (final basis in [null, _offerId]) {
      _rejectRecord('tr:room:$_pk', [
        {..._done, 'mine': true, 'basisOfferId': basis},
      ]);
      final valid = [
        {..._done, 'mine': false, 'basisOfferId': basis},
      ];
      expect(decodeRecord('tr:room:$_pk', encodeRecord('tr:room:$_pk', valid)), valid);
    }
    final mine = [
      {..._done, 'mine': true},
    ];
    expect(decodeRecord('tr:room:$_pk', encodeRecord('tr:room:$_pk', mine)), mine);
  });

  test('stored identity words are twelve lowercase words separated by single spaces', () {
    const record = {'createdAtS': 1, 'pubkey': _pk};
    for (final words in ['', 'abandon', _words.toUpperCase(), _words.replaceFirst(' ', '  '), '$_words\n']) {
      _rejectRecord('id:record', {...record, 'words': words});
    }
    final valid = {...record, 'words': _words};
    expect(decodeRecord('id:record', encodeRecord('id:record', valid)), valid);
  });
}
