import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

import '../setup/setup_harness.dart';
import 'nav_harness.dart';

/// Tests read the Korean copy; the test device is en-US by default.
const _ko = Locale('ko');

final _l10n = lookupIlchonLocalizations(const Locale('ko'));

/// A router delegate that shows one page in a Navigator without the page-only observer, the way the
/// lock cover sits above the router's own Navigator.
final class _CoverDelegate extends RouterDelegate<Object> with ChangeNotifier {
  _CoverDelegate(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [ScreenPage<void>(key: const ValueKey('cover'), child: child, closeLabel: 'close')],
    onDidRemovePage: (_) {},
  );

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Future<bool> popRoute() async => false;
}

final class _DelayedVault implements ProfileVault {
  _DelayedVault(this.inner);

  final ProfileVault inner;
  final resume = Completer<void>();

  @override
  Future<VaultStatus?> status() => inner.status();

  @override
  Future<VaultSession> create(String pin, {required List<KvOp> initial}) async {
    await resume.future;
    return inner.create(pin, initial: initial);
  }

  @override
  Future<VaultSession> unlock(String pin) async {
    await resume.future;
    return inner.unlock(pin);
  }

  @override
  Future<void> wipe() => inner.wipe();
}

/// Hosts one first-run screen in IlchonApp, with the flow, lock session and clock provided.
/// [cover] puts it outside the router's Navigator, which refuses imperative routes such as dialogs.
Future<void> _host(
  WidgetTester tester,
  SetupHarness h,
  Widget Function(NavDispatch dispatch) screen, {
  bool cover = false,
  _DelayedVault? vault,
  BackupSearch? backupSearch,
  BackupFileTransfer? transfer,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final lock = vault == null
      ? h.lock
      : await LockSession.open(
          vault: vault,
          clock: h.clock,
          page: () => (hidden: false, focused: true, blurCovers: false),
        );
  final flow = backupSearch != null
      ? SetupFlow(
          entropy: SeededEntropy('setup'),
          derivation: h.derivation,
          lock: lock,
          clock: h.clock,
          backupSearch: backupSearch,
        )
      : (vault == null || cover
            ? h.flow
            : (SetupFlow(entropy: SeededEntropy('setup'), derivation: h.derivation, lock: lock, clock: h.clock)
                ..draftNewWords()));
  final history = FakeHistory();
  final controller = NavController(history: history, activation: FakeActivation(), clock: h.clock)
    ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);
  final RouterDelegate<Object> delegate = cover
      ? _CoverDelegate(screen(h.dispatch))
      : IlchonRouterDelegate(
          controller: controller,
          history: history,
          screens: ScreenTable(root: (context, tab) => screen(h.dispatch)),
        );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<SetupFlow>.value(value: flow),
        Provider<LockSession>.value(value: lock),
        Provider<Clock>.value(value: h.clock),
        if (transfer != null) Provider<BackupFileTransfer>.value(value: transfer),
      ],
      child: IlchonApp.router(
        locale: _ko,
        routerDelegate: delegate,
        routeInformationParser: const IlchonRouteParser(),
        routeInformationProvider: history,
        localizationsDelegates: IlchonLocalizations.localizationsDelegates,
        supportedLocales: IlchonLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, int field, String text) async {
  await tester.enterText(find.byType(EditableText).at(field), text);
  await tester.pumpAndSettle();
}

String _typed(WidgetTester tester, int field) =>
    tester.widget<EditableText>(find.byType(EditableText).at(field)).controller.text;

Future<void> _enterPin(WidgetTester tester, String pin) async {
  final pad = find.byType(IlchonPinPad);
  for (final digit in pin.split('')) {
    final key = find.descendant(of: pad, matching: find.text(digit));
    await tester.ensureVisible(key);
    await tester.tap(key);
    await tester.pump();
  }
}

void _expectBoxes(WidgetTester tester, {required bool filled}) {
  final pad = tester.widget<IlchonPinPad>(find.byType(IlchonPinPad));
  expect(pad.pin, isEmpty);
  expect(pad.busy, filled);
  for (var index = 0; index < 6; index++) {
    final box = find.byKey(ValueKey('ilchon-pin-box-$index'));
    expect(box, findsOneWidget);
    expect(find.descendant(of: box, matching: find.byType(DecoratedBox)), filled ? findsOneWidget : findsNothing);
  }
  expect(find.byType(IlchonSpinner), filled ? findsOneWidget : findsNothing);
}

