library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'settings_view_models.dart';

/// Asks before this device is wiped, and says what is lost and what a backup brings back.
final class ResetDialog extends StatelessWidget {
  const ResetDialog({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => ResetViewModel(core: context.read<IlchonCore>(), dispatch: dispatch),
    child: const _ResetView(),
  );
}

final class _ResetView extends StatelessWidget {
  const _ResetView();

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<ResetViewModel>();
    final theme = IlchonTheme.of(context);
    return CoconutPopup(
      backgroundColor: theme.colors.sheet,
      title: l10n.settingsResetTitle,
      description: l10n.settingsResetBody,
      leftButtonText: l10n.uiCancel,
      rightButtonText: l10n.settingsResetConfirm,
      rightButtonColor: theme.colors.dangerText,
      leftButtonEnabled: !model.busy,
      rightButtonEnabled: !model.busy,
      rightButtonLoading: model.busy,
      onTapLeft: model.cancel,
      onTapRight: model.confirm,
      body: model.failed
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space24),
              child: Semantics(
                liveRegion: true,
                child: IlchonText(
                  l10n.settingsResetFailedTabs,
                  textAlign: TextAlign.center,
                  style: theme.text.body3.copyWith(color: theme.colors.dangerText),
                ),
              ),
            )
          : null,
    );
  }
}
