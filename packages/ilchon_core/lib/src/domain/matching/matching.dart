/// Matching my offer with my contacts: my own offer and its edits, which contacts hear about it, and whether a
/// contact's offer can trade with mine. Pure: values go in, plans and verdicts come out.
///
/// ```dart
/// final made = MyOffer.create(
///   id: offerId,
///   side: Side.sell,
///   currency: Currency.krw,
///   amount: Money.fromMinor(100000)!,
///   premium: 1.5,
///   methods: {PayMethod.lightning},
///   createdAt: now,
///   version: 1,
///   postedAt: now,
/// );
/// final plan = planOfferDelivery(
///   myOffer: made.offer,
///   peer: contact,
///   peerStatus: AudiencePeerStatus.active,
///   isExcluded: false,
///   usableRoom: room,
///   currentEntry: null,
/// ); // SendOfferNotice
/// ```
library;

export 'audience.dart';
export 'counterparty.dart';
export 'my_offer.dart';