void main() {
  group('start and words', () {
    testWidgets('the two paths open the words and restore screens', (tester) async {
      final h = await SetupHarness.open();
      await _host(tester, h, (d) => StartScreen(dispatch: d));

      await _tapText(tester, _l10n.lockPathNew);
      await _tapText(tester, _l10n.lockPathRestore);

      expect(h.events, [const TapOpen(LayerKind.setupWords), const TapOpen(LayerKind.setupRestore)]);
    });

    testWidgets('next stays off until the tick, then goes on', (tester) async {
      final h = await SetupHarness.open();
      await _host(tester, h, (d) => SetupWordsScreen(dispatch: d, copy: (_) async => true));
      for (final word in h.flow.draftNewWords()) {
        expect(find.text(word), findsWidgets);
      }

      await _tapText(tester, _l10n.lockNext);
      expect(h.events, isEmpty);

      await _tapText(tester, _l10n.lockWordsSaved);
      await _tapText(tester, _l10n.lockNext);
      expect(h.events, [const TapOpen(LayerKind.setupLock)]);
    });
  });

  group('restore', () {
    testWidgets('an unlisted word, a short list and a bad checksum are each refused', (tester) async {
      final h = await SetupHarness.open();
      await _host(tester, h, (d) => SetupRestoreScreen(dispatch: d));

      await _type(tester, 0, 'zzzzzz abandon');
      expect(find.text(_l10n.lockRestoreNotInList('1')), findsOneWidget);

      await _type(tester, 0, 'abandon abandon');
      await _tapText(tester, _l10n.lockNext);
      expect(find.text(_l10n.lockRestoreCount(2)), findsOneWidget);

      await _type(tester, 0, List.filled(12, 'abandon').join(' '));
      await _tapText(tester, _l10n.lockNext);
      expect(find.text(_l10n.lockErrMnemonic), findsOneWidget);
      expect(h.flow.hasWords, isFalse);
      expect(h.events, isEmpty);
    });

    testWidgets('right words are adopted, the field is cleared and the lock screen is next', (tester) async {
      final h = await SetupHarness.open();
      await _host(tester, h, (d) => SetupRestoreScreen(dispatch: d));

      await _type(tester, 0, restoreWords());
      await _tapText(tester, _l10n.lockNext);

      expect(h.flow.hasWords, isTrue);
      expect(h.events, [const TapOpen(LayerKind.setupLock)]);
      expect(_typed(tester, 0), isEmpty);
    });

    testWidgets('unreachable relay search offers backup file restore and proceeds on valid file', (tester) async {
      final h = await SetupHarness.open();
      final search = _RestoreFileSearch();
      final transfer = _RestoreFileTransfer('{"v":1,"format":"ilchon-contact-list-backup"}');
      await _host(
        tester,
        h,
        (d) => SetupRestoreScreen(dispatch: d),
        backupSearch: search,
        transfer: transfer,
      );

      await _type(tester, 0, restoreWords());
      await _tapText(tester, _l10n.lockNext);
      expect(find.text(_l10n.setupRestoreNetworkTitle), findsOneWidget);
      expect(find.text(_l10n.setupRestoreFromFile), findsOneWidget);

      await _tapText(tester, _l10n.setupRestoreFromFile);
      expect(search.lastFile, '{"v":1,"format":"ilchon-contact-list-backup"}');
      expect(find.text(_l10n.setupRestoreFoundTitle), findsOneWidget);
      await _tapText(tester, _l10n.setupRestoreContinue);
      expect(h.events, [const TapOpen(LayerKind.setupLock)]);
    });
  });

  group('lock', () {
    Future<SetupHarness> openLock(WidgetTester tester) async {
      final h = await SetupHarness.open();
      h.flow.draftNewWords();
      await _host(tester, h, (d) => SetupLockScreen(dispatch: d));
      return h;
    }

    for (final success in [true, false]) {
      testWidgets('pending setup keeps confirmation filled until completion (success=$success)', (tester) async {
        final h = await SetupHarness.open();
        final vault = _DelayedVault(h.vault);
        if (!success) h.vault.failNext(VaultFailure.identityExists);
        await _host(tester, h, (d) => SetupLockScreen(dispatch: d), vault: vault);
        await _enterPin(tester, goodPin);
        await _enterPin(tester, goodPin);

        expect(h.events, isEmpty);
        expect(find.text(_l10n.pinSetupStep1Title), findsNothing);
        expect(find.text(_l10n.pinSetupStep2Title), findsOneWidget);
        expect(find.text(_l10n.pinStepProgress(2)), findsOneWidget);
        expect(find.byTooltip(_l10n.lockBack), findsNothing);
        expect(find.text(_l10n.pinSetupSaving), findsOneWidget);
        _expectBoxes(tester, filled: true);

        vault.resume.complete();
        await tester.pump();
        await tester.pump(IlchonMotion.durationBase);
        _expectBoxes(tester, filled: success);
        expect(find.text(_l10n.pinSetupStep1Title), success ? findsNothing : findsOneWidget);
        if (success) {
          expect(h.events, [const SetupDone()]);
        } else {
          expect(find.text(_l10n.lockErrIdentityExists), findsOneWidget);
        }
      });
    }

    testWidgets('PIN mismatch returns to the first step with an empty keypad', (tester) async {
      final h = await openLock(tester);

      expect(find.text(_l10n.pinStepProgress(1)), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);

      await _enterPin(tester, goodPin);
      expect(find.text(_l10n.pinStepProgress(2)), findsOneWidget);
      expect(find.text(_l10n.pinSetupStep2Title), findsOneWidget);

      await _enterPin(tester, otherPin);
      expect(find.text(_l10n.lockErrPinMismatch), findsOneWidget);
      expect(find.text(_l10n.pinStepProgress(1)), findsOneWidget);
      expect(tester.widget<IlchonPinPad>(find.byType(IlchonPinPad)).pin, isEmpty);
      expect(h.flow.hasWords, isTrue);
      expect(h.events, isEmpty);
    });

    testWidgets('a weak PIN is refused on the first step', (tester) async {
      final h = await openLock(tester);

      await _enterPin(tester, '111111');

      expect(find.text(_l10n.lockErrWeakPin), findsOneWidget);
      expect(find.text(_l10n.pinStepProgress(1)), findsOneWidget);
      expect(tester.widget<IlchonPinPad>(find.byType(IlchonPinPad)).pin, isEmpty);
      expect(h.events, isEmpty);
    });

    testWidgets('back from confirmation restarts PIN entry and keeps the words', (tester) async {
      final h = await openLock(tester);
      await _enterPin(tester, goodPin);
      await _enterPin(tester, otherPin.substring(0, 3));
      await tester.tap(find.byTooltip(_l10n.lockBack));
      await tester.pumpAndSettle();

      expect(find.text(_l10n.pinStepProgress(1)), findsOneWidget);
      expect(tester.widget<IlchonPinPad>(find.byType(IlchonPinPad)).pin, isEmpty);
      expect(h.flow.hasWords, isTrue);
      expect(h.events, isEmpty);
    });

    testWidgets('back on the first step asks before it drops the words', (tester) async {
      final h = await openLock(tester);

      await tester.tap(find.byTooltip(_l10n.lockBack));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.setupLeaveDiscardTitle), findsOneWidget);
      expect(find.text(_l10n.setupLeaveDiscardWordsBody), findsOneWidget);

      await tester.tap(find.descendant(of: find.byType(CoconutPopup), matching: find.text(_l10n.uiCancel)));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.setupLeaveDiscardTitle), findsNothing);
      expect(h.flow.hasWords, isTrue);
      expect(h.events, isEmpty);

      await tester.tap(find.byTooltip(_l10n.lockBack));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(CoconutPopup), matching: find.text(_l10n.uiBack)));
      await tester.pumpAndSettle();
      expect(h.flow.hasWords, isFalse);
      expect(h.events, [const Close(LayerKind.setupLock)]);
    });

    testWidgets('matching PINs make the vault, forget the words and send SetupDone', (tester) async {
      final h = await openLock(tester);

      await _enterPin(tester, goodPin);
      await _enterPin(tester, goodPin);

      expect(h.flow.hasWords, isFalse);
      expect(h.lock.state, isA<Unlocked>());
      expect(h.events, [const SetupDone()]);
    });
  });

  group('unlock', () {
    Future<SetupHarness> openUnlock(WidgetTester tester) async {
      final h = await SetupHarness.open();
      await h.lock.create(goodPin, initial: const []);
      h.lock.lock();
      await _host(tester, h, (_) => const UnlockScreen(), cover: true);
      return h;
    }

    for (final success in [true, false]) {
      testWidgets('pending unlock keeps all boxes filled until completion (success=$success)', (tester) async {
        final h = await SetupHarness.open();
        await h.lock.create(goodPin, initial: const []);
        h.lock.lock();
        final vault = _DelayedVault(h.vault);
        await _host(tester, h, (_) => const UnlockScreen(), cover: true, vault: vault);
        await _enterPin(tester, success ? goodPin : otherPin);
        expect(find.text(_l10n.pinUnlockChecking), findsOneWidget);
        _expectBoxes(tester, filled: true);
        expect(tester.widget<IlchonButton>(find.widgetWithText(IlchonButton, _l10n.pinForgotLink)).onPressed, isNull);

        vault.resume.complete();
        await tester.pump();
        await tester.pump(IlchonMotion.durationBase);
        _expectBoxes(tester, filled: success);
        expect(find.text(_l10n.lockErrWrongPin), success ? findsNothing : findsOneWidget);
      });
    }

    testWidgets('a wrong PIN shows the notice and the right one opens the vault', (tester) async {
      final h = await openUnlock(tester);

      expect(find.byType(EditableText), findsNothing);
      await _enterPin(tester, otherPin);
      expect(find.text(_l10n.lockErrWrongPin), findsOneWidget);

      await _enterPin(tester, goodPin);
      expect(h.lock.state, isA<Unlocked>());
    });

    testWidgets('five wrong PINs show the countdown and block tries until it ends', (tester) async {
      final h = await openUnlock(tester);
      for (var i = 0; i < 5; i++) {
        await _enterPin(tester, otherPin);
      }
      expect(find.text(_l10n.lockErrPinWait('0:30')), findsOneWidget);
      final seen = h.vault.pinsSeen.length;

      await _enterPin(tester, goodPin);
      expect(h.vault.pinsSeen, hasLength(seen));

      await h.clock.advance(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.lockErrPinWait('0:20')), findsOneWidget);

      await h.clock.advance(const Duration(seconds: 20));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.lockErrPinWait('0:00')), findsNothing);
      expect(find.text(_l10n.lockErrPinWait('0:20')), findsNothing);
      await _enterPin(tester, goodPin);
      expect(h.lock.state, isA<Unlocked>());
    });

    testWidgets('erase everything wipes the device, a failed wipe shows the notice', (tester) async {
      final h = await openUnlock(tester);

      h.vault.failNext(VaultFailure.resetFailed);
      await _tapText(tester, _l10n.pinForgotLink);
      await _tapText(tester, _l10n.lockResetConfirm);
      expect(find.text(_l10n.lockResetFailed), findsOneWidget);
      expect(h.lock.state, isA<Locked>());

      await _tapText(tester, _l10n.pinForgotLink);
      await _tapText(tester, _l10n.lockResetConfirm);
      expect(h.lock.state, isA<NoVault>());
    });
  });
}

final class _RestoreFileSearch implements BackupSearch, BackupFileSearch {
  String? lastFile;

  @override
  Future<BackupOutcome> search(String words) async => BackupOutcome.unreachable;

  @override
  Future<BackupOutcome> searchBackupFile(String words, String fileText) async {
    lastFile = fileText;
    return BackupOutcome.found;
  }
}

final class _RestoreFileTransfer implements BackupFileTransfer {
  _RestoreFileTransfer(this.text);

  final String text;

  @override
  Future<String?> pickTextFile() async => text;

  @override
  Future<bool> saveTextFile(String filename, String contents) async => true;
}
