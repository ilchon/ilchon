import 'dart:math';

import '../shared/currency.dart';
import '../shared/instant.dart';
import '../shared/money.dart';
import '../wire/messages.dart';
import 'my_offer.dart';

/// The offer a contact showed me, reduced to what matching needs.
final class CounterpartyOfferSummary {
  /// A summary of these values. A `-0.0` [feePct] counts as `0.0`.
  CounterpartyOfferSummary({
    required this.id,
    required this.side,
    required this.currency,
    required this.amount,
    required double feePct,
    required MethodSet methods,
    required this.createdAt,
  }) : feePct = feePct == 0 ? 0.0 : feePct,
       methods = Set.unmodifiable(PayMethod.values.where(methods.contains));

  /// Which offer this is.
  final RecordId id;

  /// Whether the contact buys or sells bitcoin.
  final Side side;

  /// The fiat currency of [amount].
  final Currency currency;

  /// How much the contact has open.
  final Money amount;

  /// The premium over the market price, in percent. Never `-0.0`.
  final double feePct;

  /// How the contact can pay or be paid, in the order of [PayMethod.values].
  final MethodSet methods;

  /// When the contact made the offer, as they say.
  final Instant createdAt;

  @override
  bool operator ==(Object other) =>
      other is CounterpartyOfferSummary &&
      other.id == id &&
      other.side == side &&
      other.currency == currency &&
      other.amount == amount &&
      other.feePct == feePct &&
      other.methods.length == methods.length &&
      other.methods.containsAll(methods) &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, side, currency, amount, feePct, Object.hashAll(methods), createdAt);

  @override
  String toString() => 'CounterpartyOfferSummary(<redacted>)';
}

/// Whether my offer and a contact's can trade, and on what terms.
final class CounterpartyCompatibility {
  /// A result of these values.
  const CounterpartyCompatibility({required this.compatible, required this.sharedMethods, this.tradableAmount});

  /// The offers can trade with each other.
  final bool compatible;

  /// The methods both offers accept, in the order of [PayMethod.values]. Empty when not [compatible].
  final List<PayMethod> sharedMethods;

  /// The smaller of the two open amounts, null when not [compatible].
  final Money? tradableAmount;

  @override
  bool operator ==(Object other) =>
      other is CounterpartyCompatibility &&
      other.compatible == compatible &&
      other.tradableAmount == tradableAmount &&
      other.sharedMethods.length == sharedMethods.length &&
      Iterable<int>.generate(sharedMethods.length).every((i) => other.sharedMethods[i] == sharedMethods[i]);

  @override
  int get hashCode => Object.hash(compatible, Object.hashAll(sharedMethods), tradableAmount);

  @override
  String toString() => 'CounterpartyCompatibility(compatible: $compatible)';
}

const CounterpartyCompatibility _incompatible = CounterpartyCompatibility(compatible: false, sharedMethods: []);

/// Whether [mine] and [theirs] can trade: opposite sides, the same currency and at least one shared method.
CounterpartyCompatibility evaluateCounterpartyCompatibility(MyOffer? mine, CounterpartyOfferSummary? theirs) {
  if (mine == null || theirs == null) return _incompatible;
  if (mine.side == theirs.side || mine.currency != theirs.currency) return _incompatible;
  final shared = List<PayMethod>.unmodifiable(
    PayMethod.values.where((m) => mine.methods.contains(m) && theirs.methods.contains(m)),
  );
  if (shared.isEmpty) return _incompatible;
  return CounterpartyCompatibility(
    compatible: true,
    sharedMethods: shared,
    tradableAmount: Money.fromMinor(min(mine.amount.minor, theirs.amount.minor)),
  );
}
