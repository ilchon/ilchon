import '../shared/currency.dart';
import '../shared/instant.dart';
import '../shared/money.dart';
import '../wire/messages.dart';
import 'notice.dart';

/// A contact's shown offer, as a line of the offer list.
final class ListedOffer {
  /// The offer of the contact [pubkey].
  const ListedOffer(this.pubkey, this.receivedAt, this.offer);

  /// The contact's public key.
  final String pubkey;

  /// When the offer arrived.
  final Instant receivedAt;

  /// The offer.
  final OfferNotice offer;

  @override
  bool operator ==(Object other) =>
      other is ListedOffer && other.pubkey == pubkey && other.receivedAt == receivedAt && other.offer == offer;

  @override
  int get hashCode => Object.hash(pubkey, receivedAt.epochMs, offer);
}

/// The order of the offer list. Offers an order does not tell apart go latest received first, then by
/// public key.
sealed class OfferSort {
  /// An order.
  const OfferSort();
}

/// Latest received first.
final class SortByRecent extends OfferSort {
  /// By time of arrival.
  const SortByRecent();

  @override
  bool operator ==(Object other) => other is SortByRecent;

  @override
  int get hashCode => (SortByRecent).hashCode;
}

/// Amounts of [currency] closest to [target] first, offers of other currencies after them, latest first.
/// When the list is filtered to another currency, the order is that of [SortByRecent].
final class SortByAmountCloseness extends OfferSort {
  /// Closest to [target] in [currency].
  const SortByAmountCloseness(this.currency, this.target);

  /// The currency [target] is in.
  final Currency currency;

  /// The amount wanted.
  final Money target;

  @override
  bool operator ==(Object other) =>
      other is SortByAmountCloseness && other.currency == currency && other.target == target;

  @override
  int get hashCode => Object.hash(SortByAmountCloseness, currency, target);
}

/// The best premium for me first: offers to sell from the lowest, then offers to buy from the highest.
final class SortByPremium extends OfferSort {
  /// By premium.
  const SortByPremium();

  @override
  bool operator ==(Object other) => other is SortByPremium;

  @override
  int get hashCode => (SortByPremium).hashCode;
}

/// Which offers the list holds. A null field leaves nothing out.
final class OfferFilter {
  /// Only offers of [currency] and of [side].
  const OfferFilter({this.currency, this.side});

  /// The currency wanted.
  final Currency? currency;

  /// The side of the contact's offer wanted.
  final Side? side;

  @override
  bool operator ==(Object other) => other is OfferFilter && other.currency == currency && other.side == side;

  @override
  int get hashCode => Object.hash(OfferFilter, currency, side);
}

/// The public keys of the offers of [list] that pass [filter], in the order of [sort].
List<String> sortContactOffers(
  List<ListedOffer> list, {
  OfferSort sort = const SortByRecent(),
  OfferFilter filter = const OfferFilter(),
}) {
  final filtered = [
    for (final item in list)
      if ((filter.currency == null || item.offer.currency == filter.currency) &&
          (filter.side == null || item.offer.side == filter.side))
        item,
  ];
  final int Function(ListedOffer, ListedOffer) compare = switch (sort) {
    SortByRecent() => _compareRecent,
    SortByAmountCloseness(:final currency, :final target) =>
      filter.currency != null && filter.currency != currency
          ? _compareRecent
          : (a, b) => _compareCloseness(a, b, currency, target),
    SortByPremium() => _comparePremium,
  };
  filtered.sort(compare);
  return [for (final item in filtered) item.pubkey];
}

/// Shared tie-break so sort order stays deterministic across runtimes without relying on sort stability.
int _compareRecent(ListedOffer a, ListedOffer b) {
  final byTime = b.receivedAt.epochMs.compareTo(a.receivedAt.epochMs);
  return byTime != 0 ? byTime : a.pubkey.compareTo(b.pubkey);
}

/// Compares premiums numerically because `double.compareTo` orders `-0.0` before `0.0`.
int _compareFee(double a, double b) {
  final left = a == 0 ? 0.0 : a;
  final right = b == 0 ? 0.0 : b;
  return left.compareTo(right);
}

/// Places offers in [currency] before other currencies so distances are only compared within one unit.
int _compareCloseness(ListedOffer a, ListedOffer b, Currency currency, Money target) {
  final aMatches = a.offer.currency == currency;
  final bMatches = b.offer.currency == currency;
  if (aMatches != bMatches) return aMatches ? -1 : 1;
  if (aMatches) {
    final aDistance = (a.offer.amount.minor - target.minor).abs();
    final bDistance = (b.offer.amount.minor - target.minor).abs();
    final byDistance = aDistance.compareTo(bDistance);
    if (byDistance != 0) return byDistance;
  }
  return _compareRecent(a, b);
}

/// Orders sells from lowest fee and buys from highest fee because those give the viewer the best deal.
int _comparePremium(ListedOffer a, ListedOffer b) {
  if (a.offer.side != b.offer.side) {
    return a.offer.side == Side.sell ? -1 : 1;
  }
  final byFee = a.offer.side == Side.sell
      ? _compareFee(a.offer.feePct, b.offer.feePct)
      : _compareFee(b.offer.feePct, a.offer.feePct);
  return byFee != 0 ? byFee : _compareRecent(a, b);
}
