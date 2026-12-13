import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart';
import 'package:ilchon_features/ilchon_features.dart';

void runWithCrashScreen({
  required Future<void> Function(void Function(Widget) showApp) start,
  required VoidCallback reload,
  required bool logErrors,
  VoidCallback? onFirstFrame,
  IlchonThemeController? themeController,
}) {
  late final Zone appZone;
  var hasCrashed = false;

  void reportError(FlutterErrorDetails details, {bool fatal = true}) {
    if (hasCrashed) return;
    if (fatal) {
      hasCrashed = true;
      final crashApp = SingleScreenApp(
        pageKey: 'crash',
        themeController: themeController,
        child: CrashScreen(onReload: reload),
      );
      // The zone error handler runs in the parent zone, and a framework error can occur mid-build.
      appZone.run(() => scheduleMicrotask(() => runApp(crashApp)));
    }
    if (kDebugMode && logErrors) FlutterError.presentError(details);
  }

  void reportUncaughtError(Object error, StackTrace stack) {
    reportError(FlutterErrorDetails(exception: error, stack: stack));
  }

  runZonedGuarded<void>(() {
    appZone = Zone.current;
    ErrorWidget.builder = (_) => const SizedBox.shrink();
    FlutterError.onError = (details) {
      final imageLoadFailed = details.silent && details.library == 'image resource service';
      reportError(details, fatal: !imageLoadFailed);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      reportUncaughtError(error, stack);
      return true;
    };
    WidgetsFlutterBinding.ensureInitialized();
    // The install gate can draw the first frame directly, before showApp or the crash screen.
    if (onFirstFrame != null) WidgetsBinding.instance.addPostFrameCallback((_) => onFirstFrame());
    unawaited(
      start((app) {
        if (!hasCrashed) runApp(app);
      }),
    );
  }, reportUncaughtError);
}
