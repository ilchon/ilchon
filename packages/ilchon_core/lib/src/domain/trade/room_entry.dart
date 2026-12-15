import '../shared/currency.dart';
import '../shared/ids.dart';
import '../shared/instant.dart';
import '../shared/money.dart';
import '../shared/web_text.dart';
import '../wire/messages.dart';

/// The most UTF-16 units a chat message may hold.
const int chatMaxLength = 2000;

/// The most entries a room keeps.
const int roomCap = 200;

/// How many entries of finished trades a room keeps at least.
const int tradeKeep = 50;

/// How many of the contact's own entries a room keeps at least.
const int roomPeerFloor = 50;

/// How far a message of mine got.
enum ChatSendStatus {
  /// Still being sent.
  sending,

  /// The network took it.
  sent,

  /// The send failed.
  failed,
}

/// Whose offer an offer reference points to.
enum OfferRefOwner {
  /// My offer.
  me,

  /// The contact's offer.
  peer,
}

/// Why a message cannot be sent.
enum ChatValidationProblem {
  /// Nothing but whitespace.
  empty,

  /// Longer than [chatMaxLength].
  tooLong,
}

/// The message to send for what was typed in [raw], trimmed as the web trims, or the problem with it.
({String? text, ChatValidationProblem? problem}) validateOutgoingChat(String raw) {
  final text = trimJsWhitespace(raw);
  if (text.isEmpty) return (text: null, problem: ChatValidationProblem.empty);
  if (text.length > chatMaxLength) return (text: null, problem: ChatValidationProblem.tooLong);
  return (text: text, problem: null);
}

/// A received message cut to [chatMaxLength] units, without splitting a surrogate pair.
String truncateIncomingChat(String raw) => cutUtf16(raw, chatMaxLength);

/// One entry of a trade room, as stored under `tr:room:<pk>`.
sealed class TradeRoomEntry {
  /// An entry [id] in the room of [contactId], written by me when [mine], at [at] by my clock.
  const TradeRoomEntry({required this.id, required this.contactId, required this.mine, required this.at});

  /// Which entry this is.
  final RecordId id;

  /// The contact whose room holds it.
  final PeerId contactId;

  /// I wrote it.
  final bool mine;

  /// When it was written, by my clock.
  final Instant at;

  bool _sameCommon(TradeRoomEntry other) =>
      other.id == id && other.contactId == contactId && other.mine == mine && other.at == at;
}

/// A chat message.
final class TextRoomEntry extends TradeRoomEntry {
  /// A message [text].
  const TextRoomEntry({
    required super.id,
    required super.contactId,
    required super.mine,
    required super.at,
    required this.text,
    this.status,
    this.basisOfferId,
    this.amount,
    this.method,
  });

  /// What was said.
  final String text;

  /// How far my message got; null for the contact's.
  final ChatSendStatus? status;

  /// The offer the message was written against, if any.
  final RecordId? basisOfferId;

  /// The amount the message is about, if any.
  final Money? amount;

  /// The payment method the message is about, if any.
  final PayMethod? method;

  @override
  bool operator ==(Object other) =>
      other is TextRoomEntry &&
      _sameCommon(other) &&
      other.text == text &&
      other.status == status &&
      other.basisOfferId == basisOfferId &&
      other.amount == amount &&
      other.method == method;

  @override
  int get hashCode => Object.hash(TextRoomEntry, id, contactId, mine, at, text, status, basisOfferId, amount, method);

  @override
  String toString() => 'TextRoomEntry(<redacted>)';
}

/// A pointer to an offer.
final class OfferRefRoomEntry extends TradeRoomEntry {
  /// A pointer to [owner]'s offer [offerId].
  const OfferRefRoomEntry({
    required super.id,
    required super.contactId,
    required super.mine,
    required super.at,
    required this.owner,
    required this.offerId,
  });

  /// Whose offer it is.
  final OfferRefOwner owner;

  /// The offer.
  final RecordId offerId;

  @override
  bool operator ==(Object other) =>
      other is OfferRefRoomEntry && _sameCommon(other) && other.owner == owner && other.offerId == offerId;

  @override
  int get hashCode => Object.hash(OfferRefRoomEntry, id, contactId, mine, at, owner, offerId);

  @override
  String toString() => 'OfferRefRoomEntry(<redacted>)';
}

