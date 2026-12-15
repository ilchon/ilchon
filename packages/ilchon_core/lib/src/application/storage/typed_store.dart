import 'dart:async';
import 'dart:typed_data';

import '../../domain/offer/offer.dart';
import '../../domain/shared/currency.dart';
import '../../domain/shared/ids.dart';
import '../../domain/shared/instant.dart';
import '../../domain/wire/messages.dart';
import '../ports/result.dart';
import '../ports/secure_kv.dart';
import 'records.dart';
import 'stored_key.dart';
import 'unit_of_work.dart';

const _offerInPrefix = 'of:in:';
const _offerSeqKey = 'of:seq';
const _maxSafeInt = 9007199254740991;
const _damaged = StorageException(StorageFailure.damaged);

/// The stored records of the offers, read and written as domain values.
///
/// A record that cannot be read is handled by the [DamagePolicy] of its key: [onDamaged] hears of it, a key
/// read as its default reads as absent, and any other key rethrows the [StorageException].
///
/// ```dart
/// final store = TypedStore(kv, onDamaged: (key, policy) => log(key));
/// final offer = await store.readContactOffer(pubkey); // null when absent or damaged
/// await store.write([store.putContactOfferOp(pubkey, next), store.putOfferSeqOp(n)]);
/// ```
final class TypedStore {
  /// A store over [_kv] that tells [onDamaged] of each damaged value it meets.
  const TypedStore(this._kv, {this.onDamaged});

  final SecureKv _kv;

  /// Called with the key and its policy each time a stored value is found damaged, before the policy applies.
  final void Function(String key, DamagePolicy policy)? onDamaged;

  /// The offer the contact [pubkey] sent, or null when nothing is stored or the stored value is damaged.
  Future<ContactOffer?> readContactOffer(String pubkey) =>
      _read(_checked(StoredKey.offerIn, '$_offerInPrefix$pubkey'), StoredKey.offerIn, _contactOfferFrom);

  /// The write that stores [offer] as the offer the contact [pubkey] sent.
  KvOp putContactOfferOp(String pubkey, ContactOffer offer) {
    final key = '$_offerInPrefix$pubkey';
    return Put(key, encodeRecord(key, _contactOfferRecord(offer)));
  }

  /// The removal of the stored offer of [pubkey].
  Del deleteContactOfferOp(String pubkey) => Del(_checked(StoredKey.offerIn, '$_offerInPrefix$pubkey'));

  /// The handled delivery IDs in arrival order, or an empty list when absent or damaged.
  Future<Result<List<String>, StorageFailure>> readSeenInbox() async {
    try {
      final seen = await _read(
        StoredKey.inboxSeen.pattern,
        StoredKey.inboxSeen,
        (value) => List<String>.unmodifiable(value! as List<Object?>),
      );
      return Ok(seen ?? const <String>[]);
    } on StorageException catch (error) {
      return Err(error.failure);
    }
  }

  /// The write that stores handled [messageIds] in arrival order.
  Put putSeenInboxOp(List<String> messageIds) {
    final key = StoredKey.inboxSeen.pattern;
    return Put(key, encodeRecord(key, messageIds));
  }

  /// Collects and atomically applies the writes staged by [action].
  Future<Result<T, StorageFailure>> runBatch<T>(FutureOr<T> Function(StorageBatch batch) action) =>
      UnitOfWork(_kv).run(action);

  /// Every stored contact offer that can be read, by the contact's public key.
  Future<Map<String, ContactOffer>> readAllContactOffers() async {
    final offers = <String, ContactOffer>{};
    for (final key in await _kv.keys(prefix: _offerInPrefix)) {
      if (!StoredKey.offerIn.matches(key)) continue;
      final pubkey = key.substring(_offerInPrefix.length);
      final offer = await readContactOffer(pubkey);
      if (offer != null) offers[pubkey] = offer;
    }
    return offers;
  }

