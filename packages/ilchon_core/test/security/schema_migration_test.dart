@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _pk = '1111111111111111111111111111111111111111111111111111111111111111';
const _offerId = '33333333333333333333333333333333';
const _recordId = '44444444444444444444444444444444';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));
String _base64(Uint8List bytes) => base64Url.encode(bytes).replaceAll('=', '');

Matcher get _damaged =>
    throwsA(isA<StorageException>().having((error) => error.failure, 'failure', StorageFailure.damaged));

void _expectBad(String key, Object? value) {
  expect(() => encodeRecord(key, value), throwsArgumentError, reason: '$key $value');
  expect(() => decodeRecord(key, _bytes(jsonEncode(value))), _damaged, reason: '$key $value');
}

String _snapshotJson(Map<String, Uint8List> keys, {required int count, required String sha256}) {
  final entries = keys.entries.map((entry) => '"${entry.key}":{"\$b":"${_base64(entry.value)}"}').join(',');
  return '{"from":1,"count":$count,"sha256":"$sha256","keys":{$entries}}';
}

void main() {
  test('every stored key has its exact damage policy and mapped failure', () {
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
    expect(StoredKey.values.length, 28);
    expect({for (final kind in StoredKey.values) kind.pattern: kind.onDamage}, expected);
    for (final kind in StoredKey.values) {
      expect(failureCodeFromDamage(kind.onDamage), isNotNull, reason: kind.pattern);
    }
  });

  test('meta:schema accepts bounded unsigned integers and rejects malformed forms', () {
    for (final version in [0, 1, 2, 9999999999]) {
      expect(decodeRecord('meta:schema', encodeRecord('meta:schema', version)), version);
    }
    for (final invalid in [-1, 1.5, '1', 10000000000]) {
      expect(() => encodeRecord('meta:schema', invalid), throwsArgumentError, reason: '$invalid');
    }
    for (final invalid in ['', '-1', '1.5', '01', '+1', '1a', '12345678901']) {
      expect(() => decodeRecord('meta:schema', _bytes(invalid)), _damaged, reason: invalid);
    }
  });

  test('snapshot integrity is canonical and detects every backup mutation', () {
    final keys = {
      'of:mine': Uint8List.fromList([1, 2, 3]),
      'pf:settings': Uint8List.fromList([4, 5]),
    };
    final reversed = {
      'pf:settings': Uint8List.fromList([4, 5]),
      'of:mine': Uint8List.fromList([1, 2, 3]),
    };
    final digest = snapshotDigest(keys);
    expect(digest, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(snapshotDigest(reversed), digest);
    final good = {'from': 2, 'count': 2, 'sha256': digest, 'keys': keys};
    final encoded = encodeRecord('meta:snapshot', good);
    expect(decodeRecord('meta:snapshot', encoded), good);
    expect(encodeRecord('meta:snapshot', good), encoded);

    final changedValue = {
      'of:mine': Uint8List.fromList([1, 2, 2]),
      'pf:settings': Uint8List.fromList([4, 5]),
    };
    final extraKey = {
      ...keys,
      'of:seq': Uint8List.fromList([6]),
    };
    final missingKey = {'of:mine': keys['of:mine']!};
    final badValues = [
      {...good, 'count': 1},
      {...good, 'sha256': '${digest.substring(0, 1) == '0' ? '1' : '0'}${digest.substring(1)}'},
      {...good, 'keys': changedValue},
      {...good, 'keys': extraKey},
      {...good, 'keys': missingKey},
    ];
    for (final bad in badValues) {
      expect(() => encodeRecord('meta:snapshot', bad), throwsArgumentError);
    }

    final rawRecords = [
      _snapshotJson(keys, count: 1, sha256: digest),
      _snapshotJson(keys, count: 2, sha256: '${digest.substring(0, 1) == '0' ? '1' : '0'}${digest.substring(1)}'),
      _snapshotJson(changedValue, count: 2, sha256: digest),
      _snapshotJson(extraKey, count: 2, sha256: digest),
      _snapshotJson(missingKey, count: 2, sha256: digest),
    ];
    for (final raw in rawRecords) {
      expect(() => decodeRecord('meta:snapshot', _bytes(raw)), _damaged, reason: raw);
    }
  });

  test('forward and backward record shapes remain strict and order-independent', () {
    const settingsKey = 'pf:settings';
    const settings = <String, Object?>{
      'sort': 'amount',
      'relockMin': 5,
      'relays': null,
      'lnAddress': null,
      'push': false,
    };
    for (final value in [
      settings,
      {...settings, 'lang': 'en', 'relayAuto': true, 'currency': 'KRW'},
    ]) {
      expect(decodeRecord(settingsKey, encodeRecord(settingsKey, value)), value);
    }

    final contactKey = 'rel:c:$_pk';
    const contact = <String, Object?>{'id': _recordId, 'pubkey': _pk, 'name': 'Alice', 'createdAt': 1};
    for (final value in [
      contact,
      {...contact, 'via': 'camera'},
    ]) {
      expect(decodeRecord(contactKey, encodeRecord(contactKey, value)), value);
    }
    final canonicalContact = encodeRecord(contactKey, contact);
    expect(
      decodeRecord(contactKey, _bytes('{"createdAt":1,"pubkey":"$_pk","name":"Alice","id":"$_recordId"}')),
      contact,
    );
    expect(canonicalContact, isNotEmpty);

    const offerInKey = 'of:in:$_pk';
    const common = <String, Object?>{'seenN': 1, 'room': 'ab12'};
    const notice = <String, Object?>{
      'id': _offerId,
      'n': 1,
      'side': 'buy',
      'currency': 'KRW',
      'amountMinor': 100,
      'feePct': 0,
      'methods': ['lightning'],
      'createdAt': 1,
    };
    final offers = [
      {...common, 'state': 'none'},
      {...common, 'state': 'shown', 'notice': notice, 'receivedAt': 2},
      {...common, 'state': 'gone', 'id': _offerId},
      {...common, 'state': 'gone', 'id': _offerId, 'lastNotice': notice},
    ];
    for (final value in offers) {
      expect(decodeRecord(offerInKey, encodeRecord(offerInKey, value)), value);
    }

    final tradeKey = 'tr:room:$_pk';
    final tradeVariants = [
      [
        {'id': _recordId, 'contactId': _pk, 'mine': true, 'at': 1, 'kind': 'text', 'text': 'secret'},
      ],
      [
        {
          'id': _recordId,
          'contactId': _pk,
          'mine': true,
          'at': 1,
          'kind': 'text',
          'text': 'secret',
          'status': 'sent',
          'basisOfferId': _offerId,
          'amountMinor': 10,
          'method': 'lightning',
        },
      ],
      [
        {
          'id': _recordId,
          'contactId': _pk,
          'mine': true,
          'at': 1,
          'kind': 'offerRef',
          'owner': 'me',
          'offerId': _offerId,
        },
      ],
      [
        {
          'id': _recordId,
          'contactId': _pk,
          'mine': true,
          'at': 1,
          'kind': 'done',
          'amountMinor': 10,
          'currency': 'KRW',
          'status': 'sent',
          'offerId': _offerId,
        },
      ],
      [
        {
          'id': _recordId,
          'contactId': _pk,
          'mine': true,
          'at': 1,
          'kind': 'done',
          'amountMinor': 10,
          'currency': 'KRW',
          'offerId': _offerId,
        },
      ],
      [
        {
          'id': _recordId,
          'contactId': _pk,
          'mine': false,
          'at': 1,
          'kind': 'done',
          'amountMinor': 10,
          'currency': 'KRW',
          'offerId': _offerId,
          'basisOfferId': null,
        },
      ],
      [
        {
          'id': _recordId,
          'contactId': _pk,
          'mine': false,
          'at': 1,
          'kind': 'done',
          'amountMinor': 10,
          'currency': 'KRW',
          'offerId': _offerId,
          'basisOfferId': _offerId,
        },
      ],
      [
        {'id': _recordId, 'contactId': _pk, 'mine': true, 'at': 1, 'kind': 'changed', 'offerId': _offerId},
      ],
      [
        {'id': _recordId, 'contactId': _pk, 'mine': false, 'at': 1, 'kind': 'scamCheck', 'gate': 'g', 'answer': 'a'},
      ],
      [
        {
          'id': _recordId,
          'contactId': _pk,
          'mine': false,
          'at': 1,
          'kind': 'scamCheck',
          'gate': 'g',
          'answer': 'a',
          'cardId': 'card',
        },
      ],
      [
        {'id': _recordId, 'contactId': _pk, 'mine': false, 'at': 1, 'kind': 'peerNewer'},
      ],
    ];
    for (final entries in tradeVariants) {
      expect(decodeRecord(tradeKey, encodeRecord(tradeKey, entries)), entries);
    }

    _expectBad(offerInKey, {...common, 'state': 'none', 'notice': notice});
    final extraOfferIn = {...common, 'state': 'none', 'extra': true};
    expect(() => encodeRecord(offerInKey, extraOfferIn), throwsArgumentError);
    expect(decodeRecord(offerInKey, _bytes(jsonEncode(extraOfferIn))), extraOfferIn);
    _expectBad(tradeKey, [
      {
        'id': _recordId,
        'contactId': _pk,
        'mine': true,
        'at': 1,
        'kind': 'done',
        'amountMinor': 10,
        'currency': 'KRW',
        'offerId': _offerId,
        'basisOfferId': _offerId,
      },
    ]);
    _expectBad(tradeKey, [
      {'id': _recordId, 'contactId': _pk, 'mine': false, 'at': 1, 'kind': 'peerNewer', 'text': 'no'},
    ]);
    final extraPeerNewer = [
      {'id': _recordId, 'contactId': _pk, 'mine': false, 'at': 1, 'kind': 'peerNewer', 'extra': 'no'},
    ];
    expect(() => encodeRecord(tradeKey, extraPeerNewer), throwsArgumentError);
    expect(decodeRecord(tradeKey, _bytes(jsonEncode(extraPeerNewer))), extraPeerNewer);
  });

  test('TypedStore applies damage policies and rejects stale write tokens atomically', () async {
    final kv = MemorySecureKv();
    final damages = <(String, DamagePolicy)>[];
    final store = TypedStore(kv, onDamaged: (key, policy) => damages.add((key, policy)));
    await kv.write([Put('of:in:$_pk', _bytes('{"state":"not-an-offer"}'))]);
    expect(await store.readContactOffer(_pk), isNull);
    expect(await store.readAllContactOffers(), isEmpty);
    expect(damages, [('of:in:$_pk', DamagePolicy.defaultValue), ('of:in:$_pk', DamagePolicy.defaultValue)]);

    kv.damage('of:seq');
    await expectLater(
      store.readOfferSeq(),
      throwsA(isA<StorageException>().having((error) => error.failure, 'failure', StorageFailure.damaged)),
    );
    expect(damages.last, ('of:seq', DamagePolicy.safeSide));

    final before = Uint8List.fromList([7]);
    await kv.write([
      Put(wtokenKey, Uint8List.fromList([1])),
      Put('payload', before),
    ]);
    await expectLater(
      kv.write([
        Put('payload', Uint8List.fromList([9])),
      ], expect: Uint8List.fromList([0])),
      throwsA(isA<StorageException>().having((error) => error.failure, 'failure', StorageFailure.reloadRequired)),
    );
    expect(await kv.get('payload'), before);
  });
}
