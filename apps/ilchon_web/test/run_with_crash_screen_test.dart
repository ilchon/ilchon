import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';
import 'package:ilchon_web/run_with_crash_screen.dart';

final _l10n = lookupAppLocalizations(const Locale('ko'));
const _ready = Text('App is ready', textDirection: TextDirection.ltr);

void _testWithCrashScreen(String description, Future<void> Function(WidgetTester) test) {
  testWidgets(description, (tester) async {
    final previousBuilder = ErrorWidget.builder;
    final previousFlutterHandler = FlutterError.onError;
    final previousPlatformHandler = PlatformDispatcher.instance.onError;
    tester.binding.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    try {
      await test(tester);
    } finally {
      ErrorWidget.builder = previousBuilder;
      FlutterError.onError = previousFlutterHandler;
      PlatformDispatcher.instance.onError = previousPlatformHandler;
    }
  });
}

void main() {
  _testWithCrashScreen('the install gate can draw the first frame without calling showApp', (tester) async {
    var frames = 0;
    runWithCrashScreen(
      reload: () {},
      logErrors: false,
      start: (_) async => runApp(_ready),
      onFirstFrame: () => frames++,
    );
    await tester.pumpAndSettle();
    expect(find.text('App is ready'), findsOneWidget);
    expect(frames, 1);
  });

  _testWithCrashScreen('startup failure reports the first frame of the crash screen once', (tester) async {
    var frames = 0;
    runWithCrashScreen(
      reload: () {},
      logErrors: false,
      start: (_) async => throw StateError('startup failed'),
      onFirstFrame: () => frames++,
    );
    expect(frames, 0);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.shellCrashTitle), findsOneWidget);
    expect(frames, 1);
  });

  _testWithCrashScreen('an uncaught future error leaves a persistent crash screen', (tester) async {
    final frames = <SchedulerPhase>[];
    final fail = Completer<void>();
    final finishStartup = Completer<void>();
    final startupFinished = Completer<void>();
    runWithCrashScreen(
      onFirstFrame: () => frames.add(tester.binding.schedulerPhase),
      reload: () {},
      logErrors: false,
      start: (showApp) async {
        showApp(_ready);
        unawaited(
          fail.future.then<void>((_) {
            throw StateError('private future error');
          }),
        );
        await finishStartup.future;
        showApp(_ready);
        startupFinished.complete();
      },
    );
    await tester.pumpAndSettle();
    expect(frames, [SchedulerPhase.postFrameCallbacks]);
    expect(find.text('App is ready'), findsOneWidget);

    fail.complete();
    await tester.pumpAndSettle();
    final title = find.text(_l10n.shellCrashTitle);
    expect(title, findsOneWidget);
    expect(find.text('App is ready'), findsNothing);
    expect(find.textContaining('private future error'), findsNothing);
    final firstTitle = tester.element(title);

    FlutterError.reportError(FlutterErrorDetails(exception: FlutterError('another private error')));
    finishStartup.complete();
    await tester.pumpAndSettle();
    expect(startupFinished.isCompleted, isTrue);
    expect(frames, hasLength(1));
    expect(tester.element(title), same(firstTitle));
    expect(find.text('App is ready'), findsNothing);
    expect(find.textContaining('another private error'), findsNothing);
  });

  _testWithCrashScreen('a framework build error replaces the preview with the reload screen', (tester) async {
    var reloads = 0;
    runWithCrashScreen(
      reload: () => reloads++,
      logErrors: false,
      start: (showApp) async => showApp(const CrashPreviewApp()),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CrashPreviewApp, skipOffstage: false), findsNothing);
    expect(find.text(_l10n.shellCrashTitle), findsOneWidget);
    expect(find.textContaining('crash preview'), findsNothing);
    expect(find.text(_l10n.uiCopyLogCopy), findsNothing);
    await tester.tap(find.text(_l10n.shellCrashReload));
    expect(reloads, 1);
  });

  _testWithCrashScreen('the crash screen keeps the chosen dark appearance', (tester) async {
    final theme = IlchonThemeController(IlchonAppearance.dark);
    addTearDown(theme.dispose);
    runWithCrashScreen(
      reload: () {},
      logErrors: false,
      themeController: theme,
      start: (showApp) async => showApp(const CrashPreviewApp()),
    );
    await tester.pumpAndSettle();

    final title = find.text(_l10n.shellCrashTitle);
    expect(title, findsOneWidget);
    final crashApp = tester.widget<SingleScreenApp>(find.byType(SingleScreenApp));
    expect(crashApp.pageKey, 'crash');
    expect(crashApp.themeController, same(theme));
  });

  _testWithCrashScreen('a platform error is handled without showing its message or stack', (tester) async {
    runWithCrashScreen(reload: () {}, logErrors: false, start: (showApp) async => showApp(_ready));
    await tester.pumpAndSettle();

    final handled = PlatformDispatcher.instance.onError!(
      StateError('private platform error'),
      StackTrace.fromString('private stack trace'),
    );
    await tester.pumpAndSettle();

    expect(handled, isTrue);
    expect(find.text(_l10n.shellCrashTitle), findsOneWidget);
    expect(find.text('App is ready'), findsNothing);
    expect(find.textContaining('private platform error'), findsNothing);
    expect(find.textContaining('private stack trace'), findsNothing);
  });

  _testWithCrashScreen('an image that fails to load leaves the app open', (tester) async {
    runWithCrashScreen(
      reload: () {},
      logErrors: false,
      start: (showApp) async {
        showApp(_ready);
        OneFrameImageStreamCompleter(Future<ImageInfo>.error(StateError('image unavailable')));
      },
    );
    await tester.pumpAndSettle();

    expect(find.text('App is ready'), findsOneWidget);
    expect(find.text(_l10n.shellCrashTitle), findsNothing);
  });
}
