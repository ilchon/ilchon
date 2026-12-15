library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;

/// Declarative confirmation dialog before taking down my active offer.
final class WithdrawDialog extends StatefulWidget {
  const WithdrawDialog({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  State<WithdrawDialog> createState() => _WithdrawDialogState();
}

final class _WithdrawDialogState extends State<WithdrawDialog> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _confirm() async {
    if (_busy) return;
    final core = context.read<IlchonCore>();
    final l10n = IlchonLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final result = await core.withdrawOffer();
    if (!mounted) return;
    setState(() => _busy = false);
    if (result is Err) {
      setState(() => _failed = true);
      return;
    }
    showIlchonToast(context, l10n.boardWithdrawn, level: CoconutToastLevel.success, showIcon: true);
    widget.dispatch(const Close(LayerKind.withdrawDialog));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    return IlchonConfirmDialog(
      title: l10n.boardWithdrawTitle,
      message: l10n.boardWithdrawBody,
      cancelLabel: l10n.uiCancel,
      confirmLabel: l10n.boardWithdraw,
      destructive: true,
      busy: _busy,
      onCancel: () => widget.dispatch(const Close(LayerKind.withdrawDialog)),
      onConfirm: _confirm,
      body: _failed
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space24),
              child: Semantics(
                liveRegion: true,
                child: IlchonText(
                  l10n.boardWithdrawFailed,
                  textAlign: TextAlign.center,
                  style: theme.text.body3.copyWith(color: theme.colors.dangerText),
                ),
              ),
            )
          : null,
    );
  }
}
