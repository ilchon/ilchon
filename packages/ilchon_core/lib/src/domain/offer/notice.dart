import '../shared/currency.dart';
import '../shared/instant.dart';
import '../shared/money.dart';
import '../wire/messages.dart';

/// A received offer whose every value is in range.
final class OfferNotice {
  /// An offer with these fields.
  const OfferNotice({
    required this.id,
    required this.n,
    required this.side,
    required this.currency,
    required this.amount,
    required this.feePct,
    required this.methods,
    required this.createdAt,
  });

  /// Which offer this is.
  final RecordId id;

  /// The number of this notice about the offer: 1 to 2^53 - 1.
  final int n;

  /// Whether the sender buys or sells.
  final Side side;

  /// The fiat currency of [amount]: KRW or USD.
  final Currency currency;

  /// The amount in minor units of [currency].
  final Money amount;

  /// The premium over the market price in percent, -50 to 50.
  final double feePct;

  /// How the sender can pay or be paid.
  final MethodSet methods;

  /// When the offer was made, as the sender says. 0 when the sender gave no usable time.
  final Instant createdAt;
}

/// A checked message about a contact's offer.
sealed class ReceivedNotice {
  /// A notice.
  const ReceivedNotice();
}

/// The contact posted or changed an offer.
final class OfferPosted extends ReceivedNotice {
  /// A notice carrying [offer].
  const OfferPosted(this.offer);

  /// The offer as it now is.
  final OfferNotice offer;
}

/// The contact took an offer back.
final class OfferWithdrawn extends ReceivedNotice {
  /// Takes back the offer [id] with the notice number [n].
  const OfferWithdrawn({required this.id, required this.n});

  /// The offer taken back.
  final RecordId id;

  /// The number of this notice: 1 to 2^53 - 1.
  final int n;
}

/// Checks an offer or withdraw message as it came over the wire: an object with the wire keys, its values
/// not yet checked. Keys it does not know are ignored. The result holds the normalised values. Null, and the
/// message is dropped whole, when a value is missing, of the wrong type or out of range, or the message is of
/// another kind.
ReceivedNotice? parseOfferNotice(Map<String, Object?> message) => throw UnimplementedError();

/// The outcome of asking for a new notice number.
sealed class NoticeNumbering {
  /// An outcome.
  const NoticeNumbering();
}

/// A number was found.
final class NoticeNumbered extends NoticeNumbering {
  /// The number [n].
  const NoticeNumbered(this.n);

  /// The number to send with.
  final int n;
}

/// No number up to 2^53 - 1 is left (`notice_overflow`): nothing is to be saved or sent.
final class NoticeOverflow extends NoticeNumbering {
  /// No number left.
  const NoticeOverflow();
}

/// The number of the next notice: the later of [last] + 1 and [now] in milliseconds.
NoticeNumbering nextNoticeNumber(int last, Instant now) => throw UnimplementedError();
