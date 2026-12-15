import '../shared/currency.dart';
import '../shared/ids.dart';
import '../shared/instant.dart';
import '../shared/money.dart';
import '../wire/messages.dart';

/// The currencies an offer of mine can be posted in. Yen stays out: the notices contacts accept carry only won
/// and dollars.
const Set<Currency> activeOfferCurrencies = {Currency.krw, Currency.usd};

/// The lowest premium over the market price an offer may ask, in percent.
const double minOfferFeePct = -50.0;

/// The highest premium over the market price an offer may ask, in percent.
const double maxOfferFeePct = 50.0;

/// Why [MyOffer.create] refused the values it was given.
enum OfferValidationProblem {
  /// The id is not 32 lowercase hex characters.
  invalidId,

  /// The currency is not one of [activeOfferCurrencies].
  unsupportedCurrency,

  /// The premium is not a finite number from [minOfferFeePct] to [maxOfferFeePct].
  feeOutOfRange,

  /// No payment method was chosen.
  emptyMethods,

  /// The version is below 1.
  invalidVersion,
}

/// How long an active offer stays live before automatic withdrawal (7 days).
const int offerTtlMs = 604800000;

/// My own offer, as stored under `of:mine`. Only [create] makes one, so every offer holds valid values.
final class MyOffer {
  const MyOffer._({
    required this.id,
    required this.side,
    required this.currency,
    required this.amount,
    required this.premium,
    required this.methods,
    required this.createdAt,
    required this.version,
    required this.postedAt,
    this.unit = OfferUnit.fiat,
  });

  /// Which offer this is: 32 lowercase hex characters.
  final RecordId id;

  /// Whether I buy or sell bitcoin.
  final Side side;

  /// The fiat currency of [amount], or the quote currency when [unit] is [OfferUnit.sats].
  final Currency currency;

  /// How much is still open to trade.
  final Money amount;

  /// The premium over the market price, in percent. Never `-0.0`.
  final double premium;

  /// How I can pay or be paid, in the order of [PayMethod.values]. Unmodifiable and never empty.
  final MethodSet methods;

  /// When the offer was first made.
  final Instant createdAt;

  /// Raised by one on every change, starting at 1.
  final int version;

  /// When this version was posted.
  final Instant postedAt;

  /// Whether [amount] is denominated in fiat minor units or in satoshis.
  final OfferUnit unit;

  /// When this offer automatically expires (7 days after [postedAt]).
  Instant get expiresAt => Instant(postedAt.epochMs + offerTtlMs);

  /// An offer of these values, or the first problem with them. A `-0.0` premium becomes `0.0` and [methods]
  /// are put in the order of [PayMethod.values].
  static ({MyOffer? offer, OfferValidationProblem? problem}) create({
    required RecordId id,
    required Side side,
    required Currency currency,
    required Money amount,
    required double premium,
    required MethodSet methods,
    required Instant createdAt,
    required int version,
    required Instant postedAt,
    OfferUnit unit = OfferUnit.fiat,
  }) {
    final problem = _problemOf(id: id, currency: currency, premium: premium, methods: methods, version: version);
    if (problem != null) return (offer: null, problem: problem);
    final offer = MyOffer._(
      id: id,
      side: side,
      currency: currency,
      amount: amount,
      premium: premium == 0 ? 0.0 : premium,
      methods: _canonical(methods),
      createdAt: createdAt,
      version: version,
      postedAt: postedAt,
      unit: unit,
    );
    return (offer: offer, problem: null);
  }

  /// What is left after a trade of [traded] against this offer.
  DeductionResult deduct(Money traded) {
    if (traded.minor > amount.minor) return const DeductionExceedsOpen();
    if (traded.minor == amount.minor) return const OfferExhausted();
    final left = Money.fromMinor(amount.minor - traded.minor)!;
    return OfferReduced(_copy(amount: left, version: version + 1));
  }

  /// This offer with the given values changed and [version] raised by one. The id and [createdAt] stay.
  ///
  /// Throws an [ArgumentError] when a new value is one [create] would refuse.
  MyOffer revise({
    Side? side,
    Currency? currency,
    Money? amount,
    double? premium,
    MethodSet? methods,
    Instant? postedAt,
    OfferUnit? unit,
  }) {
    final nextCurrency = currency ?? this.currency;
    final nextPremium = premium ?? this.premium;
    final nextMethods = methods ?? this.methods;
    final problem = _problemOf(
      id: id,
      currency: nextCurrency,
      premium: nextPremium,
      methods: nextMethods,
      version: version + 1,
    );
    if (problem != null) throw ArgumentError('the revised offer is not valid: ${problem.name}');
    return MyOffer._(
      id: id,
      side: side ?? this.side,
      currency: nextCurrency,
      amount: amount ?? this.amount,
      premium: nextPremium == 0 ? 0.0 : nextPremium,
      methods: _canonical(nextMethods),
      createdAt: createdAt,
      version: version + 1,
      postedAt: postedAt ?? this.postedAt,
      unit: unit ?? this.unit,
    );
  }

