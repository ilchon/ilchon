import '../shared/instant.dart';
import '../wire/messages.dart';
import 'notice.dart';

/// What I hold about the offer of one contact.
sealed class ContactOffer {
  /// A state reached in [room] with [seenN] as the largest accepted notice number.
  const ContactOffer({required this.room, required this.seenN});

  /// The room the accepted notices came from.
  final String room;

  /// The largest notice number accepted from the contact, 0 before the first.
  final int seenN;
}

/// Nothing was received.
final class NoOffer extends ContactOffer {
  /// Nothing received in [room].
  const NoOffer({required super.room, super.seenN = 0});
}

/// An offer is on show.
final class ShownOffer extends ContactOffer {
  /// [notice], received at [receivedAt].
  const ShownOffer({required super.room, required super.seenN, required this.notice, required this.receivedAt});

  /// The offer on show.
  final OfferNotice notice;

  /// When this version of the offer arrived, by my clock.
  final Instant receivedAt;
}

/// The contact's offer is gone.
final class GoneOffer extends ContactOffer {
  /// The offer [id] is gone.
  const GoneOffer({required super.room, required super.seenN, required this.id, this.lastNotice});

  /// The offer taken back.
  final RecordId id;

  /// The offer as it was shown just before, null unless the offer [id] was on show then.
  final OfferNotice? lastNotice;
}

/// A notice and where and when it arrived.
final class ArrivedNotice {
  /// [notice], which came from [room] at [receivedAt].
  const ArrivedNotice({required this.room, required this.receivedAt, required this.notice});

  /// The room it came from.
  final String room;

  /// When it arrived, by my clock.
  final Instant receivedAt;

  /// What it says.
  final ReceivedNotice notice;
}

/// The state to go on from while the contact is connected in [room]: [stored] if it belongs to [room],
/// otherwise, or with nothing stored, [room] with nothing received.
ContactOffer contactOfferForRoom(ContactOffer? stored, String room) => throw UnimplementedError();

/// [start] after [events], taken in order. An event of a room other than that of [start] is dropped, and so
/// is a notice numbered no higher than the largest accepted one.
ContactOffer applyNotices(ContactOffer start, Iterable<ArrivedNotice> events) => throw UnimplementedError();
