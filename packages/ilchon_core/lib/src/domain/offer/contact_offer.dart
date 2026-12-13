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

  /// This state after [event]. An event of another room, or a notice numbered no higher than [seenN], leaves
  /// it as it is. A withdrawal keeps the offer as it was shown when the offer withdrawn is the one on show.
  ContactOffer apply(ArrivedNotice event) {
    if (event.room != room) return this;
    switch (event.notice) {
      case OfferPosted(:final offer):
        if (offer.n <= seenN) return this;
        return ShownOffer(room: room, seenN: offer.n, notice: offer, receivedAt: event.receivedAt);
      case OfferWithdrawn(:final id, :final n):
        if (n <= seenN) return this;
        final lastNotice = switch (this) {
          ShownOffer(:final notice) when notice.id == id => notice,
          _ => null,
        };
        return GoneOffer(room: room, seenN: n, id: id, lastNotice: lastNotice);
    }
  }

  /// This state after [events], taken in order with [apply].
  ContactOffer applyAll(Iterable<ArrivedNotice> events) => events.fold(this, (state, event) => state.apply(event));
}

/// Nothing was received.
final class NoOffer extends ContactOffer {
  /// Nothing received in [room].
  const NoOffer({required super.room, super.seenN = 0});

  @override
  bool operator ==(Object other) => other is NoOffer && other.room == room && other.seenN == seenN;

  @override
  int get hashCode => Object.hash(NoOffer, room, seenN);
}

/// An offer is on show.
final class ShownOffer extends ContactOffer {
  /// [notice], received at [receivedAt].
  const ShownOffer({required super.room, required super.seenN, required this.notice, required this.receivedAt});

  /// The offer on show.
  final OfferNotice notice;

  /// When this version of the offer arrived, by my clock.
  final Instant receivedAt;

  @override
  bool operator ==(Object other) =>
      other is ShownOffer &&
      other.room == room &&
      other.seenN == seenN &&
      other.notice == notice &&
      other.receivedAt == receivedAt;

  @override
  int get hashCode => Object.hash(ShownOffer, room, seenN, notice, receivedAt.epochMs);
}

/// The contact's offer is gone.
final class GoneOffer extends ContactOffer {
  /// The offer [id] is gone.
  const GoneOffer({required super.room, required super.seenN, required this.id, this.lastNotice});

  /// The offer taken back.
  final RecordId id;

  /// The offer as it was shown just before, null unless the offer [id] was on show then.
  final OfferNotice? lastNotice;

  @override
  bool operator ==(Object other) =>
      other is GoneOffer &&
      other.room == room &&
      other.seenN == seenN &&
      other.id == id &&
      other.lastNotice == lastNotice;

  @override
  int get hashCode => Object.hash(GoneOffer, room, seenN, id, lastNotice);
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

  @override
  bool operator ==(Object other) =>
      other is ArrivedNotice && other.room == room && other.receivedAt == receivedAt && other.notice == notice;

  @override
  int get hashCode => Object.hash(room, receivedAt.epochMs, notice);
}

/// The state to go on from while the contact is connected in [room]: [stored] if it belongs to [room],
/// otherwise, or with nothing stored, [room] with nothing received.
ContactOffer contactOfferForRoom(ContactOffer? stored, String room) =>
    stored != null && stored.room == room ? stored : NoOffer(room: room);

/// [start] after [events], taken in order. An event of a room other than that of [start] is dropped, and so
/// is a notice numbered no higher than the largest accepted one.
ContactOffer applyNotices(ContactOffer start, Iterable<ArrivedNotice> events) => start.applyAll(events);
