library;

import 'package:flutter/widgets.dart' hide LockState;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../setup/setup_view_models.dart' show CopyOutcome, CopyText, NavDispatch;
import 'settings_view_models.dart';
import 'view_stream_builder.dart';

/// The app version shown under about; set with `--dart-define=ILCHON_VERSION=...`.
const String _appVersion = String.fromEnvironment('ILCHON_VERSION', defaultValue: 'dev');

/// My key, the words, support, about and reset.
final class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key, required this.dispatch, this.copy = copyToClipboard});

  final NavDispatch dispatch;
  final CopyText copy;

  @override
  Widget build(BuildContext context) {
    LockSession? lock;
    try {
      lock = Provider.of<LockSession>(context, listen: false);
    } on ProviderNotFoundException {
      lock = null;
    }
    return ChangeNotifierProvider(
      create: (context) =>
          SettingsViewModel(core: context.read<IlchonCore>(), dispatch: dispatch, copy: copy, lock: lock),
      child: const _SettingsView(),
    );
  }
}

final class _SettingsView extends StatelessWidget {
  const _SettingsView();

  Future<void> _toast(BuildContext context, Future<CopyOutcome> work) async {
    final l10n = AppLocalizations.of(context)!;
    final outcome = await work;
    if (!context.mounted) return;
    showIlchonToast(context, outcome == CopyOutcome.copied ? l10n.settingsCopied : l10n.settingsCopyFailed);
  }

  Future<void> _saveRelock(BuildContext context, RelockDelay delay) async {
    final failed = AppLocalizations.of(context)!.settingsRelockSaveFailed;
    if (await context.read<SettingsViewModel>().setRelockDelay(delay) || !context.mounted) return;
    showIlchonToast(context, failed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.read<SettingsViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final limits = [
      l10n.settingsLimit1,
      l10n.settingsLimit2,
      l10n.settingsLimit3,
      l10n.settingsLimit4,
      l10n.settingsLimit5,
    ];
    return ColoredBox(
      color: colors.bg,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: IlchonSpace.space20),
              children: [
                _Pad(
                  child: Semantics(
                    header: true,
                    child: Text(l10n.settingsTitle, style: theme.text.heading2.copyWith(color: colors.text)),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space12),
                _Pad(
                  child: IlchonCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.dangerText),
                        const SizedBox(width: IlchonSpace.space8),
                        Expanded(
                          child: Text(l10n.shellBanner, style: theme.text.body2.copyWith(color: colors.text)),
                        ),
                      ],
                    ),
                  ),
                ),
                _Section(l10n.settingsSecKey),
                ViewStreamBuilder<MeView?>(
                  stream: model.core.me,
                  builder: (context, me) => IlchonListRow(
                    title: l10n.settingsNpub,
                    subtitle: me?.npub,
                    trailing: IlchonIcon(IlchonIconKind.copy, size: IlchonSpace.space20, color: colors.textDim),
                    onTap: me == null ? null : () => _toast(context, model.copyNpub(me.npub)),
                  ),
                ),
                ViewStreamBuilder<int>(
                  stream: model.core.openRelays,
                  builder: (context, count) => IlchonListRow(
                    title: l10n.settingsRelayCount,
                    trailing: Text('$count', style: theme.text.body1Numeric.copyWith(color: colors.text)),
                  ),
                ),
                _Section(l10n.settingsSecProtect),
                IlchonListRow(
                  title: l10n.settingsSecretWords,
                  trailing: IlchonIcon(IlchonIconKind.eye, size: IlchonSpace.space20, color: colors.textDim),
                  onTap: model.openWords,
                ),
                if (model.canLock)
                  IlchonListRow(
                    title: l10n.settingsLockNow,
                    trailing: IlchonIcon(IlchonIconKind.lock, size: IlchonSpace.space20, color: colors.textDim),
                    onTap: model.lockNow,
                  ),
                _Section(l10n.settingsRelockTitle),
                _Pad(
                  child: ViewStreamBuilder<RelockDelay>(
                    stream: model.core.watchRelockDelay(),
                    builder: (context, delay) => IlchonSegmentedControl<RelockDelay>(
                      segments: [
                        for (final choice in RelockDelay.values)
                          IlchonSegment(value: choice, label: l10n.settingsRelockMin(choice.minutes)),
                      ],
                      selected: delay,
                      onChanged: (choice) => _saveRelock(context, choice),
                    ),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space8),
                _Pad(
                  child: Text(l10n.settingsRelockHelp, style: theme.text.body2.copyWith(color: colors.textDim)),
                ),
                _Section(l10n.settingsSecSupport),
                _Pad(
                  child: Text(l10n.settingsSupportBody, style: theme.text.body2.copyWith(color: colors.textDim)),
                ),
                const SizedBox(height: IlchonSpace.space12),
                _Pad(
                  child: IlchonButton(
                    label: l10n.settingsSupportCopy,
                    variant: IlchonButtonVariant.secondary,
                    onPressed: () => _toast(context, model.copySupportLog()),
                  ),
                ),
                _Section(l10n.settingsSecAbout),
                _Pad(
                  child: Text(
                    '${l10n.lockAppName} · ${l10n.settingsSupportVersion(_appVersion)}',
                    style: theme.text.body1.copyWith(color: colors.text),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space12),
                _Pad(
                  child: Semantics(
                    header: true,
                    child: Text(l10n.settingsLimitsTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                  ),
                ),
                for (final line in limits)
                  _Pad(
                    child: Padding(
                      padding: const EdgeInsets.only(top: IlchonSpace.space8),
                      child: Text(line, style: theme.text.body2.copyWith(color: colors.textDim)),
                    ),
                  ),
                _Section(l10n.settingsSecDanger),
                _Pad(
                  child: Text(l10n.settingsResetHelp, style: theme.text.body2.copyWith(color: colors.textDim)),
                ),
                const SizedBox(height: IlchonSpace.space12),
                _Pad(
                  child: IlchonButton(label: l10n.settingsReset, destructive: true, onPressed: model.askReset),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _Pad extends StatelessWidget {
  const _Pad({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page),
    child: child,
  );
}

final class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(IlchonSpace.page, IlchonSpace.space24, IlchonSpace.page, IlchonSpace.space8),
      child: Semantics(
        header: true,
        child: Text(title, style: theme.text.body3.copyWith(color: theme.colors.textDim)),
      ),
    );
  }
}
