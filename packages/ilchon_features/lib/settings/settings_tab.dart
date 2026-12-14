library;

import 'dart:async';

import 'package:flutter/widgets.dart' hide LockState;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show CopyOutcome, CopyText, NavDispatch;
import 'backup_file_port.dart';
import 'settings_view_models.dart';
import 'theme_sheet.dart';
import 'view_stream_builder.dart';

/// The app version shown under about; set with `--dart-define=ILCHON_VERSION=...`.
const String _appVersion = String.fromEnvironment('ILCHON_VERSION', defaultValue: 'dev');

/// The numeric build number shown after [_appVersion]; set with `--dart-define=ILCHON_BUILD_NUMBER=...`.
const String _appBuildNumber = String.fromEnvironment('ILCHON_BUILD_NUMBER');

/// The short commit hash shown next to [_appVersion]; set with `--dart-define=ILCHON_COMMIT=...`.
const String _appCommit = String.fromEnvironment('ILCHON_COMMIT');

/// Formats [version], [buildNumber], and [commit] as shown under about, or returns null when no release label exists.
String? formatAppVersion({required String version, String buildNumber = '', String commit = ''}) {
  final trimmedVersion = version.trim();
  final trimmedBuild = buildNumber.trim();
  final trimmedCommit = commit.trim();
  final hasVersion = trimmedVersion.isNotEmpty && trimmedVersion != 'dev';
  final hasBuild = trimmedBuild.isNotEmpty;
  final hasCommit = trimmedCommit.isNotEmpty && trimmedCommit != 'unknown';
  final baseVersion = hasVersion
      ? (hasBuild && !trimmedVersion.contains('+') ? '$trimmedVersion+$trimmedBuild' : trimmedVersion)
      : '';
  if (hasVersion && hasCommit) {
    return baseVersion.contains('($trimmedCommit)') ? baseVersion : '$baseVersion ($trimmedCommit)';
  }
  if (hasVersion) return baseVersion;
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
    this.appBuildNumber = _appBuildNumber,
    this.appCommit = _appCommit,
  });

  final NavDispatch dispatch;
  final CopyText copy;

  /// Shows a top bar with a back button that calls this; without it the screen shows a plain title.
  final VoidCallback? onBack;

  /// The app version label shown under about, defaulting to `ILCHON_VERSION`.
  final String appVersion;

  /// The build number appended after [appVersion], defaulting to `ILCHON_BUILD_NUMBER`.
  final String appBuildNumber;

  /// The short commit hash shown under about, defaulting to `ILCHON_COMMIT`.
  final String appCommit;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => SettingsViewModel(core: context.read<IlchonCore>(), dispatch: dispatch, copy: copy),
      child: _SettingsView(
        dispatch: dispatch,
        onBack: onBack,
        versionLabel: formatAppVersion(version: appVersion, buildNumber: appBuildNumber, commit: appCommit),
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

  Future<void> _verifyBackup(BuildContext context, SettingsViewModel model) async {
    final l10n = IlchonLocalizations.of(context)!;
    final result = await model.verifyBackup();
    if (!context.mounted) return;
    switch (result) {
      case Ok(value: final status):
        final message = switch (status.health) {
          BackupHealth.verified ||
          BackupHealth.partial => l10n.settingsBackupRelayCount(status.totalRelays, status.verifiedRelays),
          BackupHealth.empty => l10n.settingsBackupEmptyTitle,
          BackupHealth.newerVersion => l10n.settingsBackupNewerTitle,
          BackupHealth.unavailable || BackupHealth.idle || BackupHealth.checking => l10n.settingsBackupUnavailableTitle,
        };
        final level = status.health == BackupHealth.verified
            ? CoconutToastLevel.success
            : status.health == BackupHealth.unavailable
            ? CoconutToastLevel.error
            : CoconutToastLevel.info;
        showIlchonToast(context, message, level: level, showIcon: true);
      case Err():
        showIlchonToast(context, l10n.settingsBackupUnavailableTitle, level: CoconutToastLevel.error, showIcon: true);
    }
  }

  Future<void> _exportBackup(BuildContext context, SettingsViewModel model, BackupFileTransfer transfer) async {
    final l10n = IlchonLocalizations.of(context)!;
    final sealed = await model.exportBackupFile();
    if (!context.mounted) return;
    switch (sealed) {
      case Ok(value: final contents):
        final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
        final saved = await transfer.saveTextFile('ilchon-backup-$stamp.json', contents);
        if (!context.mounted) return;
        showIlchonToast(
          context,
          saved ? l10n.settingsBackupExported : l10n.settingsBackupExportFailed,
          level: saved ? CoconutToastLevel.success : CoconutToastLevel.error,
          showIcon: true,
        );
      case Err():
        showIlchonToast(context, l10n.settingsBackupExportFailed, level: CoconutToastLevel.error, showIcon: true);
    }
  }

  Future<void> _importBackup(BuildContext context, SettingsViewModel model, BackupFileTransfer transfer) async {
    final l10n = IlchonLocalizations.of(context)!;
    final fileText = await transfer.pickTextFile();
    if (fileText == null || !context.mounted) return;
    final result = await model.importBackupFile(fileText);
    if (!context.mounted) return;
    switch (result) {
      case Ok(value: (:final imported)):
        showIlchonToast(
          context,
          imported > 0 ? l10n.settingsBackupImported(imported) : l10n.settingsBackupImportedNone,
          level: CoconutToastLevel.success,
          showIcon: true,
        );
      case Err(error: CoreFailure.newerVersion):
        showIlchonToast(context, l10n.settingsBackupNewerTitle, level: CoconutToastLevel.error, showIcon: true);
      case Err():
        showIlchonToast(context, l10n.settingsBackupImportInvalid, level: CoconutToastLevel.error, showIcon: true);
    }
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
                            IlchonText(
                              l10n.settingsRelockHelp,
                              style: theme.text.body2.copyWith(color: colors.textDim),
                            ),
                          ],
                        ),
                      ),
                      if (model.backupStatus case final statusStream?) ...[
                        const SizedBox(height: IlchonSpace.space12),
                        ViewStreamBuilder<BackupStatusView>(
                          stream: statusStream,
                          builder: (context, status) => _BackupStatusCard(
                            status: status,
                            transfer: Provider.of<BackupFileTransfer?>(context, listen: false),
                            onVerify: () => _verifyBackup(context, model),
                            onExport: (transfer) => _exportBackup(context, model, transfer),
                            onImport: (transfer) => _importBackup(context, model, transfer),
                          ),
                        ),
                      ],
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
                            IlchonText(
                              l10n.settingsSupportBody,
                              style: theme.text.body2.copyWith(color: colors.textDim),
                            ),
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

