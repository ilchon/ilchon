library;

import 'package:ilchon_core/ilchon_core.dart';

/// What one bitcoin costs in each currency, in major units (won, dollars, yen). The request sheet turns an
/// amount of money into satoshis with it; without a price the sheet says so and sends nothing.
final class ReferenceRates {
  /// Prices by currency. A currency not in [perBitcoin] has no price.
  const ReferenceRates(this.perBitcoin);

  /// No price for any currency.
  const ReferenceRates.none() : perBitcoin = const {};

  /// Major units per bitcoin.
  final Map<Currency, double> perBitcoin;

  /// The price of one bitcoin in [currency], or null.
  double? of(Currency currency) => perBitcoin[currency];
}
