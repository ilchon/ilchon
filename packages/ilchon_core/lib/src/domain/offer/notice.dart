import '../shared/currency.dart';
import '../shared/ids.dart';
import '../shared/instant.dart';
import '../shared/money.dart';
import '../wire/messages.dart';
import 'methods.dart';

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
    this.unit = OfferUnit.fiat,
  });

  /// Which offer this is.
  final RecordId id;

  /// The number of this notice about the offer: 1 to 2^53 - 1.
  final int n;

  /// Whether the sender buys or sells.
  final Side side;

  /// The fiat currency of [amount], or the quote currency when [unit] is [OfferUnit.sats].
  final Currency currency;

  /// The amount in minor units of [currency], or in satoshis when [unit] is [OfferUnit.sats].
  final Money amount;

  /// The premium over the market price in percent, -50 to 50.
  final double feePct;

  /// How the sender can pay or be paid.
  final MethodSet methods;

  /// When the offer was made, as the sender says. 0 when the sender gave no usable time.
  final Instant createdAt;

  /// Whether [amount] is denominated in fiat minor units or in satoshis.
  final OfferUnit unit;

  /// The methods both this offer and [other] hold, in the order [PayMethod] declares. Empty when they share
  /// none.
  List<PayMethod> commonMethodsWith(OfferNotice other) => commonMethods(methods, other.methods);

  /// Whether [other] is on the opposite side, in the same unit and currency, with a method in common: an
  /// offer the two could trade on.
  bool matchesCounterparty(OfferNotice other) =>
      side != other.side && unit == other.unit && currency == other.currency && commonMethodsWith(other).isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is OfferNotice &&
      other.id == id &&
      other.n == n &&
      other.side == side &&
      other.currency == currency &&
      other.amount == amount &&
      other.feePct == feePct &&
      _sameMethods(other.methods, methods) &&
      other.createdAt == createdAt &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(
    id,
    n,
    side,
    currency,
    amount,
    _feeHash(feePct),
    Object.hashAllUnordered(methods),
    createdAt.epochMs,
    unit,
  );
}

/// Whether [a] and [b] hold the same methods, whatever their order.
bool _sameMethods(MethodSet a, MethodSet b) => a.length == b.length && a.containsAll(b);

/// `-0.0 == 0.0` holds, so both must hash alike.
int _feeHash(double fee) => (fee == 0 ? 0.0 : fee).hashCode;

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

  @override
  bool operator ==(Object other) => other is OfferPosted && other.offer == offer;

  @override
  int get hashCode => Object.hash(OfferPosted, offer);
}

/// The contact took an offer back.
final class OfferWithdrawn extends ReceivedNotice {
  /// Takes back the offer [id] with the notice number [n].
  const OfferWithdrawn({required this.id, required this.n});

  /// The offer taken back.
  final RecordId id;

  /// The number of this notice: 1 to 2^53 - 1.
  final int n;

  @override
  bool operator ==(Object other) => other is OfferWithdrawn && other.id == id && other.n == n;

  @override
  int get hashCode => Object.hash(OfferWithdrawn, id, n);
}

/// Largest integer exact on VM, dart2js and dart2wasm (2^53 - 1).
const int _maxSafeInt = 9007199254740991;

/// Checks an offer or withdraw message as it came over the wire: an object with the wire keys, its values
/// not yet checked. Keys it does not know are ignored. The result holds the normalised values. Null, and the
/// message is dropped whole, when a value is missing, of the wrong type or out of range, or the message is of
/// another kind.
ReceivedNotice? parseOfferNotice(Map<String, Object?> message) {
  switch (_stringOrNull(message['t'])) {
    case 'offer':
      return _parseOffer(message);
    case 'withdraw':
      return _parseWithdraw(message);
    default:
      return null;
  }
}

/// The value if it is a string, else null. Switches with string cases go through this because dart2wasm
/// traps on such a switch when the value is a number.
String? _stringOrNull(Object? value) => value is String ? value : null;

