library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/ilchon_localizations.dart';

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

String methodWord(IlchonLocalizations l10n, PayMethod method) =>
    method == PayMethod.lightning ? l10n.boardOptLightning : l10n.boardOptOnchain;

/// `구매 · 원화`, with the method when the offer takes only one.
String offerMeta(IlchonLocalizations l10n, Side side, Currency currency, MethodSet methods) => methods.length == 1
    ? l10n.boardOfferMetaMethod(sideWord(l10n, side), currencyWord(l10n, currency), methodWord(l10n, methods.single))
    : l10n.boardOfferMeta(sideWord(l10n, side), currencyWord(l10n, currency));

String myOfferSummary(IlchonLocalizations l10n, OfferNotice offer) {
  final methods = offer.methods.map((method) => methodWord(l10n, method)).join(' / ');
  final meta = l10n.boardOfferMetaMethod(sideWord(l10n, offer.side), currencyWord(l10n, offer.currency), methods);
  return '$meta · ${marketLine(l10n, offer.feePct)}';
}

String marketLine(IlchonLocalizations l10n, double feePct) {
  final premium = formatPremium(feePct);
  return premium == '0%' ? l10n.boardMarket : '${l10n.boardMarket} $premium';
}

String offerAmountLine(IlchonLocalizations l10n, Money amount, Currency currency, double feePct) =>
    '${formatMoney(amount.minor, currency)} · ${marketLine(l10n, feePct)}';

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
