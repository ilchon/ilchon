import 'dart:typed_data';

import '../../domain/offer/offer.dart';
import '../ports/clock.dart';
import '../storage/typed_store.dart';

/// The contacts' offers as they arrive, the list of them, and the numbers of this device's own notices.
///
/// ```dart
/// final board = OfferBoardUseCase(store: store, clock: clock);
/// await board.receiveNotice(pubkey: pk, room: room, wireMessage: message); // null: message dropped
/// final list = await board.listOffers(sort: const SortByPremium());
/// switch (await board.allocateNoticeNumber()) {
///   case NoticeNumbered(:final n):
///     send(n);
///   case NoticeOverflow():
///     return;
/// }
/// ```
final class OfferBoardUseCase {
  /// A board kept in [store], timed by [clock].
  const OfferBoardUseCase({required this._store, required this._clock});

  final TypedStore _store;
  final Clock _clock;

  /// Takes in [wireMessage], a notice from the contact [pubkey] that arrived in [room], and stores the
  /// contact's offer after it. Returns that offer, or null when the message is no valid notice and nothing was
  /// stored. With [expect], the write happens only while the stored write token still matches it.
  Future<ContactOffer?> receiveNotice({
    required String pubkey,
    required String room,
    required Map<String, Object?> wireMessage,
    Uint8List? expect,
  }) async {
    final notice = parseOfferNotice(wireMessage);
    if (notice == null) return null;
    final stored = await _store.readContactOffer(pubkey);
    final arrived = ArrivedNotice(room: room, receivedAt: _clock.now(), notice: notice);
    final next = contactOfferForRoom(stored, room).apply(arrived);
    await _store.write([_store.putContactOfferOp(pubkey, next)], expect: expect);
    return next;
  }

  /// The contacts' offers on show that pass [filter], in the order of [sort].
  Future<List<ListedOffer>> listOffers({
    OfferSort sort = const SortByRecent(),
    OfferFilter filter = const OfferFilter(),
  }) async {
    final all = await _store.readAllContactOffers();
    final shownByKey = <String, ListedOffer>{
      for (final MapEntry(key: pubkey, value: offer) in all.entries)
        if (offer case ShownOffer(:final notice, :final receivedAt)) pubkey: ListedOffer(pubkey, receivedAt, notice),
    };
    final ordered = sortContactOffers(shownByKey.values.toList(), sort: sort, filter: filter);
    return [for (final pubkey in ordered) shownByKey[pubkey]!];
  }

  /// The number of this device's next notice, stored as the last one used before it is returned. Nothing is
  /// stored on [NoticeOverflow]. With [expect], the write happens only while the stored write token still
  /// matches it.
  Future<NoticeNumbering> allocateNoticeNumber({Uint8List? expect}) async {
    final last = await _store.readOfferSeq();
    final numbering = nextNoticeNumber(last, _clock.now());
    if (numbering case NoticeNumbered(:final n)) {
      await _store.write([_store.putOfferSeqOp(n)], expect: expect);
    }
    return numbering;
  }
}
