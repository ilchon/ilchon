library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../board/board_parts.dart'
    show RateStatusBanner, formatOfferAmount, readRateRefreshAction, referenceConversionText;
import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'payment_card.dart';
import 'reference_rates.dart';
import 'room_view_models.dart';

/// Asks the contact for payment: an amount and where to receive it, sent as chat that shows as a payment card.
final class ReceiveSheet extends StatelessWidget {
  const ReceiveSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProxyProvider<ReferenceRates, ReceiveViewModel>(
    create: (context) => ReceiveViewModel(
      core: context.read<IlchonCore>(),
      peer: context.read<PeerFocus>().peer,
      clock: context.read<Clock>(),
      rates: context.read<ReferenceRates>(),
      dispatch: dispatch,
    ),
    update: (_, rates, model) => model!..updateRates(rates),
    child: const _ReceiveView(),
  );
}

final class _ReceiveView extends StatefulWidget {
  const _ReceiveView();

  @override
  State<_ReceiveView> createState() => _ReceiveViewState();
}

final class _ReceiveViewState extends State<_ReceiveView> {
  final _address = TextEditingController();
  final _amount = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    _amount.dispose();
    super.dispose();
  }

  static bool _isAmountProblem(ReceiveProblem problem) => switch (problem) {
    ReceiveProblem.amountInvalid || ReceiveProblem.tooMuch || ReceiveProblem.noRate => true,
    _ => false,
  };

  String _problemText(IlchonLocalizations l10n, ReceiveViewModel model, ReceiveProblem problem) => switch (problem) {
    ReceiveProblem.badAddress => l10n.roomReqErrBadAddress,
    ReceiveProblem.addressIsInvoice => l10n.roomReqErrAddrLightning,
    ReceiveProblem.invoiceInvalid => l10n.roomPasteInvalid,
    ReceiveProblem.addressTestnet => l10n.roomReqErrAddrTestnet,
    ReceiveProblem.addressTypo => l10n.roomReqErrAddrTypo,
    ReceiveProblem.addressUnsupported => l10n.roomReqErrAddrUnsupported,
    ReceiveProblem.addressReused => l10n.roomReqErrReused,
    ReceiveProblem.lightningOnly => l10n.roomReceiveMethodMismatchLightning,
    ReceiveProblem.onchainOnly => l10n.roomReceiveMethodMismatchOnchain,
    ReceiveProblem.expired => l10n.roomPasteExpired,
    ReceiveProblem.notMainnet => l10n.roomPasteNetwork,
    ReceiveProblem.amountInvalid => l10n.roomDoneErrPositive,
    ReceiveProblem.tooMuch => l10n.roomReqTooMuch(formatOfferAmount(model.basis!.amount, model.currency, model.unit)),
    ReceiveProblem.noRate => l10n.roomReqNoRate,
    ReceiveProblem.basisGone => l10n.roomReqChanged,
    ReceiveProblem.tooLong => l10n.roomTooLong(roomChatMax),
    ReceiveProblem.sendFailed => l10n.roomReqErrRoom,
  };

  static String _grouped(int value) => value.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  void _usePreset(ReceiveViewModel model) {
    final text = model.presetText;
    if (text == null) return;
    _amount.text = text;
    model.amountEdited(text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final model = context.watch<ReceiveViewModel>();
    final request = model.request;
    final problem = model.problem;
    final amountProblem = model.showAmountField && problem != null && _isAmountProblem(problem) ? problem : null;
    final addrProblem = problem != null && amountProblem == null ? problem : null;
    final sats = model.sats;
    final preset = model.presetText;
    final methods = model.basis?.methods;
    final (prompt, hint) = switch (methods != null && methods.length == 1 ? methods.single : null) {
      PayMethod.lightning => (l10n.roomReceivePromptLightning, l10n.roomInvLabel),
      PayMethod.onchain => (l10n.roomReceivePromptOnchain, l10n.roomOnchainLabel),
      null => (l10n.roomReceivePromptBoth, l10n.roomReqAddressHint),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              IlchonSpace.space24,
              IlchonSpace.space24,
              IlchonSpace.space24,
              IlchonSpace.space8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(l10n.roomBuyInvoice, style: theme.text.heading4.copyWith(color: colors.text)),
                ),
                const SizedBox(height: IlchonSpace.space12),
                Text(prompt, style: theme.text.body2.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space16),
                if (model.showAmountField) ...[
                  Semantics(
                    liveRegion: true,
                    child: IlchonTextField(
                      label: l10n.roomReqAmountLabel,
                      kind: IlchonTextFieldKind.number,
                      hintText: model.unit == OfferUnit.sats ? 'sats' : model.currency.code,
                      controller: _amount,
                      enabled: !model.busy,
                      errorText: amountProblem == null ? null : _problemText(l10n, model, amountProblem),
                      onChanged: model.amountEdited,
                    ),
                  ),
                  if (preset != null)
                    IlchonButton(
                      label: l10n.roomReqPreset(formatOfferAmount(model.basis!.amount, model.currency, model.unit)),
                      variant: IlchonButtonVariant.text,
                      expand: false,
                      onPressed: model.busy ? null : () => _usePreset(model),
                    ),
                  if (model.unit == OfferUnit.fiat && sats != null) ...[
                    const SizedBox(height: IlchonSpace.space4),
                    Text(l10n.roomReqSats(_grouped(sats)), style: theme.text.body3.copyWith(color: colors.textDim)),
                  ] else if (model.unit == OfferUnit.sats && sats != null) ...[
                    if (referenceConversionText(
                          l10n,
                          amount: Money.fromMinor(sats)!,
                          currency: model.currency,
                          unit: OfferUnit.sats,
                          feePct: model.basis?.feePct ?? 0,
                          rate: model.rateSnapshot.price,
                        )
                        case final fiatRef?) ...[
                      const SizedBox(height: IlchonSpace.space4),
                      Text(fiatRef, style: theme.text.body3.copyWith(color: colors.textDim)),
                    ],
                  ],
                  if ((model.unit == OfferUnit.fiat && model.rateSnapshot.freshness != RateFreshness.fresh) ||
                      (model.unit == OfferUnit.sats && model.rateSnapshot.freshness == RateFreshness.stale)) ...[
                    const SizedBox(height: IlchonSpace.space8),
                    RateStatusBanner(
                      snapshot: model.rateSnapshot,
                      currency: model.currency,
                      showRateLine: false,
                      onRetry: readRateRefreshAction(context)?.refresh,
                    ),
                  ],
                  const SizedBox(height: IlchonSpace.space12),
                ],
                Semantics(
                  key: const ValueKey('receive-address'),
                  liveRegion: true,
                  child: IlchonTextField(
                    label: l10n.roomReqAddressLabel,
                    hintText: hint,
                    kind: IlchonTextFieldKind.words,
                    controller: _address,
                    minLines: 2,
                    maxLines: 4,
                    enabled: !model.busy,
                    errorText: addrProblem == null ? null : _problemText(l10n, model, addrProblem),
                    onChanged: model.edited,
                  ),
                ),
                if (request != null) ...[
                  const SizedBox(height: IlchonSpace.space12),
                  if (model.hasEmbeddedAmount) ...[
                    IlchonText(l10n.roomReceiveEmbeddedAmount, style: theme.text.body2.copyWith(color: colors.text)),
                    const SizedBox(height: IlchonSpace.space8),
                  ],
                  CoconutFadeInAnimation(
                    child: PaymentCard(request: request, now: model.now),
                  ),
                  if (model.canSend) ...[
                    const SizedBox(height: IlchonSpace.space8),
                    IlchonText(l10n.roomPasteCheck, style: theme.text.body3.copyWith(color: colors.textDim)),
                  ],
                ],
              ],
            ),
          ),
        ),
        IlchonFixedBottomBar(
          backgroundColor: colors.sheet,
          padding: const EdgeInsets.fromLTRB(
            IlchonSpace.space24,
            IlchonSpace.space8,
            IlchonSpace.space24,
            IlchonSpace.space24,
          ),
          child: IlchonButton(
            label: l10n.roomReqSend,
            loading: model.busy,
            onPressed: model.canSend ? model.send : null,
          ),
        ),
      ],
    );
  }
}
