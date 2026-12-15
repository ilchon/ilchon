import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart' show VaultException;
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../settings/settings_view_models.dart' show copyToClipboard;
import '../setup/setup_view_models.dart' show CopyText;
import 'notice_screen.dart';
import 'single_screen_app.dart';
import 'theme_controller.dart';

/// The storage gate when this profile is already open in another tab.
final class SingleTabBlockedApp extends StatelessWidget {
  const SingleTabBlockedApp({super.key, required this.onReload, this.themeController, this.locale});

  final VoidCallback onReload;

  /// The appearance the person chose; null draws the light default.
  final IlchonThemeController? themeController;

  /// The language to show; null follows the device and falls back to Korean.
  final Locale? locale;

  @override
  Widget build(BuildContext context) => SingleScreenApp(
    pageKey: 'single-tab-blocked',
    themeController: themeController,
    locale: locale,
    child: Builder(
      builder: (context) {
        final l10n = IlchonLocalizations.of(context)!;
        final theme = IlchonTheme.of(context);
        return ColoredBox(
          color: theme.colors.bg,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(IlchonSpace.space24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.shellBootErrorTab,
                          textAlign: TextAlign.center,
                          style: theme.text.heading3.copyWith(color: theme.colors.text),
                        ),
                      ),
                      const SizedBox(height: IlchonSpace.space24),
                      IlchonButton(label: l10n.shellReload, onPressed: onReload),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Why the app could not start.
enum StartFailure {
  /// `core_js` did not load, or did not answer in time.
  engine,

  /// The store could not be read: blocked or private mode.
  storage,

  /// The stored data is damaged and only a reset gets the app going again.
  storageDamaged,

  /// The browser refused to store enough data to finish opening the profile.
  storageQuota,

  /// The store was written by a newer app than this one, so this one stops.
  storeNewer,

  /// The profile was restored on another device, so this one stopped.
  replaced,
}

/// The only screen of an app that could not start: one notice under the design theme. Nothing else can run.
///
/// [log] is what "copy log" puts on the clipboard. [onReload] adds a reload action; [onReset] adds the reset action
/// of a damaged store and is asked only after the person confirmed.
final class StartFailedApp extends StatelessWidget {
  const StartFailedApp({
    super.key,
    required this.failure,
    this.log,
    this.onReload,
    this.onReset,
    this.copy = copyToClipboard,
    this.themeController,
    this.locale,
  });

  final StartFailure failure;
  final String? log;
  final VoidCallback? onReload;
  final Future<void> Function()? onReset;
  final CopyText copy;

  /// The appearance the person chose; null draws the light default.
  final IlchonThemeController? themeController;

  /// The language to show; null follows the device and falls back to Korean.
  final Locale? locale;

  @override
  Widget build(BuildContext context) => SingleScreenApp(
    pageKey: 'start-failed',
    themeController: themeController,
    locale: locale,
    child: _StartFailedScreen(
      failure: failure,
      log: log ?? 'start-failure: ${failure.name}',
      onReload: onReload,
      onReset: onReset,
      copy: copy,
    ),
  );
}

final class _StartFailedScreen extends StatefulWidget {
  const _StartFailedScreen({
    required this.failure,
    required this.log,
    required this.onReload,
    required this.onReset,
    required this.copy,
  });

  final StartFailure failure;
  final String log;
  final VoidCallback? onReload;
  final Future<void> Function()? onReset;
  final CopyText copy;

  @override
  State<_StartFailedScreen> createState() => _StartFailedScreenState();
}

final class _StartFailedScreenState extends State<_StartFailedScreen> {
  bool _confirmingReset = false;
  bool _resetting = false;
  bool _resetFailed = false;

  void _askReset() {
    if (_resetting) return;
    setState(() => _confirmingReset = true);
  }

  void _cancelReset() {
    if (_resetting) return;
    setState(() => _confirmingReset = false);
  }

  Future<void> _confirmReset(Future<void> Function() reset) async {
    if (_resetting) return;
    setState(() {
      _confirmingReset = false;
      _resetting = true;
    });
    try {
      await reset();
      _resetFailed = false;
    } on VaultException {
      _resetFailed = true;
    } finally {
      if (mounted) setState(() => _resetting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final failure = widget.failure;
    final (title, body) = switch (failure) {
      StartFailure.engine => (null, l10n.lockErrGeneric),
      StartFailure.storage => (null, l10n.lockErrStorageUnavailable),
      StartFailure.storageDamaged => (
        l10n.shellStorageDamagedTitle,
        _resetFailed ? l10n.shellStorageResetFailed : l10n.shellStorageDamagedBody,
      ),
      StartFailure.storageQuota => (l10n.shellStorageQuotaTitle, l10n.shellStorageQuotaBody),
      StartFailure.storeNewer => (l10n.shellStoreNewerTitle, l10n.shellStoreNewerBody),
      StartFailure.replaced => (
        l10n.shellReplacedTitle,
        _resetFailed ? l10n.shellStorageResetFailed : l10n.shellReplacedBody,
      ),
    };
    final onReload = widget.onReload;
    final onReset = widget.onReset;
    return Stack(
      children: [
        NoticeScreen(
          title: title,
          body: body,
          actions: [
            if (onReload != null) IlchonButton(label: l10n.shellReload, onPressed: _resetting ? null : onReload),
            if ((failure == StartFailure.storageDamaged || failure == StartFailure.replaced) && onReset != null)
              IlchonButton(
                label: _resetFailed ? l10n.shellResetRetry : l10n.shellStorageReset,
                destructive: true,
                variant: IlchonButtonVariant.secondary,
                onPressed: _resetting ? null : _askReset,
              ),
            CopyLogButton(log: widget.log, copy: widget.copy),
          ],
        ),
        if (_confirmingReset && onReset != null)
          IlchonConfirmOverlay(
            onDismiss: _cancelReset,
            dialog: IlchonConfirmDialog(
              title: l10n.lockResetTitle,
              message: l10n.lockResetBody,
              confirmLabel: l10n.lockResetConfirm,
              cancelLabel: l10n.uiCancel,
              destructive: true,
              onCancel: _cancelReset,
              onConfirm: () => _confirmReset(onReset),
            ),
          ),
      ],
    );
  }
}