/// A completed trade, marked by one side.
///
/// Only the contact's completion may name the offer of theirs it was based on: mine never carries one, and the
/// two constructors make that the only shape there is.
final class DoneRoomEntry extends TradeRoomEntry {
  /// My completion of [amount] in [currency] (or satoshis when [unit] is [OfferUnit.sats]) against my offer [offerId].
  const DoneRoomEntry.mine({
    required super.id,
    required super.contactId,
    required super.at,
    required this.amount,
    required this.currency,
    required this.offerId,
    this.status,
    this.unit = OfferUnit.fiat,
  }) : basisOfferId = null,
       super(mine: true);

  /// The contact's completion of [amount] in [currency] (or satoshis when [unit] is [OfferUnit.sats]) against their offer [offerId].
  const DoneRoomEntry.theirs({
    required super.id,
    required super.contactId,
    required super.at,
    required this.amount,
    required this.currency,
    required this.offerId,
    this.status,
    this.basisOfferId,
    this.unit = OfferUnit.fiat,
  }) : super(mine: false);

  /// How much was traded.
  final Money amount;

  /// The fiat currency of [amount], or the quote currency when [unit] is [OfferUnit.sats].
  final Currency currency;

  /// Whether [amount] is denominated in fiat minor units or in satoshis.
  final OfferUnit unit;

  /// How far my completion got; null for the contact's.
  final ChatSendStatus? status;

  /// The offer of whoever marked the completion.
  final RecordId offerId;

  /// The offer of the other side the completion was based on. Always null on mine.
  final RecordId? basisOfferId;

  @override
  bool operator ==(Object other) =>
      other is DoneRoomEntry &&
      _sameCommon(other) &&
      other.amount == amount &&
      other.currency == currency &&
      other.unit == unit &&
      other.status == status &&
      other.offerId == offerId &&
      other.basisOfferId == basisOfferId;

  @override
  int get hashCode =>
      Object.hash(DoneRoomEntry, id, contactId, mine, at, amount, currency, unit, status, offerId, basisOfferId);

  @override
  String toString() => 'DoneRoomEntry(<redacted>)';
}

/// A marker that an offer changed.
final class ChangedRoomEntry extends TradeRoomEntry {
  /// The offer [offerId] changed.
  const ChangedRoomEntry({
    required super.id,
    required super.contactId,
    required super.mine,
    required super.at,
    required this.offerId,
  });

  /// The offer that changed.
  final RecordId offerId;

  @override
  bool operator ==(Object other) => other is ChangedRoomEntry && _sameCommon(other) && other.offerId == offerId;

  @override
  int get hashCode => Object.hash(ChangedRoomEntry, id, contactId, mine, at, offerId);

  @override
  String toString() => 'ChangedRoomEntry(<redacted>)';
}

/// An answer to a scam check before paying.
final class ScamCheckRoomEntry extends TradeRoomEntry {
  /// [answer] to the check [gate], for the card [cardId] when there is one.
  const ScamCheckRoomEntry({
    required super.id,
    required super.contactId,
    required super.mine,
    required super.at,
    required this.gate,
    required this.answer,
    this.cardId,
  });

  /// Which check was asked.
  final String gate;

  /// What was answered.
  final String answer;

  /// The payment card the check was for, if any.
  final String? cardId;

  @override
  bool operator ==(Object other) =>
      other is ScamCheckRoomEntry &&
      _sameCommon(other) &&
      other.gate == gate &&
      other.answer == answer &&
      other.cardId == cardId;

  @override
  int get hashCode => Object.hash(ScamCheckRoomEntry, id, contactId, mine, at, gate, answer, cardId);

  @override
  String toString() => 'ScamCheckRoomEntry(<redacted>)';
}

/// A marker that the contact speaks a newer version of the app.
final class PeerNewerRoomEntry extends TradeRoomEntry {
  /// The marker.
  const PeerNewerRoomEntry({required super.id, required super.contactId, required super.mine, required super.at});

  @override
  bool operator ==(Object other) => other is PeerNewerRoomEntry && _sameCommon(other);

  @override
  int get hashCode => Object.hash(PeerNewerRoomEntry, id, contactId, mine, at);

  @override
  String toString() => 'PeerNewerRoomEntry(<redacted>)';
}
