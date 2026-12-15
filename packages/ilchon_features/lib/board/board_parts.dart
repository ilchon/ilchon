library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../room/reference_rates.dart';

String sideWord(IlchonLocalizations l10n, Side side) => side == Side.buy ? l10n.boardColBuy : l10n.boardColSell;

String currencyWord(IlchonLocalizations l10n, Currency currency) => switch (currency) {
  Currency.krw => l10n.boardCurKRW,
  Currency.usd => l10n.boardCurUSD,
  Currency.jpy => l10n.boardCurJPY,
};

String currencyOption(IlchonLocalizations l10n, Currency currency) => switch (currency) {
  Currency.krw => l10n.boardOptKRW,
  Currency.usd => l10n.boardOptUSD,
  Currency.jpy => l10n.boardOptJPY,
};

String offerUnitWord(IlchonLocalizations l10n, Currency currency, OfferUnit unit) =>
    unit == OfferUnit.sats ? l10n.boardCurSats : currencyWord(l10n, currency);

/// Formats an offer or trade amount in its entered unit (fiat currency or satoshis).
String formatOfferAmount(Money amount, Currency currency, OfferUnit unit) =>
    unit == OfferUnit.sats ? '${formatSats(amount.minor.toDouble())} sats' : formatMoney(amount.minor, currency);

/// Returns editable input text for [amount] in [unit].
String offerInputText(Money amount, Currency currency, OfferUnit unit) =>
    minorToInput(amount.minor, unit == OfferUnit.sats ? Currency.krw : currency);

String methodWord(IlchonLocalizations l10n, PayMethod method) =>
    method == PayMethod.lightning ? l10n.boardOptLightning : l10n.boardOptOnchain;

/// `구매 · 원화`, with the method when the offer takes only one.
String offerMeta(
  IlchonLocalizations l10n,
  Side side,
  Currency currency,
  MethodSet methods, {
  OfferUnit unit = OfferUnit.fiat,
}) {
  final unitLabel = offerUnitWord(l10n, currency, unit);
  return methods.length == 1
      ? l10n.boardOfferMetaMethod(sideWord(l10n, side), unitLabel, methodWord(l10n, methods.single))
      : l10n.boardOfferMeta(sideWord(l10n, side), unitLabel);
}

String offerMetaFor(IlchonLocalizations l10n, OfferNotice offer) =>
    offerMeta(l10n, offer.side, offer.currency, offer.methods, unit: offer.unit);

String myOfferSummary(IlchonLocalizations l10n, OfferNotice offer) {
  final methods = offer.methods.map((method) => methodWord(l10n, method)).join(' / ');
  final unitLabel = offerUnitWord(l10n, offer.currency, offer.unit);
  final meta = l10n.boardOfferMetaMethod(sideWord(l10n, offer.side), unitLabel, methods);
  return '$meta · ${marketLine(l10n, offer.feePct)}';
}

String marketLine(IlchonLocalizations l10n, double feePct) {
  final premium = formatPremium(feePct);
  return premium == '0%' ? l10n.boardMarket : '${l10n.boardMarket} $premium';
}

String offerAmountLine(
  IlchonLocalizations l10n,
  Money amount,
  Currency currency,
  double feePct, {
  OfferUnit unit = OfferUnit.fiat,
}) => '${formatOfferAmount(amount, currency, unit)} · ${marketLine(l10n, feePct)}';

/// Converts [amount] into its counterparty unit estimate using [rate] and [feePct], or null when unavailable.
String? referenceConversionText(
  IlchonLocalizations l10n, {
  required Money amount,
  required Currency currency,
  required OfferUnit unit,
  required double feePct,
  required double? rate,
}) {
  if (rate == null || !rate.isFinite || rate <= 0) return null;
  if (unit == OfferUnit.fiat) {
    final sats = satsFor(amount.minor, currency, rate, feePct);
    if (sats == null || !sats.isFinite || sats < 1) return null;
    return l10n.boardRefSats(formatSats(sats));
  }
  final fiat = fiatFor(amount.minor, rate, feePct, currency);
  if (fiat == null) return null;
  return l10n.boardRefKrw(formatMoney(fiat.minor, currency));
}

