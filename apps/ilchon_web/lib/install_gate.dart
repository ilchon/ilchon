import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:ilchon_features/app/qr_encode.dart';
import 'package:ilchon_features/shell/install/install_screens.dart';
import 'package:ilchon_features/shell/install/install_state.dart';
import 'package:ilchon_features/shell/theme_controller.dart';
import 'package:web/web.dart' as web;

import 'build_kind.dart';

@JS('navigator.standalone')
external JSBoolean? get _navigatorStandalone;

/// Only the development and test entry point references the override parser.
bool skipInstallForPreview(BuildKind kind, Uri page, bool installed) {
  final build = switch (kind) {
    BuildKind.deploy => InstallBuild.deploy,
    BuildKind.test => InstallBuild.test,
    BuildKind.dev => InstallBuild.dev,
  };
  final override = resolveBuildOverride(
    build: build,
    installed: installed,
    testTokens: build == InstallBuild.test ? page.queryParameters['ilchon_test'] : null,
  );
  return override.skipGate || override.installed;
}

/// Returns the actual install state on entry, or null when the gate blocks entry.
/// [loadQrEncode] is called only for the phone-only screen, which shows the page as a QR to scan with the phone.
/// [themeController] draws the guidance in the appearance the person chose.
Future<InstallState?> passInstallGate(
  Uri page, {
  bool Function(bool installed)? previewOverride,
  Future<QrEncode?> Function()? loadQrEncode,
  IlchonThemeController? themeController,
  bool allowBrowserContinue = false,
}) async {
  final state = resolveInstallState((
    displayMode: web.window.matchMedia('(display-mode: standalone)').matches ? 'standalone' : 'browser',
    navigatorStandalone: _navigatorStandalone?.toDart ?? false,
  ));
  if (previewOverride?.call(state.installed) ?? state.installed) return state;

  final navigator = web.window.navigator;
  final userAgent = navigator.userAgent;
  final touchPoints = navigator.maxTouchPoints;
  final kind = switch (classifyDevice(userAgent, touchPoints).platform) {
    _ when isInAppBrowser(userAgent) => InstallScreenKind.inAppBrowser,
    Platform.ios => InstallScreenKind.iosAddToHome,
    Platform.android => InstallScreenKind.androidInstall,
    Platform.desktop when needsPhoneGate(userAgent, touchPoints, page.host) => InstallScreenKind.phoneOnly,
    Platform.desktop => null,
  };
  if (kind == null) return state;

  final canContinue =
      allowBrowserContinue && (kind == InstallScreenKind.iosAddToHome || kind == InstallScreenKind.androidInstall);
  final continued = Completer<void>();
  void continueInBrowser() {
    if (!continued.isCompleted) continued.complete();
  }

  final qrEncode = kind == InstallScreenKind.phoneOnly ? await loadQrEncode?.call() : null;
  runApp(
    InstallGuidanceApp(
      kind: kind,
      link: page.toString(),
      onContinue: canContinue ? continueInBrowser : null,
      qrEncode: qrEncode,
      themeController: themeController,
    ),
  );
  if (!canContinue) return null;
  await continued.future;
  return state;
}
