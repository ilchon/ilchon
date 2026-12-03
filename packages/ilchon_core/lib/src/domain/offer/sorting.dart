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
}

/// The best premium for me first: offers to sell from the lowest, then offers to buy from the highest.
final class SortByPremium extends OfferSort {
  /// By premium.
  const SortByPremium();
}

/// Which offers the list holds. A null field leaves nothing out.
final class OfferFilter {
  /// Only offers of [currency] and of [side].
  const OfferFilter({this.currency, this.side});

  /// The currency wanted.
  final Currency? currency;

  /// The side of the contact's offer wanted.
  final Side? side;
}

/// The public keys of the offers of [list] that pass [filter], in the order of [sort].
List<String> sortContactOffers(
  List<ListedOffer> list, {
  OfferSort sort = const SortByRecent(),
  OfferFilter filter = const OfferFilter(),
}) => throw UnimplementedError();
