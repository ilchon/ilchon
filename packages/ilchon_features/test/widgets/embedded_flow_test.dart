import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';

import '../setup/setup_harness.dart';

const _rootMarker = 'embedded-root';
const _connectMarker = 'embedded-connect';
const _plainCover = ValueKey('plain-cover');

ScreenTable _testScreens(NavController controller) => ScreenTable(
  root: (context, tab) => Builder(
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(_rootMarker),
        Text(IlchonLocalizations.of(context)!.localeName, key: const ValueKey('resolved-locale')),
      ],
    ),
  ),
  layers: {
    LayerKind.connect: (context) => const Text(_connectMarker),
    LayerKind.setupStart: (context) => StartScreen(dispatch: (_) {}),
  },
);

final class _NoopRouteParser extends RouteInformationParser<Object> {
  const _NoopRouteParser();

  @override
  Future<Object> parseRouteInformation(RouteInformation routeInformation) async => const Object();
}

final class _HostPage extends Page<void> {
  const _HostPage({required this.child}) : super(key: const ValueKey('host-page'));

  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) =>
      PageRouteBuilder<void>(settings: this, pageBuilder: (context, _, _) => child);
}

final class _HostRouterDelegate extends RouterDelegate<Object> with ChangeNotifier {
  _HostRouterDelegate({required this.child, required this.onHostPop});

  final Widget child;
  final VoidCallback onHostPop;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [_HostPage(child: child)],
    onDidRemovePage: (_) {},
  );

  @override
  Future<bool> popRoute() async {
    onHostPop();
    return true;
  }

  @override
  Future<void> setNewRoutePath(Object configuration) async {}
}

