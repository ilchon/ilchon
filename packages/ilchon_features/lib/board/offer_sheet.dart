library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'board_parts.dart';
import 'board_view_models.dart';

/// The sheet to post, change or take back my offer.
final class OfferSheet extends StatelessWidget {
  const OfferSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => OfferSheetViewModel(core: context.read<IlchonCore>(), dispatch: dispatch),
    child: ChangeNotifierProvider(
      create: (context) => AudienceSheetViewModel(core: context.read<IlchonCore>()),
      child: const _SheetView(),
    ),
  );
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) hideIlchonToast(context);
    });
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
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<OfferSheetViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    _sync(_amount, model.amountText);
    _sync(_fee, model.feeText);
    final audience = context.watch<AudienceSheetViewModel>();
    final viewers = audience.contacts.isEmpty
        ? l10n.contactsConnect
        : audience.viewerCount == 0
        ? l10n.boardChooseViewers
        : l10n.boardViewersCount(audience.viewerCount);
    final currency = model.currency;
    final unit = model.unit;
    final quick = unit == OfferUnit.sats
        ? [l10n.boardAddSats0, l10n.boardAddSats1, l10n.boardAddSats2, l10n.boardAddSats3]
        : [l10n.boardAddKRW0, l10n.boardAddKRW1, l10n.boardAddKRW2, l10n.boardAddKRW3];
    final quickValues = unit == OfferUnit.sats ? OfferSheetViewModel.satsQuickAdd : OfferSheetViewModel.krwQuickAdd;
    final feeText = model.feeText;
    final problem = model.problem;
    final rates = watchReferenceRates(context);
    final refreshAction = readRateRefreshAction(context);
    final rateSnapshot = rates?.snapshotOf(currency) ?? const RateSnapshot(freshness: RateFreshness.unavailable);
    final amount = model.amount;
    final fee = model.fee;
    final conversionText = amount != null && fee != null && model.feeValid
        ? referenceConversionText(
            l10n,
            amount: amount,
            currency: currency,
            unit: unit,
            feePct: fee,
            rate: rateSnapshot.price,
          )
        : null;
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
                IlchonText(l10n.boardSheetPrivacy, style: theme.text.body2.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space12),
                IlchonButtonGroup(
                  children: [
                    IlchonGroupRow(
                      title: l10n.boardAudience,
                      valueText: viewers,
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
                  unit == OfferUnit.sats
                      ? (model.side == Side.buy ? l10n.boardSideBuySats : l10n.boardSideSellSats)
                      : (model.side == Side.buy
                            ? l10n.boardSideBuy(currencyWord(l10n, currency))
                            : l10n.boardSideSell(currencyWord(l10n, currency))),
                  style: theme.text.caption.copyWith(color: colors.textDim),
                ),
                const SizedBox(height: IlchonSpace.space16),
                _Label(l10n.boardUnitLabel),
                IlchonSegmentedControl<OfferUnit>(
                  segments: [
                    IlchonSegment(value: OfferUnit.fiat, label: l10n.boardOptKRW),
                    IlchonSegment(value: OfferUnit.sats, label: l10n.boardOptSats),
                  ],
                  selected: unit,
                  onChanged: model.chooseUnit,
                ),
                const SizedBox(height: IlchonSpace.space16),
                IlchonTextField(
                  label: l10n.boardAmountLabel,
                  kind: IlchonTextFieldKind.number,
                  controller: _amount,
                  hintText: unit == OfferUnit.sats ? 'sats' : currency.symbol,
                  errorText: problem == BoardProblem.amount ? l10n.boardErrAmount : null,
                  onChanged: model.setAmount,
                ),
                const SizedBox(height: IlchonSpace.space4),
                IlchonText(
                  unit == OfferUnit.sats ? l10n.boardAmountHelperSats : l10n.boardAmountHelper,
                  style: theme.text.caption.copyWith(color: colors.textDim),
                ),
                const SizedBox(height: IlchonSpace.space8),
                Wrap(
                  spacing: IlchonSpace.space8,
                  runSpacing: IlchonSpace.space8,
                  children: [
                    for (var i = 0; i < quick.length; i++)
                      IlchonChip(
                        label: quick[i],
                        selected: false,
                        shape: IlchonChipShape.rounded,
                        onTap: () => model.addAmount(quickValues[i]),
                      ),
                  ],
                ),
                const SizedBox(height: IlchonSpace.space16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: IlchonTextField(
                        label: l10n.boardFeeLabel,
                        kind: IlchonTextFieldKind.decimal,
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
                IlchonText(l10n.boardFeeHelper, style: theme.text.caption.copyWith(color: colors.textDim)),
                if (rates != null) ...[
                  const SizedBox(height: IlchonSpace.space12),
                  RateStatusBanner(
                    snapshot: rateSnapshot,
                    currency: currency,
                    conversionText: conversionText,
                    onRetry: refreshAction?.refresh,
                  ),
                ],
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
                        shape: IlchonChipShape.rounded,
                        onTap: () => model.toggleMethod(method),
                      ),
                  ],
                ),
                const SizedBox(height: IlchonSpace.space4),
                IlchonText(l10n.boardMethodHint, style: theme.text.caption.copyWith(color: colors.textDim)),
                if (model.editing) ...[
                  const SizedBox(height: IlchonSpace.space8),
                  IlchonText(l10n.boardOfferEditNotice, style: theme.text.caption.copyWith(color: colors.textDim)),
                ],
                const SizedBox(height: IlchonSpace.space12),
                IlchonText(l10n.boardSheetWallet, style: theme.text.caption.copyWith(color: colors.textFaint)),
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
                CoconutFadeInAnimation(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.boardWithdrawTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                      IlchonText(l10n.boardWithdrawBody, style: theme.text.body2.copyWith(color: colors.textDim)),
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
                              variant: IlchonButtonVariant.secondary,
                              destructive: true,
                              loading: model.busy,
                              onPressed: model.withdraw,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else ...[
                IlchonButton(
                  label: model.editing ? l10n.boardSubmitEdit : l10n.boardSubmitNew,
                  loading: model.busy,
                  onPressed: model.canPost
                      ? () async {
                          FocusManager.instance.primaryFocus?.unfocus();
                          await model.post();
                        }
                      : null,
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
