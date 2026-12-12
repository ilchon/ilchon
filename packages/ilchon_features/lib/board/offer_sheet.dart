library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'board_parts.dart';
import 'board_view_models.dart';

/// The sheet to post, change or take back my offer.
final class OfferSheet extends StatelessWidget {
  const OfferSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    final startCurrency = defaultCurrency(langOf(Localizations.localeOf(context).languageCode));
    return ChangeNotifierProvider(
      create: (context) =>
          OfferSheetViewModel(core: context.read<IlchonCore>(), dispatch: dispatch, startCurrency: startCurrency),
      child: ChangeNotifierProvider(
        create: (context) => AudienceSheetViewModel(core: context.read<IlchonCore>()),
        child: const _SheetView(),
      ),
    );
  }
}

final class _SheetView extends StatefulWidget {
  const _SheetView();

  @override
  State<_SheetView> createState() => _SheetViewState();
}

final class _SheetViewState extends State<_SheetView> {
  late final TextEditingController _amount;
  late final TextEditingController _fee;

  @override
  void initState() {
    super.initState();
    final model = context.read<OfferSheetViewModel>();
    _amount = TextEditingController(text: model.amountText);
    _fee = TextEditingController(text: model.feeText);
  }

  @override
  void dispose() {
    _amount.dispose();
    _fee.dispose();
    super.dispose();
  }

