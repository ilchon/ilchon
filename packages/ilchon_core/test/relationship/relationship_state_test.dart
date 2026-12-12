@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/relationship/relationship.dart';
import 'package:ilchon_core/src/domain/shared/ids.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:test/test.dart';

final PeerId _alice = PeerId('1' * 64);
final PeerId _bob = PeerId('e' * 64);
const Instant _now = Instant(1700000000000);
const String _myPayload = 'ilchon:mine';
const Instant _myExpiry = Instant(1700000030000);

ConnectPayload _payload({required PeerId from, num? exp}) =>
    ConnectPayload(pk: from.hex, code: '0' * 32, exp: exp ?? _now.epochMs + 60000, kp: '2' * 64);

ConnectPhase _scan({required ConnectPayload? payload, required PeerRelation relation}) => evaluateConnectScan(
  me: _alice,
  payload: payload,
  now: _now,
  existingRelation: relation,
  myPayload: _myPayload,
  myCodeExpiresAt: _myExpiry,
);

void main() {
  group('peerRoleOf', () {
    test('the two sides of a pair get opposite roles', () {
      expect(peerRoleOf(_alice, _bob), PeerRole.lower);
      expect(peerRoleOf(_bob, _alice), PeerRole.higher);
    });

    test('rejects a pair of the same key', () {
      expect(() => peerRoleOf(_alice, _alice), throwsArgumentError);
    });

    test('compares by UTF-16 code units, digits before letters', () {
      expect(peerRoleOf(PeerId('9' * 64), PeerId('a' * 64)), PeerRole.lower);
      expect(peerRoleOf(PeerId('a' * 64), PeerId('9' * 64)), PeerRole.higher);
    });
  });

  group('normalizeContactName', () {
    test('trims JavaScript white space', () {
      expect(normalizeContactName('  \u00a0Minji\u3000\n'), 'Minji');
    });

    test('keeps a name of 40 units whole', () {
      final name = 'a' * maxContactNameLength;
      expect(normalizeContactName(name), name);
    });

    test('cuts a longer name at 40 units', () {
      expect(normalizeContactName('a' * 55), 'a' * maxContactNameLength);
    });

    test('never leaves half of an emoji at the cut', () {
      final name = '${'a' * 39}\u{1F600}tail';
      final cut = normalizeContactName(name);
      expect(cut, 'a' * 39);
      expect(cut.length, lessThanOrEqualTo(maxContactNameLength));
    });

    test('keeps an emoji that fits', () {
      final name = '${'a' * 38}\u{1F600}tail';
      expect(normalizeContactName(name), '${'a' * 38}\u{1F600}');
    });
  });

  group('relation lifecycle', () {
    final contact = ActiveContact(peer: _bob, name: 'Bob', createdAt: const Instant(1000), via: ContactVia.camera);

    test('deleting a contact leaves a deleted peer of the same key', () {
      final deleted = contact.deleteAt(const Instant(2000));
      expect(deleted.peer.hex, _bob.hex);
      expect(deleted.deletedAt.epochMs, 2000);
    });

    test('relinking makes an active contact again with a normalized name', () {
      final relinked = contact
          .deleteAt(const Instant(2000))
          .relink(name: '  Bobby  ', createdAt: const Instant(3000), via: ContactVia.paste);
      expect(relinked.peer.hex, _bob.hex);
      expect(relinked.name, 'Bobby');
      expect(relinked.createdAt.epochMs, 3000);
      expect(relinked.via, ContactVia.paste);
    });

    test('renaming keeps everything but the normalized name', () {
      final renamed = contact.rename('  Robert ');
      expect(renamed.name, 'Robert');
      expect(renamed.peer.hex, contact.peer.hex);
      expect(renamed.createdAt.epochMs, contact.createdAt.epochMs);
      expect(renamed.via, contact.via);
    });

    test('values compare by content', () {
      final same = ActiveContact(peer: _bob, name: 'Bob', createdAt: const Instant(1000), via: ContactVia.camera);
      expect(contact, same);
      expect(contact.hashCode, same.hashCode);
      expect(contact, isNot(contact.rename('Other')));
      expect(contact.deleteAt(const Instant(5)), DeletedPeer(peer: _bob, deletedAt: const Instant(5)));
      expect(Stranger(peer: _bob), Stranger(peer: PeerId('e' * 64)));
      expect(Stranger(peer: _bob), isNot(Stranger(peer: _alice)));
    });

    test('toString shows neither key nor name', () {
      final texts = [
        contact.toString(),
        contact.deleteAt(const Instant(2000)).toString(),
        Stranger(peer: _bob).toString(),
      ];
      expect(texts[0], 'ActiveContact(<redacted>)');
      expect(texts[1], 'DeletedPeer(<redacted>)');
      expect(texts[2], 'Stranger(<redacted>)');
      for (final text in texts) {
        expect(text, isNot(contains(_bob.hex)));
        expect(text, isNot(contains('Bob')));
      }
    });
  });

  group('evaluateConnectScan', () {
    test('a text that is no connect QR is invalid', () {
      expect(
        _scan(payload: null, relation: Stranger(peer: _bob)),
        const ConnectFailed(reason: ConnectFailureReason.invalid),
      );
    });

    test('my own QR is a self scan', () {
      expect(
        _scan(
          payload: _payload(from: _alice),
          relation: Stranger(peer: _alice),
        ),
        ConnectFailed(reason: ConnectFailureReason.selfScan, peer: _alice),
      );
    });

    test('a QR that ran out is expired, also at the very moment it runs out', () {
      expect(
        _scan(
          payload: _payload(from: _bob, exp: _now.epochMs - 1),
          relation: Stranger(peer: _bob),
        ),
        ConnectFailed(reason: ConnectFailureReason.expired, peer: _bob),
      );
      expect(
        _scan(
          payload: _payload(from: _bob, exp: _now.epochMs),
          relation: Stranger(peer: _bob),
        ),
        ConnectFailed(reason: ConnectFailureReason.expired, peer: _bob),
      );
    });

    test('an own QR that also ran out is still a self scan', () {
      expect(
        _scan(
          payload: _payload(from: _alice, exp: 1),
          relation: Stranger(peer: _alice),
        ),
        ConnectFailed(reason: ConnectFailureReason.selfScan, peer: _alice),
      );
    });

    test('a contact is already linked', () {
      final contact = ActiveContact(peer: _bob, name: 'Bob', createdAt: const Instant(1));
      expect(
        _scan(
          payload: _payload(from: _bob),
          relation: contact,
        ),
        ConnectAlreadyLinked(myPayload: _myPayload, myCodeExpiresAt: _myExpiry, peer: _bob),
      );
    });

    test('a stranger and a deleted person are scanned alike', () {
      final expected = ConnectScanned(
        myPayload: _myPayload,
        myCodeExpiresAt: _myExpiry,
        peer: _bob,
        peerCode: '0' * 32,
        peerKeyPackageRef: '2' * 64,
        scannedAt: _now,
      );
      expect(
        _scan(
          payload: _payload(from: _bob),
          relation: Stranger(peer: _bob),
        ),
        expected,
      );
      expect(
        _scan(
          payload: _payload(from: _bob),
          relation: DeletedPeer(peer: _bob, deletedAt: const Instant(5)),
        ),
        expected,
      );
    });

    test('phases show no keys or payloads in toString', () {
      final scanned = _scan(
        payload: _payload(from: _bob),
        relation: Stranger(peer: _bob),
      );
      for (final text in [
        scanned.toString(),
        ConnectFailed(reason: ConnectFailureReason.expired, peer: _bob).toString(),
      ]) {
        expect(text, isNot(contains(_bob.hex)));
        expect(text, isNot(contains(_myPayload)));
      }
    });
  });
}
