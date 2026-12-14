library;

import 'package:flutter/widgets.dart' hide LockState;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show CopyOutcome, CopyText, NavDispatch;
import 'settings_view_models.dart';
import 'theme_sheet.dart';
import 'view_stream_builder.dart';

/// The app version shown under about; set with `--dart-define=ILCHON_VERSION=...`.
const String _appVersion = String.fromEnvironment('ILCHON_VERSION', defaultValue: 'dev');

/// The short commit hash shown next to [_appVersion]; set with `--dart-define=ILCHON_COMMIT=...`.
const String _appCommit = String.fromEnvironment('ILCHON_COMMIT');

/// Formats [version] and [commit] as shown under about, or returns null when neither is a release label.
String? formatAppVersion({required String version, String commit = ''}) {
  final trimmedVersion = version.trim();
  final trimmedCommit = commit.trim();
  final hasVersion = trimmedVersion.isNotEmpty && trimmedVersion != 'dev';
  final hasCommit = trimmedCommit.isNotEmpty && trimmedCommit != 'unknown';
  if (hasVersion && hasCommit) {
    return trimmedVersion.contains('($trimmedCommit)') ? trimmedVersion : '$trimmedVersion ($trimmedCommit)';
  }
  if (hasVersion) return trimmedVersion;
  if (hasCommit) return trimmedCommit;
  return null;
}

/// App settings: theme, my key, the words, the lock, support, about and reset.
final class SettingsTab extends StatelessWidget {
  const SettingsTab({
    super.key,
    required this.dispatch,
    this.copy = copyToClipboard,
    this.onBack,
    this.appVersion = _appVersion,
    this.appCommit = _appCommit,
  });

  final NavDispatch dispatch;
  final CopyText copy;

  /// Shows a top bar with a back button that calls this; without it the screen shows a plain title.
  final VoidCallback? onBack;

  /// The app version label shown under about, defaulting to `ILCHON_VERSION`.
  final String appVersion;

  /// The short commit hash shown under about, defaulting to `ILCHON_COMMIT`.
  final String appCommit;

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
      child: _SettingsView(
        dispatch: dispatch,
        onBack: onBack,
        versionLabel: formatAppVersion(version: appVersion, commit: appCommit),
      ),
    );
  }
}

final class _SettingsView extends StatelessWidget {
  const _SettingsView({required this.dispatch, required this.onBack, required this.versionLabel});

  final NavDispatch dispatch;
  final VoidCallback? onBack;
  final String? versionLabel;

  Future<void> _toast(BuildContext context, Future<CopyOutcome> work) async {
    final l10n = IlchonLocalizations.of(context)!;
    final outcome = await work;
    if (!context.mounted) return;
    showIlchonToast(
      context,
      outcome == CopyOutcome.copied ? l10n.settingsCopied : l10n.settingsCopyFailed,
      level: outcome == CopyOutcome.copied ? CoconutToastLevel.success : CoconutToastLevel.error,
      showIcon: true,
    );
  }

