import '../shared/ids.dart';
import '../wire/messages.dart';
import 'my_offer.dart';

/// Where my offer stands with one contact, as stored under `of:aud:<offerId>:<pk>`.
enum AudienceState {
  /// The offer is due to reach the contact but has not yet.
  pending,

  /// The contact was shown the offer.
  active,

  /// The contact was told the offer is gone.
  withdrawn,

  /// The contact is kept from seeing the offer.
  excluded,
}

/// The kind of notice last sent to a contact about my offer.
enum AudienceDispatchKind {
  /// The offer, new or changed.
  offer,

  /// The offer is gone.
  withdraw,
}

/// What a contact is to me when an offer notice is planned.
enum AudiencePeerStatus {
  /// A connected contact.
  active,

  /// A contact I deleted. Never told anything about my offers again.
  deleted,

  /// Someone I am not connected to. Never told anything about my offers.
  stranger,
}

/// The last notice sent to a contact about my offer.
final class AudienceDispatch {
  /// A notice of [kind] numbered [noticeNumber].
  const AudienceDispatch({
    required this.kind,
    required this.noticeNumber,
    required this.outboxKey,
    required this.lost,
    required this.published,
    this.version,
    this.receipt,
  });

  /// Whether it carried the offer or its withdrawal.
  final AudienceDispatchKind kind;

  /// The number of the notice about the offer.
  final int noticeNumber;

  /// The version of the offer it carried, null for a withdrawal.
  final int? version;

  /// The outbox key it was sent under.
  final String outboxKey;

  /// The receipt of the send, once there is one.
  final String? receipt;

  /// Whether the send was given up.
  final bool lost;

  /// Whether the network took the notice.
  final bool published;

  @override
  bool operator ==(Object other) =>
      other is AudienceDispatch &&
      other.kind == kind &&
      other.noticeNumber == noticeNumber &&
      other.version == version &&
      other.outboxKey == outboxKey &&
      other.receipt == receipt &&
      other.lost == lost &&
      other.published == published;

  @override
  int get hashCode => Object.hash(kind, noticeNumber, version, outboxKey, receipt, lost, published);

  @override
  String toString() => 'AudienceDispatch(<redacted>)';
}

/// Where one offer of mine stands with one contact.
final class OfferAudienceEntry {
  /// The [state] of offer [offerId] with [peer].
  const OfferAudienceEntry({
    required this.offerId,
    required this.peer,
    required this.state,
    this.room,
    this.handedN,
    this.last,
  });

  /// The offer.
  final RecordId offerId;

  /// The contact.
  final PeerId peer;

  /// Where the offer stands with the contact.
  final AudienceState state;

  /// The room the notices go through, once known.
  final RoomId? room;

  /// The notice number handed out for the next send, once one was.
  final int? handedN;

  /// The last notice sent, if any.
  final AudienceDispatch? last;

  @override
  bool operator ==(Object other) =>
      other is OfferAudienceEntry &&
      other.offerId == offerId &&
      other.peer == peer &&
      other.state == state &&
      other.room == room &&
      other.handedN == handedN &&
      other.last == last;

  @override
  int get hashCode => Object.hash(offerId, peer, state, room, handedN, last);

  @override
  String toString() => 'OfferAudienceEntry(<redacted>)';
}

/// Why nothing is sent to a contact.
enum SkipDeliveryReason {
  /// The contact is deleted or a stranger: they never hear about my offers.
  notActiveContact,

  /// There is no offer for them, and they were never shown one to withdraw.
  excludedAndNotShown,

  /// There is no room to send through.
  noUsableRoom,

  /// They already hold this version of the offer in this room.
  alreadyDelivered,
}

/// What to send to one contact about my offer.
sealed class OfferDeliveryPlan {
  /// A plan.
  const OfferDeliveryPlan();
}

/// Send the offer [offerId] to [peer] through [room].
final class SendOfferNotice extends OfferDeliveryPlan {
  /// A plan to send the offer.
  const SendOfferNotice({required this.offerId, required this.peer, required this.room});

  /// The offer to send.
  final RecordId offerId;

  /// Who receives it.
  final PeerId peer;

  /// The room it goes through.
  final RoomId room;

  @override
  bool operator ==(Object other) =>
      other is SendOfferNotice && other.offerId == offerId && other.peer == peer && other.room == room;

  @override
  int get hashCode => Object.hash(SendOfferNotice, offerId, peer, room);

  @override
  String toString() => 'SendOfferNotice(<redacted>)';
}

/// Tell [peer] through [room] that the offer [offerId] is gone.
final class SendWithdrawNotice extends OfferDeliveryPlan {
  /// A plan to send the withdrawal.
  const SendWithdrawNotice({required this.offerId, required this.peer, required this.room});

  /// The offer taken back.
  final RecordId offerId;

  /// Who is told.
  final PeerId peer;

  /// The room it goes through.
  final RoomId room;

  @override
  bool operator ==(Object other) =>
      other is SendWithdrawNotice && other.offerId == offerId && other.peer == peer && other.room == room;

  @override
  int get hashCode => Object.hash(SendWithdrawNotice, offerId, peer, room);

  @override
  String toString() => 'SendWithdrawNotice(<redacted>)';
}

/// Send nothing, for [reason].
final class SkipOfferDelivery extends OfferDeliveryPlan {
  /// A plan to send nothing.
  const SkipOfferDelivery(this.reason);

  /// Why nothing is sent.
  final SkipDeliveryReason reason;

  @override
  bool operator ==(Object other) => other is SkipOfferDelivery && other.reason == reason;

  @override
  int get hashCode => Object.hash(SkipOfferDelivery, reason);

  @override
  String toString() => 'SkipOfferDelivery(${reason.name})';
}

/// What to send to [peer] about [myOffer] (null when I have none).
///
/// A contact that is not active never receives anything, neither an offer nor a withdrawal, so deleting a
/// contact stays silent. An excluded contact, or any contact once I have no offer, hears at most one
/// withdrawal, and only when it was shown the offer.
OfferDeliveryPlan planOfferDelivery({
  required MyOffer? myOffer,
  required PeerId peer,
  required AudiencePeerStatus peerStatus,
  required bool isExcluded,
  required RoomId? usableRoom,
  required OfferAudienceEntry? currentEntry,
}) {
  if (peerStatus != AudiencePeerStatus.active) return const SkipOfferDelivery(SkipDeliveryReason.notActiveContact);
  if (usableRoom == null) return const SkipOfferDelivery(SkipDeliveryReason.noUsableRoom);
  if (myOffer == null || isExcluded) {
    if (currentEntry != null && currentEntry.state == AudienceState.active) {
      return SendWithdrawNotice(offerId: currentEntry.offerId, peer: peer, room: usableRoom);
    }
    return const SkipOfferDelivery(SkipDeliveryReason.excludedAndNotShown);
  }
  if (currentEntry != null &&
      currentEntry.offerId == myOffer.id &&
      currentEntry.state == AudienceState.active &&
      currentEntry.last?.version == myOffer.version &&
      currentEntry.room == usableRoom) {
    return const SkipOfferDelivery(SkipDeliveryReason.alreadyDelivered);
  }
  return SendOfferNotice(offerId: myOffer.id, peer: peer, room: usableRoom);
}