  void _sync(TextEditingController controller, String text) {
    if (controller.text == text) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<OfferSheetViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    _sync(_amount, model.amountText);
    _sync(_fee, model.feeText);
    final audience = context.watch<AudienceSheetViewModel>();
    final currency = model.currency;
    final quick = [for (var i = 0; i < 4; i++) _quickLabel(l10n, currency, i)];
    final feeText = model.feeText;
    final problem = model.problem;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              IlchonSpace.space20,
              IlchonSpace.space4,
              IlchonSpace.space20,
              IlchonSpace.space20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    model.editing ? l10n.boardSheetEdit : l10n.boardSheetNew,
                    style: theme.text.heading3.copyWith(color: colors.text),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space4),
                Text(l10n.boardSheetPrivacy, style: theme.text.body2.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space12),
                IlchonButtonGroup(
                  children: [
                    IlchonGroupRow(
                      title: l10n.boardAudience,
                      trailing: Flexible(
                        child: BoardPill(
                          label: audience.viewerCount == 0
                              ? (audience.contacts.isEmpty ? l10n.boardViewersAdd : l10n.boardViewersChoose)
                              : l10n.boardViewersCount(audience.viewerCount),
                        ),
                      ),
                      showChevron: true,
                      onTap: model.openAudience,
                    ),
                  ],
                ),
                const SizedBox(height: IlchonSpace.space20),
                _Label(l10n.boardSideLabel),
                IlchonSegmentedControl<Side>(
                  segments: [
                    IlchonSegment(value: Side.buy, label: l10n.boardColBuy),
                    IlchonSegment(value: Side.sell, label: l10n.boardColSell),
                  ],
                  selected: model.side,
                  onChanged: model.chooseSide,
                ),
                const SizedBox(height: IlchonSpace.space4),
                Text(
                  model.side == Side.buy
                      ? l10n.boardSideBuy(currencyWord(l10n, currency))
                      : l10n.boardSideSell(currencyWord(l10n, currency)),
                  style: theme.text.caption.copyWith(color: colors.textDim),
                ),
                const SizedBox(height: IlchonSpace.space16),
                _Label(l10n.boardCurrencyLabel),
                IlchonSegmentedControl<Currency>(
                  segments: [for (final c in Currency.values) IlchonSegment(value: c, label: currencyOption(l10n, c))],
                  selected: currency,
                  onChanged: model.chooseCurrency,
                ),
                const SizedBox(height: IlchonSpace.space16),
                IlchonTextField(
                  label: l10n.boardAmountLabel,
                  controller: _amount,
                  hintText: currency.symbol,
                  errorText: problem == BoardProblem.amount ? l10n.boardErrAmount : null,
                  onChanged: model.setAmount,
                ),
                const SizedBox(height: IlchonSpace.space4),
                Text(l10n.boardAmountHelper, style: theme.text.caption.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space8),
                Wrap(
                  spacing: IlchonSpace.space8,
                  runSpacing: IlchonSpace.space8,
                  children: [
                    for (var i = 0; i < 4; i++)
                      IlchonChip(label: quick[i], selected: false, onTap: () => model.addAmount(currency.quickAdd[i])),
                  ],
                ),
                const SizedBox(height: IlchonSpace.space16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: IlchonTextField(
                        label: l10n.boardFeeLabel,
                        controller: _fee,
                        errorText: feeText.isNotEmpty && !model.feeValid ? l10n.boardErrFee : null,
                        onChanged: model.setFee,
                      ),
                    ),
                    const SizedBox(width: IlchonSpace.space8),
                    IlchonButton(
                      label: l10n.boardFlipSign,
                      variant: IlchonButtonVariant.secondary,
                      expand: false,
                      onPressed: model.flipFeeSign,
                    ),
                  ],
                ),
                const SizedBox(height: IlchonSpace.space4),
                Text(l10n.boardFeeHelper, style: theme.text.caption.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space16),
                _Label(l10n.boardMethodLabel),
                Wrap(
                  spacing: IlchonSpace.space8,
                  runSpacing: IlchonSpace.space8,
                  children: [
                    for (final method in PayMethod.values)
                      IlchonChip(
                        label: methodWord(l10n, method),
                        selected: model.methods.contains(method),
                        onTap: () => model.toggleMethod(method),
                      ),
                  ],
                ),
                const SizedBox(height: IlchonSpace.space4),
                Text(l10n.boardMethodHint, style: theme.text.caption.copyWith(color: colors.textDim)),
                if (model.editing) ...[
                  const SizedBox(height: IlchonSpace.space8),
                  Text(l10n.boardChangeWarn, style: theme.text.caption.copyWith(color: colors.textDim)),
                  Text(l10n.boardMatchesKept, style: theme.text.caption.copyWith(color: colors.textDim)),
                ],
                const SizedBox(height: IlchonSpace.space12),
                Text(l10n.boardSheetWallet, style: theme.text.caption.copyWith(color: colors.textFaint)),
              ],
            ),
          ),
        ),
        IlchonFixedBottomBar(
          backgroundColor: colors.sheet,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (problem == BoardProblem.post || problem == BoardProblem.range || problem == BoardProblem.withdraw)
                Semantics(
                  liveRegion: true,
                  child: Text(switch (problem) {
                    BoardProblem.range => l10n.boardErrRange,
                    BoardProblem.post => l10n.boardPostFailed,
                    _ => l10n.boardWithdrawFailed,
                  }, style: theme.text.body2.copyWith(color: colors.dangerText)),
                ),
              if (model.confirmingWithdraw) ...[
                Text(l10n.boardWithdrawTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                Text(l10n.boardWithdrawBody, style: theme.text.body2.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space12),
                Row(
                  children: [
                    Expanded(
                      child: IlchonButton(
                        label: l10n.uiCancel,
                        variant: IlchonButtonVariant.secondary,
                        onPressed: model.busy ? null : model.cancelWithdraw,
                      ),
                    ),
                    const SizedBox(width: IlchonSpace.space8),
                    Expanded(
                      child: IlchonButton(
                        label: l10n.boardWithdraw,
                        destructive: true,
                        loading: model.busy,
                        onPressed: model.withdraw,
                      ),
                    ),
                  ],
                ),
              ] else ...[
                IlchonButton(
                  label: model.editing ? l10n.boardSubmitEdit : l10n.boardSubmitNew,
                  loading: model.busy,
                  onPressed: model.canPost ? model.post : null,
                ),
                if (model.editing)
                  IlchonButton(
                    label: l10n.boardWithdraw,
                    variant: IlchonButtonVariant.text,
                    destructive: true,
                    onPressed: model.busy ? null : model.askWithdraw,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _quickLabel(AppLocalizations l10n, Currency currency, int i) => switch (currency) {
    Currency.krw => [l10n.boardAddKRW0, l10n.boardAddKRW1, l10n.boardAddKRW2, l10n.boardAddKRW3][i],
    Currency.usd => [l10n.boardAddUSD0, l10n.boardAddUSD1, l10n.boardAddUSD2, l10n.boardAddUSD3][i],
    Currency.jpy => [l10n.boardAddJPY0, l10n.boardAddJPY1, l10n.boardAddJPY2, l10n.boardAddJPY3][i],
  };
}

final class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: IlchonSpace.space6),
      child: Text(text, style: theme.text.body2.copyWith(color: theme.colors.textDim)),
    );
  }
}
