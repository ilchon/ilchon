import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';

import '../setup/setup_harness.dart';
import 'nav_harness.dart';

/// Tests read the Korean copy; the test device is en-US by default.
const _ko = Locale('ko');

final _l10n = lookupAppLocalizations(const Locale('ko'));

const _room = 'room-screen';
const _plainCover = ValueKey('plain-cover');

/// Pumps an [IlchonShell] over the harness's lock session. [reloads] counts the page reloads it asked for.
Future<void> _pumpShell(
  WidgetTester tester,
  SetupHarness h, {
  required bool hasIdentity,
  required List<int> reloads,
  IlchonThemeController? themeController,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final history = FakeHistory();
  final controller = NavController(history: history, activation: FakeActivation(), clock: h.clock)
    ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: hasIdentity);
  addTearDown(h.lock.dispose);
  await tester.pumpWidget(
    IlchonShell(
      locale: _ko,
      flow: h.flow,
      lock: h.lock,
      clock: h.clock,
      controller: controller,
      history: history,
      reloading: reloadWhenVaultCloses(h.lock, () => reloads.add(reloads.length + 1)),
      themeController: themeController,
      screens: ScreenTable(
        root: (context, tab) => const Directionality(textDirection: TextDirection.ltr, child: Text(_room)),
        layers: {LayerKind.setupStart: (context) => StartScreen(dispatch: h.dispatch)},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _keypad = find.byType(IlchonPinPad);

/// Taps [pin] on the unlock keypad; the sixth digit sends it.
Future<void> _type(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.descendant(of: _keypad, matching: find.text(digit)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a locked start shows the unlock screen and no routed screen, and does not reload', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    h.lock.lock();
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: true, reloads: reloads);

    expect(_keypad, findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    expect(find.text(_room), findsNothing);
    expect(reloads, isEmpty);
  });

  testWidgets('the chosen dark appearance draws the unlock screen dark', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    h.lock.lock();
    final theme = IlchonThemeController(IlchonAppearance.dark);
    addTearDown(theme.dispose);
    await _pumpShell(tester, h, hasIdentity: true, reloads: <int>[], themeController: theme);

    expect(IlchonTheme.of(tester.element(_keypad)).colors.brightness, Brightness.dark);
    theme.setAppearance(IlchonAppearance.light);
    await tester.pumpAndSettle();
    expect(IlchonTheme.of(tester.element(_keypad)).colors.brightness, Brightness.light);
  });

  testWidgets('the right PIN returns to the router', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    h.lock.lock();
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: true, reloads: reloads);

    await _type(tester, goodPin);

    expect(h.lock.state, isA<Unlocked>());
    expect(find.text(_room), findsOneWidget);
    expect(_keypad, findsNothing);
    expect(reloads, isEmpty);
  });

  testWidgets('a wrong PIN on the locked start neither reloads nor leaves the unlock screen', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    h.lock.lock();
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: true, reloads: reloads);

    await _type(tester, otherPin);

    expect(find.text(_l10n.lockErrWrongPin), findsOneWidget);
    expect(reloads, isEmpty);
  });

  testWidgets('locking an open vault reloads the page and shows only a blank cover until then', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: true, reloads: reloads);
    expect(find.text(_room), findsOneWidget);

    h.lock.lock();
    await tester.pumpAndSettle();

    expect(reloads, hasLength(1));
    expect(find.byKey(_plainCover), findsOneWidget);
    expect(find.text(_room), findsNothing);
  });

  testWidgets('the page still reloads if the vault relocks on returning to the crash screen', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    h.lock.lock();
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: true, reloads: reloads);

    await _type(tester, goodPin);
    await tester.pumpWidget(
      SingleScreenApp(
        locale: _ko,
        pageKey: 'crash',
        child: CrashScreen(onReload: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(h.lock.state, isA<Unlocked>());
    expect(find.byType(IlchonShell, skipOffstage: false), findsNothing);
    expect(find.text(_l10n.shellCrashTitle), findsOneWidget);
    expect(reloads, isEmpty);

    h.lock.pageEvent(const RelockHide());
    await h.clock.advance(h.lock.lockAfter);
    h.lock.pageEvent(const RelockShow());
    await tester.pumpAndSettle();

    expect(h.lock.state, isA<Locked>());
    expect(reloads, hasLength(1));
  });

  testWidgets('wiping from the unlock screen reloads the page and never leaves a routed screen', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    h.lock.lock();
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: true, reloads: reloads);

    await tester.tap(find.text(_l10n.pinForgotLink));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.lockResetConfirm));
    await tester.pumpAndSettle();

    expect(h.lock.state, isA<NoVault>());
    expect(reloads, hasLength(1));
    expect(find.byKey(_plainCover), findsOneWidget);
    expect(find.text(_room), findsNothing);
  });

  testWidgets('the start after a wipe has no vault and opens the first-run start screen', (tester) async {
    final h = await SetupHarness.open();
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: false, reloads: reloads);

    expect(find.text(_l10n.lockPathNew), findsOneWidget);
    expect(find.text(_room), findsNothing);
    expect(reloads, isEmpty);
  });

  testWidgets('creating the first vault does not reload', (tester) async {
    final h = await SetupHarness.open();
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: false, reloads: reloads);

    await h.lock.create(goodPin, initial: const []);
    await tester.pumpAndSettle();

    expect(reloads, isEmpty);
  });

  testWidgets('a hidden page draws the plain cover over the room and the return removes it', (tester) async {
    final h = await SetupHarness.open();
    await h.lock.create(goodPin, initial: const []);
    final reloads = <int>[];
    await _pumpShell(tester, h, hasIdentity: true, reloads: reloads);
    expect(find.byKey(_plainCover), findsNothing);

    h.lock.pageEvent(const RelockHide());
    await tester.pump();
    expect(find.byKey(_plainCover), findsOneWidget);

    h.lock.pageEvent(const RelockShow());
    await tester.pump();
    expect(find.byKey(_plainCover), findsNothing);
    expect(find.text(_room), findsOneWidget);
    expect(reloads, isEmpty);
  });
}