  Future<void> _saveRelock(BuildContext context, RelockDelay delay) async {
    final failed = IlchonLocalizations.of(context)!.settingsRelockSaveFailed;
    if (await context.read<SettingsViewModel>().setRelockDelay(delay) || !context.mounted) return;
    showIlchonToast(context, failed, level: CoconutToastLevel.error, showIcon: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.read<SettingsViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final isDark = isDarkAppearance(context);
    final back = onBack;
    final version = versionLabel;
    Widget icon(IlchonIconKind kind) => IlchonIcon(kind, size: IlchonSpace.space20, color: colors.textDim);
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (back != null)
                  IlchonAppBar(
                    title: l10n.settingsAppTitle,
                    onBack: back,
                    backLabel: l10n.lockBack,
                    backgroundColor: colors.homeBg,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      IlchonSpace.page,
                      IlchonSpace.space20,
                      IlchonSpace.page,
                      IlchonSpace.space4,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(l10n.settingsAppTitle, style: theme.text.heading2.copyWith(color: colors.text)),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      IlchonSpace.page,
                      IlchonSpace.space12,
                      IlchonSpace.page,
                      IlchonSpace.space32,
                    ),
                    children: [
                      _Section(l10n.settingsSecDisplay),
                      IlchonButtonGroup(
                        children: [
                          IlchonGroupRow(
                            title: l10n.settingsTheme,
                            leading: icon(IlchonIconKind.theme),
                            valueText: isDark ? l10n.settingsThemeDark : l10n.settingsThemeLight,
                            showChevron: true,
                            onTap: () => dispatch(const TapOpen(LayerKind.themeSheet)),
                          ),
                        ],
                      ),
                      _Section(l10n.settingsSecProtect),
                      IlchonButtonGroup(
                        children: [
                          IlchonGroupRow(
                            title: l10n.settingsSecretWords,
                            leading: icon(IlchonIconKind.eye),
                            showChevron: true,
                            onTap: model.openWords,
                          ),
                          if (model.canLock)
                            IlchonGroupRow(
                              title: l10n.settingsLockNow,
                              leading: icon(IlchonIconKind.lock),
                              showChevron: true,
                              onTap: model.lockNow,
                            ),
                        ],
                      ),
                      const SizedBox(height: IlchonSpace.space12),
                      IlchonCard(
                        color: colors.homeSurface,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                l10n.settingsRelockTitle,
                                style: theme.text.body1.copyWith(color: colors.text),
                              ),
                            ),
                            const SizedBox(height: IlchonSpace.space12),
                            ViewStreamBuilder<RelockDelay>(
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
                            const SizedBox(height: IlchonSpace.space8),
                            Text(l10n.settingsRelockHelp, style: theme.text.body2.copyWith(color: colors.textDim)),
                          ],
                        ),
                      ),
                      _Section(l10n.settingsSecKey),
                      IlchonButtonGroup(
                        children: [
                          ViewStreamBuilder<MeView?>(
                            stream: model.core.me,
                            builder: (context, me) => _KeyRow(
                              npub: me?.npub,
                              icon: icon(IlchonIconKind.key),
                              onCopy: me == null ? null : () => _toast(context, model.copyNpub(me.npub)),
                            ),
                          ),
                          ViewStreamBuilder<int>(
                            stream: model.core.openRelays,
                            builder: (context, count) => IlchonGroupRow(
                              title: count > 0 ? l10n.settingsRelayStatusConnected : l10n.settingsRelayStatusConnecting,
                              subtitle: l10n.settingsRelayCount,
                              trailing: Text('$count', style: theme.text.body1Numeric.copyWith(color: colors.text)),
                            ),
                          ),
                        ],
                      ),
                      _Section(l10n.settingsSecSupport),
                      IlchonCard(
                        color: colors.homeSurface,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(l10n.settingsSupportBody, style: theme.text.body2.copyWith(color: colors.textDim)),
                            const SizedBox(height: IlchonSpace.space12),
                            IlchonButton(
                              label: l10n.settingsSupportCopy,
                              variant: IlchonButtonVariant.secondary,
                              onPressed: () => _toast(context, model.copySupportLog()),
                            ),
                          ],
                        ),
                      ),
                      _Section(l10n.settingsSecAbout),
                      IlchonButtonGroup(
                        children: [
                          IlchonGroupRow(
                            title: l10n.settingsLegalRow,
                            showChevron: true,
                            onTap: () => dispatch(const TapOpen(LayerKind.legalSheet)),
                          ),
                        ],
                      ),
                      const SizedBox(height: IlchonSpace.space12),
                      IlchonCard(
                        color: colors.homeSurface,
                        child: Text(
                          version == null
                              ? l10n.lockAppName
                              : '${l10n.lockAppName} · ${l10n.settingsSupportVersion(version)}',
                          style: theme.text.body1.copyWith(color: colors.text),
                        ),
                      ),
                      _Section(l10n.settingsSecDanger),
                      IlchonButtonGroup(
                        children: [
                          IlchonGroupRow(
                            title: l10n.settingsReset,
                            description: l10n.settingsResetHelp,
                            trailing: IlchonIcon(
                              IlchonIconKind.delete,
                              size: IlchonSpace.space20,
                              color: colors.danger,
                            ),
                            onTap: model.askReset,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// My npub, shortened until the person asks to see all of it; tapping the row copies the full key.
final class _KeyRow extends StatefulWidget {
  const _KeyRow({required this.npub, required this.icon, required this.onCopy});

  final String? npub;
  final Widget icon;
  final VoidCallback? onCopy;

  @override
  State<_KeyRow> createState() => _KeyRowState();
}

final class _KeyRowState extends State<_KeyRow> {
  bool _revealed = false;

  static String _shorten(String npub) =>
      npub.length <= 20 ? npub : '${npub.substring(0, 12)}…${npub.substring(npub.length - 6)}';

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final npub = widget.npub;
    if (npub == null) {
      return IlchonGroupRow(
        title: l10n.settingsNpub,
        leading: widget.icon,
        trailing: IlchonIcon(IlchonIconKind.copy, size: IlchonSpace.space20, color: colors.textDim),
        onTap: widget.onCopy,
      );
    }
    return Padding(
      padding: const EdgeInsets.all(IlchonSpace.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              widget.icon,
              const SizedBox(width: IlchonSpace.space12),
              Expanded(
                child: Text(l10n.settingsNpub, style: theme.text.body1.copyWith(color: colors.text)),
              ),
            ],
          ),
          const SizedBox(height: IlchonSpace.space12),
          CoconutCopyTextContainer(
            text: _revealed ? npub : _shorten(npub),
            copyText: npub,
            borderRadius: IlchonRadius.md,
            backgroundColor: colors.surfaceMuted,
            padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
            textStyle: theme.text.body2Numeric,
            semanticLabel: '${l10n.settingsNpub}: ${_revealed ? npub : _shorten(npub)}',
            onCopy: widget.onCopy == null ? null : (_) => widget.onCopy!(),
          ),
          const SizedBox(height: IlchonSpace.space8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CoconutUnderlinedButton(
              text: _revealed ? l10n.settingsHideKey : l10n.settingsRevealKey,
              textStyle: theme.text.body3,
              defaultColor: colors.textDim,
              onTap: () => setState(() => _revealed = !_revealed),
            ),
          ),
        ],
      ),
    );
  }
}

final class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        IlchonSpace.space4,
        IlchonSpace.space24,
        IlchonSpace.space4,
        IlchonSpace.space8,
      ),
      child: Semantics(
        header: true,
        child: Text(title, style: theme.text.body3.copyWith(color: theme.colors.textDim)),
      ),
    );
  }
}