/// Formats the remaining lifetime before automatic 7-day offer withdrawal.
String expiryRemainingLabel(IlchonLocalizations l10n, Instant postedAt, Instant now) {
  final remainingMs = postedAt.epochMs + offerTtlMs - now.epochMs;
  if (remainingMs < 3600000) return l10n.boardExpiresSoon;
  if (remainingMs < 86400000) return l10n.boardExpiresHours(remainingMs ~/ 3600000);
  return l10n.boardExpiresDays((remainingMs / 86400000).ceil());
}

/// Formats how long ago a contact's offer was received.
String postedAgoLabel(IlchonLocalizations l10n, Instant at, Instant now) {
  final elapsedMs = now.epochMs - at.epochMs;
  if (elapsedMs < 3600000) return l10n.boardPostedJustNow;
  if (elapsedMs < 86400000) return l10n.boardPostedHoursAgo(elapsedMs ~/ 3600000);
  return l10n.boardPostedDaysAgo(elapsedMs ~/ 86400000);
}

/// Watches [ReferenceRates] when provided, or returns null when a standalone widget test omits it.
ReferenceRates? watchReferenceRates(BuildContext context) {
  try {
    return context.watch<ReferenceRates>();
  } on ProviderNotFoundException {
    return null;
  }
}

/// Reads [RateRefreshAction] when provided, or returns null when absent.
RateRefreshAction? readRateRefreshAction(BuildContext context) {
  try {
    return context.read<RateRefreshAction>();
  } on ProviderNotFoundException {
    return null;
  }
}

/// Displays reference rate conversion separately from the entered trade amount, with stale/unavailable guards.
final class RateStatusBanner extends StatelessWidget {
  const RateStatusBanner({
    super.key,
    required this.snapshot,
    required this.currency,
    this.conversionText,
    this.onRetry,
    this.showRateLine = true,
  });

  final RateSnapshot snapshot;
  final Currency currency;
  final String? conversionText;
  final VoidCallback? onRetry;
  final bool showRateLine;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final freshness = snapshot.freshness;
    final price = snapshot.price;
    final rateText = price != null && price.isFinite && price > 0
        ? formatMoney((price * currency.minorPerUnit).round(), currency)
        : null;
    final warning = switch (freshness) {
      RateFreshness.stale => l10n.boardRefStale,
      RateFreshness.loading when price == null => l10n.boardRefLoading,
      RateFreshness.unavailable when price == null => l10n.boardRefUnavailable,
      _ => null,
    };
    final bgColor = warning != null && freshness != RateFreshness.loading ? colors.warningSoft : colors.surface2;
    return DecoratedBox(
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(IlchonRadius.md)),
      child: Padding(
        padding: const EdgeInsets.all(IlchonSpace.space12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (conversionText case final text?) ...[
              Text(text, style: theme.text.body2Numeric.copyWith(color: colors.text)),
              if ((showRateLine && rateText != null) || warning != null) const SizedBox(height: IlchonSpace.space4),
            ],
            if (showRateLine && rateText != null) ...[
              Text(l10n.boardRateLabel(rateText), style: theme.text.caption.copyWith(color: colors.textDim)),
              if (warning != null) const SizedBox(height: IlchonSpace.space4),
            ],
            if (warning != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IlchonIcon(
                    IlchonIconKind.warning,
                    size: IlchonSpace.space16,
                    color: freshness == RateFreshness.loading ? colors.textDim : colors.warning,
                  ),
                  const SizedBox(width: IlchonSpace.space6),
                  Expanded(
                    child: Text(
                      warning,
                      style: theme.text.caption.copyWith(
                        color: freshness == RateFreshness.loading ? colors.textDim : colors.text,
                      ),
                    ),
                  ),
                ],
              ),
            if (onRetry != null && freshness != RateFreshness.fresh && freshness != RateFreshness.loading) ...[
              const SizedBox(height: IlchonSpace.space6),
              Align(
                alignment: Alignment.centerLeft,
                child: IlchonButton(
                  label: l10n.boardRateRetry,
                  variant: IlchonButtonVariant.text,
                  expand: false,
                  onPressed: onRetry,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final class BoardPill extends StatelessWidget {
  const BoardPill({super.key, required this.label, this.emphasized = false});

  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: emphasized ? colors.primarySoft : colors.surface2,
        borderRadius: BorderRadius.circular(IlchonRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space8, vertical: IlchonSpace.space4),
        child: Text(label, style: theme.text.caption.copyWith(color: colors.text)),
      ),
    );
  }
}
