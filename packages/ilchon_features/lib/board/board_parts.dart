library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/app_localizations.dart';

String sideWord(AppLocalizations l10n, Side side) => side == Side.buy ? l10n.boardColBuy : l10n.boardColSell;

String currencyWord(AppLocalizations l10n, Currency currency) => switch (currency) {
  Currency.krw => l10n.boardCurKRW,
  Currency.usd => l10n.boardCurUSD,
  Currency.jpy => l10n.boardCurJPY,
};

String currencyOption(AppLocalizations l10n, Currency currency) => switch (currency) {
  Currency.krw => l10n.boardOptKRW,
  Currency.usd => l10n.boardOptUSD,
  Currency.jpy => l10n.boardOptJPY,
};

String methodWord(AppLocalizations l10n, PayMethod method) =>
    method == PayMethod.lightning ? l10n.boardOptLightning : l10n.boardOptOnchain;

/// `구매 · 원화`, with the method when the offer takes only one.
String offerMeta(AppLocalizations l10n, Side side, Currency currency, MethodSet methods) => methods.length == 1
    ? l10n.boardOfferMetaMethod(sideWord(l10n, side), currencyWord(l10n, currency), methodWord(l10n, methods.single))
    : l10n.boardOfferMeta(sideWord(l10n, side), currencyWord(l10n, currency));

/// `₩50,000 · 시세 +1%`, or the amount with the market word alone when the fee is 0.
String offerAmountLine(AppLocalizations l10n, Money amount, Currency currency, double feePct) {
  final money = formatMoney(amount.minor, currency);
  final premium = formatPremium(feePct);
  return premium == '0%' ? '$money · ${l10n.boardMarket}' : '$money · ${l10n.boardMarket} $premium';
}

/// The language of [languageCode] as the core knows it; English for anything else.
Lang langOf(String languageCode) => switch (languageCode) {
  'ko' => Lang.ko,
  'ja' => Lang.ja,
  _ => Lang.en,
};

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
