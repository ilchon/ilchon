import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/ilchon_localizations.dart';
import 'notice_screen.dart';
import 'single_screen_app.dart';
import 'theme_controller.dart';

final class CrashScreen extends StatelessWidget {
  const CrashScreen({super.key, required this.onReload});

  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context) ?? lookupIlchonLocalizations(const Locale('ko'));
    return NoticeScreen(
      title: l10n.shellCrashTitle,
      body: l10n.shellCrashBody,
      actions: [IlchonButton(label: l10n.shellCrashReload, onPressed: onReload)],
    );
  }
}

/// A dev preview of the crash screen: the first screen throws while it builds.
final class CrashPreviewApp extends StatelessWidget {
  const CrashPreviewApp({super.key, this.themeController, this.locale});

  /// The appearance the person chose; null draws the light default.
  final IlchonThemeController? themeController;

  /// The language to show; null follows the device and falls back to Korean.
  final Locale? locale;

  @override
  Widget build(BuildContext context) => SingleScreenApp(
    pageKey: 'crash-preview',
    themeController: themeController,
    locale: locale,
    child: const _Throws(),
  );
}

final class _Throws extends StatelessWidget {
  const _Throws();

  @override
  Widget build(BuildContext context) => throw StateError('crash preview');
}
