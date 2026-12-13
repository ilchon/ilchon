@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import '../vectors/records_golden.g.dart';

const _pk = '1111111111111111111111111111111111111111111111111111111111111111';
const _offerId = '22222222222222222222222222222222';
const _code = '00112233445566778899aabbccddeeff';
const _t = 1767225600000;
const _tS = 1767225600;

// Fields are given in an order other than the record's, so the test shows the codec sets the order.
final Map<String, Object?> _values = {
  'meta:snapshot': {
    'keys': {
      'pf:settings': Uint8List.fromList([4, 5]),
      'of:mine': Uint8List.fromList([1, 2, 3]),
    },
    'sha256': 'bafe17e99317fd45e2c1653861b804ff4ec7ceaa093be899df97f8a69266af25',
    'count': 2,
    'from': 1,
  },
  'meta:schema': 1,
  'meta:replaced': true,
  'id:record': {
    'pubkey': _pk,
    'createdAtS': _tS,
    'words': 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about',
  },
  'rel:c:$_pk': {'via': 'camera', 'createdAt': _t, 'name': '민수', 'pubkey': _pk, 'id': _pk},
  'rel:t:$_pk': {'at': _t},
  'ch:$_pk': {
    'peerSentAtS': _tS,
    'boundBy': 'tag',
    'tries': 0,
    'answered': <int>[],
    'moves': [_t],
    'roomAt': _t,
    'roomSentAtS': _tS,
    'room': 'ab12',
    'triedAt': null,
  },
  'rel:scan:$_pk': {
    'via': 'paste',
    'acked': true,
    'sentAt': _tS,
    'groupId': 'ab12',
    'inviter': true,
    'at': _t,
    'code': _code,
    'pk': _pk,
  },
  'rel:codes': [
    {
      'holderUses': {
        _pk: {'at': _t, 'in': 'ab12'},
      },
      'usedBy': _pk,
      'used': true,
      'createdAt': _t,
      'code': _code,
    },
  ],
  'rel:confirm:$_pk': {'resends': 1, 'at': _t, 'code': _code, 'groupId': 'ab12'},
  'rel:joined': ['ab12'],
  'rel:reads:$_pk': ['withdraw', 'reads', 'push', 'offer', 'hello', 'done', 'chat', 'chat'],
  'rel:myreads': ['chat', 'done', 'hello', 'offer', 'push', 'reads', 'withdraw'],
  'of:mine': {
    'postedAt': _t,
    'version': 1,
    'createdAt': _t,
    'methods': ['lightning'],
    'premium': 2.5,
    'amountMinor': 100000,
    'currency': 'KRW',
    'side': 'sell',
    'id': _offerId,
  },
  'of:seq': _t,
  'of:aud:$_offerId:$_pk': {
    'last': {'published': true, 'lost': false, 'receipt': 'r1', 'key': 'k1', 'version': 1, 'n': _t, 'kind': 'offer'},
    'handedN': _t,
    'room': 'ab12',
    'state': 'active',
  },
  'of:out:$_pk': {'lastId': _offerId, 'lastN': _t, 'room': 'ab12'},
  'of:in:$_pk': {
    'room': 'ab12',
    'seenN': _t,
    'receivedAt': _t,
    'notice': {
      'createdAt': _t,
      'methods': ['lightning'],
      'feePct': 2.5,
      'amountMinor': 100000,
      'currency': 'KRW',
      'side': 'buy',
      'n': _t,
      'id': _offerId,
    },
    'state': 'shown',
  },
  'tr:room:$_pk': [
    {
      'owner': 'me',
      'kind': 'offerRef',
      'at': _t,
      'mine': true,
      'contactId': _pk,
      'id': '33333333333333333333333333333333',
      'offerId': _offerId,
    },
    {
      'status': 'sent',
      'text': '안녕',
      'kind': 'text',
      'at': _t,
      'mine': true,
      'contactId': _pk,
      'id': '33333333333333333333333333333334',
    },
  ],
  'tr:step:$_pk': {'card': '', 'step': 'agree', 'key': _offerId},
  'in:seen': ['33333333333333333333333333333333'],
  'ob:pending:ab12': ['k2', 'k1'],
  'rc:listAt': _t,
  'rc:listSync': {
    'pending': <String>[],
    'merged': {_pk: true},
  },
  'rc:listNewer': true,
  'pf:settings': {
    'push': false,
    'currency': 'KRW',
    'lnAddress': null,
    'relayAuto': true,
    'relays': null,
    'relockMin': 5,
    'sort': 'amount',
    'lang': 'ko',
  },
  'ui:memo': {'draft': '', 'room': null, 'tab': 'board'},
};

void main() {
  test('golden matches spec/storage/records_golden.txt', () {
    final lines = const LineSplitter().convert(recordsGoldenText);
    expect(lines.map((l) => l.split(' ').first), _values.keys, reason: 'one value per golden line, in order');
    for (final line in lines) {
      final space = line.indexOf(' ');
      final key = line.substring(0, space);
      final bytes = encodeRecord(key, _values[key]);
      expect(utf8.decode(bytes), line.substring(space + 1), reason: key);
      expect(
        utf8.decode(encodeRecord(key, decodeRecord(key, bytes))),
        line.substring(space + 1),
        reason: '$key read back',
      );
    }
    expect(encodeRecord('of:ex:$_pk', true), isEmpty);
    expect(decodeRecord('of:ex:$_pk', Uint8List(0)), true);
    for (final kind in StoredKey.values) {
      final covered = kind == StoredKey.offerExcluded || lines.any((l) => kind.matches(l.split(' ').first));
      expect(covered, isTrue, reason: '${kind.pattern} has a golden line');
    }
  });
}