  MyOffer _copy({required Money amount, required int version}) => MyOffer._(
    id: id,
    side: side,
    currency: currency,
    amount: amount,
    premium: premium,
    methods: methods,
    createdAt: createdAt,
    version: version,
    postedAt: postedAt,
    unit: unit,
  );

  @override
  bool operator ==(Object other) =>
      other is MyOffer &&
      other.id == id &&
      other.side == side &&
      other.currency == currency &&
      other.amount == amount &&
      other.premium == premium &&
      _sameMethods(other.methods, methods) &&
      other.createdAt == createdAt &&
      other.version == version &&
      other.postedAt == postedAt &&
      other.unit == unit;

  @override
  int get hashCode =>
      Object.hash(id, side, currency, amount, premium, Object.hashAll(methods), createdAt, version, postedAt, unit);

  @override
  String toString() => 'MyOffer(<redacted>)';
}

OfferValidationProblem? _problemOf({
  required RecordId id,
  required Currency currency,
  required double premium,
  required MethodSet methods,
  required int version,
}) {
  if (!isHex32(id)) return OfferValidationProblem.invalidId;
  if (!activeOfferCurrencies.contains(currency)) return OfferValidationProblem.unsupportedCurrency;
  if (!premium.isFinite || premium < minOfferFeePct || premium > maxOfferFeePct) {
    return OfferValidationProblem.feeOutOfRange;
  }
  if (methods.isEmpty) return OfferValidationProblem.emptyMethods;
  if (version < 1) return OfferValidationProblem.invalidVersion;
  return null;
}

MethodSet _canonical(MethodSet methods) => Set.unmodifiable(PayMethod.values.where(methods.contains));

// Whether the two sets hold the same methods, whatever their order.
bool _sameMethods(MethodSet a, MethodSet b) => a.length == b.length && a.containsAll(b);

/// How far an edit of my offer reaches.
enum OfferEditImpact {
  /// Nothing a contact sees changed.
  noChange,

  /// Only the amount or the premium changed: contacts that matched still match.
  termsOnly,

  /// The side, the currency or the methods changed: who matches must be worked out again.
  identityChanged,
}

/// How far the edit from [previous] to [next] reaches.
OfferEditImpact classifyOfferEdit(MyOffer previous, MyOffer next) {
  if (previous.side != next.side ||
      previous.currency != next.currency ||
      previous.unit != next.unit ||
      !_sameMethods(previous.methods, next.methods)) {
    return OfferEditImpact.identityChanged;
  }
  if (previous.amount != next.amount || previous.premium != next.premium) return OfferEditImpact.termsOnly;
  return OfferEditImpact.noChange;
}

/// What a trade does to my offer.
sealed class DeductionResult {
  /// A result.
  const DeductionResult();
}

/// Part of the offer is left open.
final class OfferReduced extends DeductionResult {
  /// The offer is now [updated].
  const OfferReduced(this.updated);

  /// The offer with the smaller amount and the next version.
  final MyOffer updated;

  @override
  bool operator ==(Object other) => other is OfferReduced && other.updated == updated;

  @override
  int get hashCode => Object.hash(OfferReduced, updated);

  @override
  String toString() => 'OfferReduced(<redacted>)';
}

/// The whole open amount was traded: the offer is over.
final class OfferExhausted extends DeductionResult {
  /// The offer is over.
  const OfferExhausted();

  @override
  bool operator ==(Object other) => other is OfferExhausted;

  @override
  int get hashCode => (OfferExhausted).hashCode;

  @override
  String toString() => 'OfferExhausted()';
}

/// More was traded than the offer has open: nothing changes.
final class DeductionExceedsOpen extends DeductionResult {
  /// The trade is larger than the open amount.
  const DeductionExceedsOpen();

  @override
  bool operator ==(Object other) => other is DeductionExceedsOpen;

  @override
  int get hashCode => (DeductionExceedsOpen).hashCode;

  @override
  String toString() => 'DeductionExceedsOpen()';
}
