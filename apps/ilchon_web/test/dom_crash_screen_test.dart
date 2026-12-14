@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/l10n/generated/ilchon_localizations.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/page_web.dart';
import 'package:ilchon_web/run_with_crash_screen.dart';
import 'package:web/web.dart' as web;

void main() {
  testWidgets('a visibility callback that throws shows the crash screen', (tester) async {
    final previousBuilder = ErrorWidget.builder;
    final previousFlutterHandler = FlutterError.onError;
    final previousPlatformHandler = PlatformDispatcher.instance.onError;
    tester.binding.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);

    var failToReadPage = false;
    final clock = VirtualClock(const Instant(1790000000000));
    final lock = await LockSession.open(
      vault: MemoryProfileVault(clock),
      clock: clock,
      page: () {
        if (failToReadPage) throw StateError('private visibility error');
        return (hidden: false, focused: true, blurCovers: false);
      },
    );
    addTearDown(lock.dispose);

    try {
      runWithCrashScreen(
        reload: () {},
        logErrors: false,
        start: (showApp) async {
          wirePageEvents(lock);
          showApp(const Text('App is ready', textDirection: TextDirection.ltr));
        },
      );
      await tester.pumpAndSettle();
      expect(find.text('App is ready'), findsOneWidget);

      failToReadPage = true;
      try {
        Zone.root.run(() => web.document.dispatchEvent(web.Event('visibilitychange')));
      } finally {
        failToReadPage = false;
      }
      await tester.pumpAndSettle();

      final l10n = lookupIlchonLocalizations(const Locale('ko'));
      expect(find.text(l10n.shellCrashTitle), findsOneWidget);
      expect(find.text('App is ready'), findsNothing);
      expect(find.textContaining('private visibility error'), findsNothing);
    } finally {
      ErrorWidget.builder = previousBuilder;
      FlutterError.onError = previousFlutterHandler;
      PlatformDispatcher.instance.onError = previousPlatformHandler;
    }
  });
}