final class _BackupStatusCard extends StatelessWidget {
  const _BackupStatusCard({
    required this.status,
    required this.transfer,
    required this.onVerify,
    required this.onExport,
    required this.onImport,
  });

  final BackupStatusView status;
  final BackupFileTransfer? transfer;
  final VoidCallback onVerify;
  final void Function(BackupFileTransfer) onExport;
  final void Function(BackupFileTransfer) onImport;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final (iconKind, iconColor, title, body) = switch (status.health) {
      BackupHealth.verified => (
        IlchonIconKind.shieldCheck,
        colors.success,
        l10n.settingsBackupVerifiedTitle,
        l10n.settingsBackupRelayCount(status.totalRelays, status.verifiedRelays),
      ),
      BackupHealth.partial => (
        IlchonIconKind.warning,
        colors.warning,
        l10n.settingsBackupPartialTitle,
        l10n.settingsBackupRelayCount(status.totalRelays, status.verifiedRelays),
      ),
      BackupHealth.unavailable => (
        IlchonIconKind.warning,
        colors.danger,
        l10n.settingsBackupUnavailableTitle,
        l10n.settingsBackupUnavailableBody,
      ),
      BackupHealth.empty => (
        IlchonIconKind.key,
        colors.textDim,
        l10n.settingsBackupEmptyTitle,
        l10n.settingsBackupEmptyBody,
      ),
      BackupHealth.checking => (
        IlchonIconKind.key,
        colors.textDim,
        l10n.settingsBackupCheckingTitle,
        l10n.settingsBackupCheckingBody,
      ),
      BackupHealth.newerVersion => (
        IlchonIconKind.warning,
        colors.warning,
        l10n.settingsBackupNewerTitle,
        l10n.settingsBackupNewerBody,
      ),
      BackupHealth.idle => (
        IlchonIconKind.key,
        colors.textDim,
        l10n.settingsBackupIdleTitle,
        l10n.settingsBackupIdleBody,
      ),
    };
    final checkedMs = status.checkedAtMs;
    final checkedLabel = checkedMs == null
        ? null
        : l10n.settingsBackupLastChecked(
            DateFormat.yMMMd(l10n.localeName).format(DateTime.fromMillisecondsSinceEpoch(checkedMs)),
          );
    final checking = status.health == BackupHealth.checking;

    return IlchonCard(
      color: colors.homeSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Row(
              children: [
                IlchonIcon(iconKind, size: IlchonSpace.space20, color: iconColor),
                const SizedBox(width: IlchonSpace.space8),
                Expanded(
                  child: Text(l10n.settingsBackupTitle, style: theme.text.body1.copyWith(color: colors.text)),
                ),
              ],
            ),
          ),
          const SizedBox(height: IlchonSpace.space8),
          Text(title, style: theme.text.body1.copyWith(color: colors.text)),
          const SizedBox(height: IlchonSpace.space4),
          IlchonText(body, style: theme.text.body2.copyWith(color: colors.textDim)),
          if (checkedLabel != null) ...[
            const SizedBox(height: IlchonSpace.space4),
            Text(checkedLabel, style: theme.text.body3.copyWith(color: colors.textDim)),
          ],
          const SizedBox(height: IlchonSpace.space12),
          IlchonButton(
            label: l10n.settingsBackupVerifyNow,
            variant: IlchonButtonVariant.secondary,
            loading: checking,
            onPressed: checking ? null : onVerify,
          ),
          if (transfer case final fileTransfer?) ...[
            const SizedBox(height: IlchonSpace.space8),
            IlchonButton(
              label: l10n.settingsBackupExportFile,
              variant: IlchonButtonVariant.secondary,
              onPressed: () => onExport(fileTransfer),
            ),
            const SizedBox(height: IlchonSpace.space8),
            IlchonButton(
              label: l10n.settingsBackupImportFile,
              variant: IlchonButtonVariant.secondary,
              onPressed: () => onImport(fileTransfer),
            ),
          ],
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
