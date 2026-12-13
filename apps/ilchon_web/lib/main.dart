import 'dart:async';

import 'package:web/web.dart' as web;

import 'adapters/page_web.dart';
import 'adapters/theme_pref_web.dart';
import 'build_kind.dart';
import 'composition_root.dart';
import 'run_with_crash_screen.dart';

void main() {
  const build = String.fromEnvironment('ILCHON_BUILD');
  final buildKind = BuildKind.parse(build);
  // One controller for the app and the crash screen, so a crash keeps the appearance the person chose.
  final theme = createWebThemeController();
  runWithCrashScreen(
    start: (showApp) => build == 'dev' || build == 'test'
        ? runIlchon(buildKind, showApp: showApp, themeController: theme)
        : runDeployIlchon(showApp: showApp, themeController: theme),
    reload: reloadPage,
    onFirstFrame: () {
      final boot = web.document.getElementById('boot');
      if (boot == null) return;
      boot.setAttribute('data-done', '');
      Timer(const Duration(milliseconds: 180), () => boot.remove());
    },
    logErrors: buildKind == BuildKind.dev,
    themeController: theme,
  );
}
