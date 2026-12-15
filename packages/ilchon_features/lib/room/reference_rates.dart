library;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:ilchon_core/ilchon_core.dart';

/// What one bitcoin costs in each currency, in major units (won, dollars, yen), and how fresh the
/// exchange rate is.
final class ReferenceRates {
  /// Prices by currency and optional per-currency freshness snapshots.
  const ReferenceRates(this.perBitcoin, {this.snapshots = const {}, this.loading = false});

  /// No price for any currency.
  const ReferenceRates.none({this.loading = false}) : perBitcoin = const {}, snapshots = const {};

  /// Major units per bitcoin for fresh currencies.
  final Map<Currency, double> perBitcoin;

  /// Full freshness snapshots by currency (including stale and unavailable).
  final Map<Currency, RateSnapshot> snapshots;

  /// Whether an initial refresh is currently in flight before any snapshot is known.
  final bool loading;

  /// The fresh price of one bitcoin in [currency], or null.
  double? of(Currency currency) => perBitcoin[currency];

  /// The freshness snapshot for [currency], inferring `fresh` from [perBitcoin] in static test fixtures.
  RateSnapshot snapshotOf(Currency currency) {
    final explicit = snapshots[currency];
    if (explicit != null) return explicit;
    final price = perBitcoin[currency];
    if (price != null && price.isFinite && price > 0) {
      return RateSnapshot(freshness: RateFreshness.fresh, price: price);
    }
    if (loading) return const RateSnapshot(freshness: RateFreshness.loading);
    return const RateSnapshot(freshness: RateFreshness.unavailable);
  }
}

/// Optional callback provided by the deploy shell to manually retry exchange-rate fetches.
final class RateRefreshAction {
  /// Wraps a [refresh] callback.
  const RateRefreshAction(this.refresh);

  /// Triggers an exchange-rate refresh when permitted by rate-book cooldowns.
  final VoidCallback refresh;
}
