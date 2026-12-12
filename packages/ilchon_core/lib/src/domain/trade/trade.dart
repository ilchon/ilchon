/// The trade room with one contact: the guide steps of each side, the entries a room keeps, which payment card
/// is the one to pay, and whether a completion can be marked. Pure: entries and times go in, views come out.
///
/// ```dart
/// final views = evaluateTradeCards(
///   myOffer: offer,
///   isMatched: true,
///   entries: room,
///   cards: cardsInRoom,
///   now: now,
/// );
/// final outcome = validateMarkDone(
///   isActiveContact: true,
///   myOffer: offer,
///   currency: Currency.krw,
///   tradedAmount: Money.fromMinor(50000)!,
/// ); // MarkDoneAccepted(OfferReduced(...)) or MarkDoneAccepted(OfferExhausted())
/// ```
library;

export 'room_entry.dart';
export 'trade_state.dart';
export 'trade_step.dart';