  /// The last notice number sent, 0 before the first. A damaged value throws: starting again from 0 could
  /// send a number the contacts already saw.
  Future<int> readOfferSeq() async => await _read(_offerSeqKey, StoredKey.offerSeq, _wholeNumber) ?? 0;

  /// The write that stores [seq] as the last notice number sent.
  KvOp putOfferSeqOp(int seq) => Put(_offerSeqKey, encodeRecord(_offerSeqKey, seq));

  /// Applies [ops] in order, all or nothing, as [SecureKv.write] does with [expect].
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) => _kv.write(ops, expect: expect);

  Future<T?> _read<T extends Object>(String key, StoredKey kind, T Function(Object? value) parse) async {
    try {
      final bytes = await _kv.get(key);
      if (bytes == null) return null;
      return parse(decodeRecord(key, bytes));
    } on StorageException catch (e) {
      if (e.failure != StorageFailure.damaged) rethrow;
      onDamaged?.call(key, kind.onDamage);
      if (kind.onDamage == DamagePolicy.defaultValue) return null;
      rethrow;
    }
  }
}

String _checked(StoredKey kind, String key) =>
    kind.matches(key) ? key : throw ArgumentError.value(key, 'key', 'not a ${kind.pattern} key');

Map<String, Object?> _contactOfferRecord(ContactOffer offer) => switch (offer) {
  NoOffer() => {'state': 'none', 'seenN': offer.seenN, 'room': offer.room},
  ShownOffer(:final notice, :final receivedAt) => {
    'state': 'shown',
    'notice': _noticeRecord(notice),
    'receivedAt': receivedAt.epochMs,
    'seenN': offer.seenN,
    'room': offer.room,
  },
  GoneOffer(:final id, :final lastNotice) => {
    'state': 'gone',
    'id': id,
    if (lastNotice != null) 'lastNotice': _noticeRecord(lastNotice),
    'seenN': offer.seenN,
    'room': offer.room,
  },
};

Map<String, Object?> _noticeRecord(OfferNotice notice) {
  final quote = storedQuoteCurrencyCode(notice.unit, notice.currency);
  return {
    'id': notice.id,
    'n': notice.n,
    'side': notice.side.name,
    'currency': storedCurrencyCode(notice.unit, notice.currency),
    'quoteCurrency': ?quote,
    'amountMinor': notice.amount.minor,
    'feePct': notice.feePct,
    'methods': [
      for (final method in PayMethod.values)
        if (notice.methods.contains(method)) method.name,
    ],
    'createdAt': notice.createdAt.epochMs,
  };
}

ContactOffer _contactOfferFrom(Object? value) {
  if (value is! Map<String, Object?>) throw _damaged;
  final state = value['state'];
  final room = value['room'];
  if (state is! String || room is! String) throw _damaged;
  final seen = _wholeNumber(value['seenN']);
  switch (state) {
    case 'none':
      return NoOffer(room: room, seenN: seen);
    case 'shown':
      return ShownOffer(
        room: room,
        seenN: seen,
        notice: _noticeFrom(value['notice']),
        receivedAt: Instant(_wholeNumber(value['receivedAt'])),
      );
    case 'gone':
      final id = value['id'];
      if (id is! String || !isHex32(id)) throw _damaged;
      final last = value['lastNotice'];
      return GoneOffer(room: room, seenN: seen, id: id, lastNotice: last == null ? null : _noticeFrom(last));
    default:
      throw _damaged;
  }
}

// The stored notice holds the fields of the wire offer it was checked from, so the same check reads it back.
OfferNotice _noticeFrom(Object? value) {
  if (value is! Map<String, Object?>) throw _damaged;
  final checked = parseOfferNotice({...value, 't': 'offer'});
  if (checked is! OfferPosted) throw _damaged;
  return checked.offer;
}

int _wholeNumber(Object? value) {
  if (value is! num || !value.isFinite || value < 0 || value > _maxSafeInt || value != value.truncateToDouble()) {
    throw _damaged;
  }
  final whole = value.toInt();
  return whole == 0 ? 0 : whole;
}
