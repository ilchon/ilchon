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
    return Padding(
      padding: const EdgeInsets.all(IlchonSpace.space24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.settingsResetTitle,
              textAlign: TextAlign.center,
              style: theme.text.heading4.copyWith(color: theme.colors.text),
            ),
          ),
          const SizedBox(height: IlchonSpace.space8),
          Text(
            l10n.settingsResetBody,
            textAlign: TextAlign.center,
            style: theme.text.body2.copyWith(color: theme.colors.textDim),
          ),
          if (model.failed)
            Padding(
              padding: const EdgeInsets.only(top: IlchonSpace.space12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l10n.settingsResetFailedTabs,
                  textAlign: TextAlign.center,
                  style: theme.text.body3.copyWith(color: theme.colors.dangerText),
                ),
              ),
            ),
          const SizedBox(height: IlchonSpace.space24),
          Row(
            children: [
              Expanded(
                child: IlchonButton(
                  label: l10n.uiCancel,
                  variant: IlchonButtonVariant.secondary,
                  onPressed: model.busy ? null : model.cancel,
                ),
              ),
              const SizedBox(width: IlchonSpace.space8),
              Expanded(
                child: IlchonButton(
                  label: l10n.settingsResetConfirm,
                  destructive: true,
                  loading: model.busy,
                  onPressed: model.busy ? null : model.confirm,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