/// Parses an `offer` wire object, dropping the whole message if any required value is invalid.
OfferPosted? _parseOffer(Map<String, Object?> message) {
  final id = _parseHex32(message['id']);
  final n = _parseSafeInt(message['n'], min: 1, max: _maxSafeInt);
  final side = switch (_stringOrNull(message['side'])) {
    'buy' => Side.buy,
    'sell' => Side.sell,
    _ => null,
  };
  final (OfferUnit unit, Currency currency)? unitAndCurrency = switch (_stringOrNull(message['currency'])) {
    'KRW' => (OfferUnit.fiat, Currency.krw),
    'USD' => (OfferUnit.fiat, Currency.usd),
    'SATS' => switch (_stringOrNull(message['quoteCurrency'])) {
      null when !message.containsKey('quoteCurrency') || message['quoteCurrency'] == null => (
        OfferUnit.sats,
        Currency.krw,
      ),
      'KRW' => (OfferUnit.sats, Currency.krw),
      'USD' => (OfferUnit.sats, Currency.usd),
      _ => null,
    },
    _ => null,
  };
  final rawAmount = _parseSafeInt(message['amountMinor'], min: 1, max: maxMinor);
  final amount = rawAmount == null ? null : Money.fromMinor(rawAmount);
  final feePct = _parseFeePct(message['feePct']);
  final methods = _parseMethods(message['methods']);
  final createdAt = _parseCreatedAt(message['createdAt']);
  if (id == null ||
      n == null ||
      side == null ||
      unitAndCurrency == null ||
      amount == null ||
      feePct == null ||
      methods == null ||
      createdAt == null) {
    return null;
  }
  return OfferPosted(
    OfferNotice(
      id: id,
      n: n,
      side: side,
      currency: unitAndCurrency.$2,
      amount: amount,
      feePct: feePct,
      methods: methods,
      createdAt: createdAt,
      unit: unitAndCurrency.$1,
    ),
  );
}

/// Parses a `withdraw` wire object; extra offer fields are ignored so old or extended payloads still withdraw.
OfferWithdrawn? _parseWithdraw(Map<String, Object?> message) {
  final id = _parseHex32(message['id']);
  final n = _parseSafeInt(message['n'], min: 1, max: _maxSafeInt);
  if (id == null || n == null) return null;
  return OfferWithdrawn(id: id, n: n);
}

/// Accepts only 32 lowercase ASCII hex digits so offer ids have one canonical wire form.
RecordId? _parseHex32(Object? value) => value is String && isHex32(value) ? value : null;

/// Checks [value] as a whole number within `[min, max]`, normalising `-0.0` so dart2js matches the VM.
int? _parseSafeInt(Object? value, {required int min, required int max}) {
  if (value is! num || !value.isFinite) return null;
  if (value < min || value > max) return null;
  if (value != value.truncateToDouble()) return null;
  final result = value.toInt();
  return result == 0 ? 0 : result;
}

/// Checks a finite fee percentage in `[-50, 50]`, collapsing `-0.0` to `0.0` for consistent output.
double? _parseFeePct(Object? value) {
  if (value is! num || !value.isFinite || value < -50 || value > 50) return null;
  return value == 0 ? 0.0 : value.toDouble();
}

/// Extracts a non-empty canonical method set from a decoded JSON list.
MethodSet? _parseMethods(Object? value) {
  if (value is! List<Object?>) return null;
  final names = <String>[];
  for (final item in value) {
    if (item is! String) return null;
    names.add(item);
  }
  return canonicalMethods(names);
}

/// Missing or non-finite timestamps fall back to epoch 0; finite out-of-range or fractional ones reject the offer.
Instant? _parseCreatedAt(Object? value) {
  if (value is! num || !value.isFinite) return const Instant(0);
  final ms = _parseSafeInt(value, min: 0, max: _maxSafeInt);
  return ms == null ? null : Instant(ms);
}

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

  @override
  bool operator ==(Object other) => other is NoticeNumbered && other.n == n;

  @override
  int get hashCode => Object.hash(NoticeNumbered, n);
}

/// No number up to 2^53 - 1 is left (`notice_overflow`): nothing is to be saved or sent.
final class NoticeOverflow extends NoticeNumbering {
  /// No number left.
  const NoticeOverflow();

  @override
  bool operator ==(Object other) => other is NoticeOverflow;

  @override
  int get hashCode => (NoticeOverflow).hashCode;
}

/// The number of the next notice: the later of [last] + 1 and [now] in milliseconds.
NoticeNumbering nextNoticeNumber(int last, Instant now) {
  // Check against 2^53 - 1 before adding so dart2js never rounds 2^53 + 1 back down.
  if (last >= _maxSafeInt || now.epochMs > _maxSafeInt) return const NoticeOverflow();
  final next = last + 1;
  return NoticeNumbered(next >= now.epochMs ? next : now.epochMs);
}
