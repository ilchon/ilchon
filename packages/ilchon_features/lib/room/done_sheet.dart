library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../board/board_parts.dart' show formatOfferAmount;
import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'room_view_models.dart';

/// Marks the trade done for the amount actually traded, in the currency of the room's offer, after one
/// sentence of confirmation.
///
/// The confirmation is a panel in the sheet, not a dialog: the router's navigator takes pages only.
final class DoneSheet extends StatelessWidget {
  const DoneSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        DoneViewModel(core: context.read<IlchonCore>(), peer: context.read<PeerFocus>().peer, dispatch: dispatch),
    child: const _DoneView(),
  );
}

final class _DoneView extends StatefulWidget {
  const _DoneView();

  @override
  State<_DoneView> createState() => _DoneViewState();
}

final class _DoneViewState extends State<_DoneView> {
  late final TextEditingController _controller;
  Money? _asking;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: context.read<DoneViewModel>().initialAmount);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _ask(DoneViewModel model) {
    final money = model.check(_controller.text);
    if (money != null) setState(() => _asking = money);
  }

  Future<void> _confirm(DoneViewModel model) async {
    final l10n = IlchonLocalizations.of(context)!;
    final done = await model.submit(_controller.text);
    if (!mounted) return;
    if (!done) {
      setState(() => _asking = null);
      return;
    }
    showIlchonToast(context, l10n.roomDoneOk, level: CoconutToastLevel.success, showIcon: true);
    model.close();
  }

  String? _problemText(IlchonLocalizations l10n, DoneViewModel model) => switch (model.problem) {
    null => null,
    DoneProblem.notPositive => l10n.roomDoneErrPositive,
    DoneProblem.tooMuch when model.deductsMine => l10n.roomDoneErrTooMuch(
      formatOfferAmount(model.remaining!, model.currency, model.unit),
    ),
    DoneProblem.tooMuch => l10n.roomTradableShort(formatOfferAmount(model.remaining!, model.currency, model.unit)),
    DoneProblem.failed => l10n.roomDoneFailed,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final model = context.watch<DoneViewModel>();
    final theirs = model.theirMark;
    final asking = _asking;
    final side = model.view?.basis?.mySide;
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
                  child: Text(l10n.roomDoneTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                ),
                const SizedBox(height: IlchonSpace.space12),
                Text(l10n.roomDoneNotice1, style: theme.text.body2.copyWith(color: colors.textDim)),
                if (side != null) ...[
                  const SizedBox(height: IlchonSpace.space8),
                  Text(
                    side == Side.buy ? l10n.roomDoneCheckBuyer : l10n.roomDoneCheckSeller,
                    style: theme.text.body2.copyWith(color: colors.textDim),
                  ),
                ],
                if (theirs != null) ...[
                  const SizedBox(height: IlchonSpace.space16),
                  Text(
                    l10n.roomDonePeerMarkedLabel(formatOfferAmount(theirs.amount, theirs.currency, theirs.unit)),
                    style: theme.text.body2.copyWith(color: colors.text),
                  ),
                ],
                const SizedBox(height: IlchonSpace.space16),
                Semantics(
                  liveRegion: true,
                  child: IlchonTextField(
                    label: l10n.roomDoneMyConfirmedLabel,
                    kind: IlchonTextFieldKind.number,
                    hintText: model.unit == OfferUnit.sats ? 'sats' : model.currency.code,
                    controller: _controller,
                    enabled: !model.busy && asking == null,
                    errorText: _problemText(l10n, model),
                    onChanged: (_) => model.clearProblem(),
                    onSubmitted: (_) => _ask(model),
                  ),
                ),
                if (model.deductsMine) ...[
                  const SizedBox(height: IlchonSpace.space8),
                  Text(l10n.roomDoneDeductMine, style: theme.text.body3.copyWith(color: colors.textDim)),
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
          subWidget: asking == null
              ? null
              : CoconutFadeInAnimation(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      l10n.roomDoneAsk(formatOfferAmount(asking, model.currency, model.unit)),
                      style: theme.text.body1.copyWith(color: colors.text),
                    ),
                  ),
                ),
          child: asking == null
              ? IlchonButton(label: l10n.roomDoneConfirmShort, onPressed: () => _ask(model))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    IlchonButton(
                      label: l10n.roomDoneConfirmShort,
                      loading: model.busy,
                      onPressed: () => _confirm(model),
                    ),
                    const SizedBox(height: IlchonSpace.space8),
                    IlchonButton(
                      label: l10n.uiCancel,
                      variant: IlchonButtonVariant.secondary,
                      onPressed: model.busy ? null : () => setState(() => _asking = null),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
