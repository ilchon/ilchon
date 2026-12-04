/// The rules of an offer to trade bitcoin. Pure: values go in and come out.
///
/// ```dart
/// // The names a stored or typed offer lists. Null: the list is no usable choice of methods.
/// final mine = canonicalMethods(['onchain', 'lightning', 'onchain']); // lightning, onchain
/// final theirs = canonicalMethods(['onchain']);
/// if (mine == null || theirs == null) return;
///
/// // What the screens show for the two offers.
/// final shared = commonMethods(mine, theirs); // [PayMethod.onchain]
/// ```
///
/// Sending an offer or taking it back needs a new notice number. On the other side, each contact has one
/// [ContactOffer], moved on by the notices that arrive from that contact:
///
/// ```dart
/// // Sender: a number above the last one used, even when the clock went back.
/// switch (nextNoticeNumber(lastNumber, now)) {
///   case NoticeNumbered(:final n):
///     send(n);
///   case NoticeOverflow():
///     return; // Save and send nothing.
/// }
///
/// // Receiver: check the message, then apply it. Null: drop the whole message.
/// final notice = parseOfferNotice(message);
/// if (notice == null) return;
/// final next = applyNotices(contactOfferForRoom(stored, currentRoom), [
///   ArrivedNotice(room: arrivedIn, receivedAt: now, notice: notice),
/// ]);
///
/// // The list of the contacts' offers holds the shown ones only.
/// final order = sortContactOffers(
///   [if (next case ShownOffer(:final notice, :final receivedAt)) ListedOffer(pubkey, receivedAt, notice)],
///   sort: const SortByPremium(),
///   filter: const OfferFilter(currency: Currency.krw),
/// ); // public keys, first on top
/// ```
library;

export 'contact_offer.dart';
export 'methods.dart';
export 'notice.dart';
export 'sorting.dart';