void main() {
  testWidgets('embeds inside a host WidgetsApp and resolves supported and fallback locales', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    addTearDown(h.lock.dispose);
    final history = InMemoryHistoryPort();
    final controller = NavController(history: history, activation: ImmediateActivationClock(h.clock), clock: h.clock)
      ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);

    Widget buildHost(Locale hostLocale) => WidgetsApp(
      color: const Color(0xFFFFFFFF),
      locale: hostLocale,
      supportedLocales: const [Locale('es', 'ES'), Locale('en', 'US'), Locale('ko')],
      localizationsDelegates: const [GlobalWidgetsLocalizations.delegate],
      builder: (_, _) => IlchonEmbeddedFlow(
        flow: h.flow,
        lock: h.lock,
        clock: h.clock,
        controller: controller,
        screens: _testScreens(controller),
        history: history,
      ),
    );

    await tester.pumpWidget(buildHost(const Locale('es', 'ES')));
    await tester.pumpAndSettle();
    expect(find.byType(WidgetsApp), findsOneWidget);
    expect(find.text(_rootMarker), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('resolved-locale'))).data, 'ko');

    await tester.pumpWidget(buildHost(const Locale('en', 'US')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('resolved-locale'))).data, 'en');
  });

  testWidgets('InMemoryHistoryPort and ImmediateActivationClock open and close layers without a browser', (
    tester,
  ) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    addTearDown(h.lock.dispose);
    final history = InMemoryHistoryPort();
    final controller = NavController(history: history, activation: ImmediateActivationClock(h.clock), clock: h.clock)
      ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);

    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: const [GlobalWidgetsLocalizations.delegate],
        builder: (_, _) => IlchonEmbeddedFlow(
          flow: h.flow,
          lock: h.lock,
          clock: h.clock,
          controller: controller,
          screens: _testScreens(controller),
          history: history,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await h.clock.advance(const Duration(milliseconds: 500));
    controller.open(LayerKind.connect);
    await tester.pumpAndSettle();
    expect(history.serial, 1);
    expect(controller.state.layers, [LayerKind.connect]);
    expect(find.text(_connectMarker), findsOneWidget);

    controller.close(LayerKind.connect);
    await tester.pumpAndSettle();
    expect(history.serial, 0);
    expect(controller.state.layers, isEmpty);
    expect(find.text(_connectMarker), findsNothing);
    expect(find.text(_rootMarker), findsOneWidget);
  });

  testWidgets('host RootBackButtonDispatcher closes top Ilchon layer first, then exits to host', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    addTearDown(h.lock.dispose);
    final history = InMemoryHistoryPort();
    final controller = NavController(history: history, activation: ImmediateActivationClock(h.clock), clock: h.clock)
      ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);
    var hostExitCalls = 0;
    var hostPopCalls = 0;
    final dispatcher = RootBackButtonDispatcher();

    await tester.pumpWidget(
      WidgetsApp.router(
        color: const Color(0xFFFFFFFF),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: const [GlobalWidgetsLocalizations.delegate],
        backButtonDispatcher: dispatcher,
        routeInformationParser: const _NoopRouteParser(),
        routerDelegate: _HostRouterDelegate(
          onHostPop: () => hostPopCalls++,
          child: IlchonEmbeddedFlow(
            flow: h.flow,
            lock: h.lock,
            clock: h.clock,
            controller: controller,
            screens: _testScreens(controller),
            history: history,
            onExitHost: () => hostExitCalls++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await h.clock.advance(const Duration(milliseconds: 500));
    controller.open(LayerKind.connect);
    await tester.pumpAndSettle();
    expect(find.text(_connectMarker), findsOneWidget);

    final handledByIlchon = await dispatcher.didPopRoute();
    await tester.pumpAndSettle();
    expect(handledByIlchon, isTrue);
    expect(controller.state.layers, isEmpty);
    expect(find.text(_connectMarker), findsNothing);
    expect(hostExitCalls, 0);
    expect(hostPopCalls, 0);

    final propagatedToHost = await dispatcher.didPopRoute();
    await tester.pumpAndSettle();
    expect(propagatedToHost, isTrue);
    expect(hostExitCalls, 1);
    expect(hostPopCalls, 1);
  });

  testWidgets(
    'VaultCloseGuard hides UI during async cleanup, reveals UnlockScreen without reload, and keeps cover on error',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final h = await SetupHarness.open();
      await h.lock.create(goodPin, initial: const []);
      addTearDown(h.lock.dispose);
      final history = InMemoryHistoryPort();
      final controller = NavController(history: history, activation: ImmediateActivationClock(h.clock), clock: h.clock)
        ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);

      Completer<void>? pendingCleanup;
      var cleanupCalls = 0;
      final guard = VaultCloseGuard(h.lock, (_) {
        cleanupCalls++;
        return (pendingCleanup = Completer<void>()).future;
      });
      addTearDown(guard.dispose);

      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFFFFFFFF),
          locale: const Locale('ko'),
          supportedLocales: const [Locale('ko')],
          localizationsDelegates: const [GlobalWidgetsLocalizations.delegate],
          builder: (_, _) => IlchonEmbeddedFlow(
            flow: h.flow,
            lock: h.lock,
            clock: h.clock,
            controller: controller,
            screens: _testScreens(controller),
            history: history,
            closing: guard,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_rootMarker), findsOneWidget);
      expect(find.byKey(_plainCover), findsNothing);

      h.lock.lock();
      await tester.pump();
      expect(cleanupCalls, 1);
      expect(guard.value, isTrue);
      expect(find.byKey(_plainCover), findsOneWidget);
      expect(find.text(_rootMarker), findsNothing);
      expect(find.byType(IlchonPinPad), findsNothing);

      pendingCleanup!.complete();
      await tester.pumpAndSettle();
      expect(guard.value, isFalse);
      expect(find.byKey(_plainCover), findsNothing);
      expect(find.byType(IlchonPinPad), findsOneWidget);

      final keypad = find.byType(IlchonPinPad);
      for (final digit in goodPin.split('')) {
        await tester.tap(find.descendant(of: keypad, matching: find.text(digit)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(h.lock.state, isA<Unlocked>());
      expect(find.text(_rootMarker), findsOneWidget);

      h.lock.lock();
      await tester.pump();
      expect(cleanupCalls, 2);
      expect(guard.value, isTrue);
      pendingCleanup!.completeError(StateError('dispose failed'));
      await tester.pumpAndSettle();
      expect(guard.value, isTrue);
      expect(find.byKey(_plainCover), findsOneWidget);
      expect(find.byType(IlchonPinPad), findsNothing);
      expect(find.text(_rootMarker), findsNothing);
    },
  );

  testWidgets('IlchonEmbeddedFlow provides ScaffoldMessenger so showIlchonToast works inside a host WidgetsApp', (
    tester,
  ) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    addTearDown(h.lock.dispose);
    final history = InMemoryHistoryPort();
    final controller = NavController(history: history, activation: ImmediateActivationClock(h.clock), clock: h.clock)
      ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);

    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: const [GlobalWidgetsLocalizations.delegate],
        builder: (_, _) => IlchonEmbeddedFlow(
          flow: h.flow,
          lock: h.lock,
          clock: h.clock,
          controller: controller,
          history: history,
          screens: ScreenTable(
            root: (context, _) => Center(
              child: IlchonButton(label: '복사', onPressed: () => showIlchonToast(context, '복사했어요')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('복사'));
    await tester.pump();
    await tester.pump(IlchonMotion.durationBase);
    expect(find.text('복사했어요'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
