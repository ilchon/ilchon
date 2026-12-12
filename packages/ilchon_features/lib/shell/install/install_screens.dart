import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../../app/qr_encode.dart';
import '../../connect/qr_view.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../settings/settings_view_models.dart' show copyToClipboard;
import '../../setup/setup_frame.dart';
import '../../setup/setup_view_models.dart' show CopyText;
import '../single_screen_app.dart';
import '../theme_controller.dart';

/// Which guidance the person sees before the app opens.
enum InstallScreenKind {
  /// Android: install the app.
  androidInstall,

  /// iOS Safari: add the page to the home screen.
  iosAddToHome,

  /// A desktop browser: the app is for phones.
  phoneOnly,

  /// A browser inside another app: open the link in Safari or Chrome.
  inAppBrowser,
}

/// The guidance screen of [kind], alone under the design theme.
///
/// [link] is the address to open on the phone or in the other browser. [onContinue] skips the guidance; null
/// hides the skip. [onInstall] runs the browser's install prompt on Android; null hides the install button.
/// [qrEncode] draws [link] as a QR on the phone-only screen; null shows the link alone.
final class InstallGuidanceApp extends StatelessWidget {
  const InstallGuidanceApp({
    super.key,
    required this.kind,
    required this.link,
    this.onContinue,
    this.onInstall,
    this.qrEncode,
    this.copy = copyToClipboard,
    this.themeController,
  });

  final InstallScreenKind kind;
  final String link;
  final VoidCallback? onContinue;
  final VoidCallback? onInstall;
  final QrEncode? qrEncode;
  final CopyText copy;

  /// The appearance the person chose; null draws the light default.
  final IlchonThemeController? themeController;

  @override
  Widget build(BuildContext context) => SingleScreenApp(
    pageKey: 'install-${kind.name}',
    themeController: themeController,
    child: InstallGuidanceScreen(
      kind: kind,
      link: link,
      onContinue: onContinue,
      onInstall: onInstall,
      qrEncode: qrEncode,
      copy: copy,
    ),
  );
}

final class InstallGuidanceScreen extends StatelessWidget {
  const InstallGuidanceScreen({
    super.key,
    required this.kind,
    required this.link,
    this.onContinue,
    this.onInstall,
    this.qrEncode,
    this.copy = copyToClipboard,
  });

  final InstallScreenKind kind;
  final String link;
  final VoidCallback? onContinue;
  final VoidCallback? onInstall;
  final QrEncode? qrEncode;
  final CopyText copy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final dim = theme.text.body2.copyWith(color: theme.colors.textDim);
    final onContinue = this.onContinue;
    final onInstall = this.onInstall;
    final qrModules = switch (kind == InstallScreenKind.phoneOnly ? qrEncode?.call(link) : null) {
      final modules? when modules.isNotEmpty => modules,
      _ => null,
    };
    final skip = onContinue == null
        ? null
        : IlchonButton(label: l10n.installIosContinue, variant: IlchonButtonVariant.text, onPressed: onContinue);
    final copyLink = IlchonButton(
      label: l10n.installCopyLink,
      variant: kind == InstallScreenKind.inAppBrowser ? IlchonButtonVariant.primary : IlchonButtonVariant.secondary,
      onPressed: () async {
        final copied = await copy(link);
        if (!context.mounted) return;
        showIlchonToast(context, copied ? l10n.installLinkCopied : l10n.installLinkCopyFailed);
      },
    );
    final brandHeader = <Widget>[
      Align(
        alignment: Alignment.centerLeft,
        child: IlchonWordmark(size: IlchonWordmarkSize.compact, semanticLabel: l10n.lockAppName),
      ),
      const SizedBox(height: IlchonSpace.space20),
    ];
    return switch (kind) {
      InstallScreenKind.androidInstall => SetupFrame(
        title: l10n.shellInstallAndroidTitle,
        children: [
          ...brandHeader,
          _Body(l10n.installAndroidBody),
          const SizedBox(height: IlchonSpace.space16),
          Text(l10n.installAndroidManual, style: dim),
        ],
        footer: [
          if (onInstall != null) IlchonButton(label: l10n.installAndroidButton, onPressed: onInstall),
          ?skip,
        ],
      ),
      InstallScreenKind.iosAddToHome => SetupFrame(
        title: l10n.installIosTitle,
        children: [
          ...brandHeader,
          _Step(1, l10n.installIosStep1),
          _Step(2, l10n.installIosStep2),
          _Step(3, l10n.installIosStep3),
          const SizedBox(height: IlchonSpace.space16),
          Text(l10n.installIosWarn, style: dim),
        ],
        footer: [?skip],
      ),
      InstallScreenKind.phoneOnly => SetupFrame(
        title: l10n.installGateTitle,
        children: [
          ...brandHeader,
          _Body(l10n.installGateBody),
          const SizedBox(height: IlchonSpace.space24),
          if (qrModules case final modules?)
            Center(
              child: Semantics(
                label: l10n.installGateTitle,
                image: true,
                child: QrView(modules: modules, size: 220),
              ),
            ),
          const SizedBox(height: IlchonSpace.space12),
          Center(
            child: Text(link, textAlign: TextAlign.center, style: dim),
          ),
        ],
        footer: [copyLink],
      ),
      InstallScreenKind.inAppBrowser => SetupFrame(
        title: l10n.installInappTitle,
        children: [
          ...brandHeader,
          _Body(l10n.installInappBody),
          const SizedBox(height: IlchonSpace.space16),
          _Step(1, l10n.installInappStep1),
          _Step(2, l10n.installInappStep2),
          _Step(3, l10n.installInappStep3),
          const SizedBox(height: IlchonSpace.space16),
          Text(l10n.installInappMenuHint, style: dim),
        ],
        footer: [copyLink],
      ),
    };
  }
}

final class _Body extends StatelessWidget {
  const _Body(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Text(text, style: theme.text.body1.copyWith(color: theme.colors.text));
  }
}

final class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: IlchonSpace.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(color: theme.colors.primary, shape: BoxShape.circle),
            child: SizedBox.square(
              dimension: IlchonSpace.space24,
              child: Center(
                child: Text('$number', style: theme.text.caption.copyWith(color: theme.colors.onPrimary)),
              ),
            ),
          ),
          const SizedBox(width: IlchonSpace.space12),
          Expanded(
            child: Text(text, style: theme.text.body1.copyWith(color: theme.colors.text)),
          ),
        ],
      ),
    );
  }
}
