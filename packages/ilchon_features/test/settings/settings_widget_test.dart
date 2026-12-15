import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/settings/legal_sheet.dart';
import 'package:ilchon_features/settings/reset_dialog.dart';
import 'package:ilchon_features/settings/settings_tab.dart';
import 'package:ilchon_features/settings/theme_sheet.dart';
import 'package:ilchon_features/settings/words_sheet.dart';
import 'package:provider/provider.dart';

/// Tests read the Korean copy; the test device is en-US by default.
const _ko = Locale('ko');

final _l10n = lookupIlchonLocalizations(const Locale('ko'));

final class _Stream<T> implements ViewStream<T> {
  _Stream(this._value);

  T _value;
  final _controller = StreamController<T>.broadcast(sync: true);

  void set(T value) {
    _value = value;
    _controller.add(value);
  }

  @override
  T get current => _value;

  @override
  Stream<T> get changes => _controller.stream;
}

/// Only what the settings screens read; any other member is a test error.
final class _FakeCore implements IlchonCore {
  final _relockDelay = _Stream(RelockDelay.fiveMinutes);

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) async {
    if (relockFails) return const Err(IlchonFailure.notSaved);
    _relockDelay.set(delay);
    return const Ok(null);
  }

  bool relockFails = false;
  final words = _Stream<List<String>?>(null);
  final relays = _Stream<int>(3);
  final meStream = _Stream<MeView?>(null);
  IlchonFailure? openFailure = IlchonFailure.wrongPin;
  int resetCalls = 0;
  int closeCalls = 0;
  bool resetFails = false;

  @override
  ViewStream<List<String>?> get secretWords => words;

  @override
  ViewStream<int> get openRelays => relays;

  @override
  ViewStream<MeView?> get me => meStream;

  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => _Stream<Map<PeerId, bool>>(const {});

  @override
  Future<Result<void, IlchonFailure>> openSecretView({required String pin}) async {
    final failure = openFailure;
    if (failure != null) return Err(failure);
    words.set([for (var i = 1; i <= 12; i++) 'word$i']);
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> closeSecretView() async {
    closeCalls++;
    words.set(null);
    return const Ok(null);
  }

  @override
  Future<String> supportLog() async => 'log';

  @override
  Future<Result<void, IlchonFailure>> resetAll() async {
    resetCalls++;
    return resetFails ? const Err(IlchonFailure.resetFailed) : const Ok(null);
  }

  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) async => const Ok(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

final class _Delegate extends RouterDelegate<Object> with ChangeNotifier {
  _Delegate(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [ScreenPage<void>(key: const ValueKey('s'), child: child, closeLabel: 'close')],
    onDidRemovePage: (_) {},
  );

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Future<bool> popRoute() async => false;
}

Future<void> _host(
  WidgetTester tester,
  _FakeCore core,
  Widget child, {
  IlchonThemeController? theme,
  BackupFileTransfer? transfer,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = IlchonApp.router(
    locale: _ko,
    routerDelegate: _Delegate(child),
    routeInformationParser: const IlchonRouteParser(),
    localizationsDelegates: IlchonLocalizations.localizationsDelegates,
    supportedLocales: IlchonLocalizations.supportedLocales,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<IlchonCore>.value(value: core),
        if (theme != null) ChangeNotifierProvider<IlchonThemeController>.value(value: theme),
        if (transfer != null) Provider<BackupFileTransfer>.value(value: transfer),
      ],
      child: app,
    ),
  );
  await tester.pumpAndSettle();
}

final class _BackupCore extends _FakeCore implements ContactBackupControl {
  final backupStream = _Stream<BackupStatusView>(
    const BackupStatusView(
      health: BackupHealth.verified,
      verifiedRelays: 3,
      totalRelays: 4,
      checkedAtMs: 1797206400000,
      contactCount: 2,
    ),
  );
  int verifyCalls = 0;
  Result<BackupStatusView, CoreFailure>? verifyOutcome;
  Result<String, CoreFailure> exportOutcome = const Ok('{"v":1,"format":"ilchon-contact-list-backup","event":{}}');
  Result<({int imported}), CoreFailure> importOutcome = const Ok((imported: 2));
  String? lastImported;

  @override
  ViewStream<BackupStatusView> get backupStatus => backupStream;

  @override
  Future<Result<BackupStatusView, CoreFailure>> verifyBackup() async {
    verifyCalls++;
    final next = verifyOutcome ?? Ok(backupStream.current);
    if (next case Ok(value: final view)) backupStream.set(view);
    return next;
  }

  @override
  Future<Result<String, CoreFailure>> exportBackupFile() async => exportOutcome;

  @override
  Future<Result<({int imported}), CoreFailure>> importBackupFile(String fileText) async {
    lastImported = fileText;
    return importOutcome;
  }
}

final class _FakeTransfer implements BackupFileTransfer {
  ({String filename, String contents})? saved;
  bool saveResult = true;
  String? pickedText;

  @override
  Future<bool> saveTextFile(String filename, String contents) async {
    saved = (filename: filename, contents: contents);
    return saveResult;
  }

  @override
  Future<String?> pickTextFile() async => pickedText;
}

/// Taps [pin] on the keypad one digit at a time; the sixth digit sends it.
Future<void> _typePin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.descendant(of: find.byType(IlchonPinPad), matching: find.text(digit)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a wrong PIN shows its message, shakes boxes, and shows no words', (tester) async {
    final core = _FakeCore();
    await _host(tester, core, WordsSheet(dispatch: (_) {}));
    expect(find.byType(EditableText), findsNothing);
    final box = find.byKey(const ValueKey('ilchon-pin-box-0'));
    final before = tester.getTopLeft(box);
    await _typePin(tester, '111111');
    expect(find.text(_l10n.lockErrWrongPin), findsOneWidget);
    expect(tester.widget<IlchonPinPad>(find.byType(IlchonPinPad)).errorEpoch, 1);
    expect(tester.getTopLeft(box), before);
    expect(find.text('word1'), findsNothing);

    core.openFailure = IlchonFailure.pinWait;
    await _typePin(tester, '111111');
    expect(find.text(_l10n.settingsWordsPinWait), findsOneWidget);
    expect(tester.widget<IlchonPinPad>(find.byType(IlchonPinPad)).errorEpoch, 2);
  });

  testWidgets('the right PIN shows 12 numbered words with copy container and leaving closes the view', (tester) async {
    final core = _FakeCore()..openFailure = null;
    final copied = <String>[];
    await _host(
      tester,
      core,
      WordsSheet(
        dispatch: (_) {},
        copy: (text) async {
          copied.add(text);
          return true;
        },
      ),
    );
    await _typePin(tester, '482915');
    expect(find.text('word12'), findsOneWidget);
    expect(find.byType(IlchonPinPad), findsNothing);
    expect(find.text('12'), findsOneWidget);
    expect(find.text(_l10n.settingsWordsSheetWarn), findsOneWidget);
    expect(find.byType(CoconutCopyTextContainer), findsOneWidget);
    await tester.ensureVisible(find.text(_l10n.lockWordsCopy));
    await tester.tap(find.text(_l10n.lockWordsCopy));
    await tester.pumpAndSettle();
    expect(copied.single, List.generate(12, (i) => 'word${i + 1}').join(' '));
    expect(find.text(_l10n.lockWordsCopied), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(core.closeCalls, 1);
  });

  testWidgets('confirm calls resetAll, cancel only closes', (tester) async {
    final core = _FakeCore();
    final events = <NavEvent>[];
    await _host(tester, core, ResetDialog(dispatch: events.add));
    expect(find.text(_l10n.settingsResetBody), findsOneWidget);

    await tester.tap(find.text(_l10n.uiCancel));
    await tester.pumpAndSettle();
    expect(core.resetCalls, 0);
    expect(events, [const Close(LayerKind.confirmDialog)]);

    await tester.tap(find.text(_l10n.settingsResetConfirm));
    await tester.pumpAndSettle();
    expect(core.resetCalls, 1);
  });

  testWidgets('a failed reset says so and stays open', (tester) async {
    final core = _FakeCore()..resetFails = true;
    final events = <NavEvent>[];
    await _host(tester, core, ResetDialog(dispatch: events.add));
    await tester.tap(find.text(_l10n.settingsResetConfirm));
    await tester.pumpAndSettle();
    expect(find.text(keepKoreanWords(_l10n.settingsResetFailedTabs)), findsOneWidget);
    expect(events, isEmpty);
  });

  testWidgets('the settings tab opens the words sheet and the reset dialog', (tester) async {
    final core = _FakeCore();
    final events = <NavEvent>[];
    await _host(tester, core, SettingsTab(dispatch: events.add, copy: (_) async => true));
    expect(find.text(_l10n.shellBanner), findsNothing);
    expect(find.text(_l10n.settingsLimitsTitle), findsNothing);
    await tester.tap(find.text(_l10n.settingsSecretWords));
    await tester.scrollUntilVisible(find.text(_l10n.settingsReset), 300);
    await tester.ensureVisible(find.text(_l10n.settingsReset));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.settingsReset));
    expect(events, [const TapOpen(LayerKind.wordsSheet), const TapOpen(LayerKind.confirmDialog)]);
  });

  testWidgets('the key shows shortened until the person asks to see all of it', (tester) async {
    const npub = 'npub1abcdefghijklmnopqrstuvwxyz0123456789';
    final core = _FakeCore()..meStream.set(const MeView(pubkey: PeerId('aa'), npub: npub));
    await _host(tester, core, SettingsTab(dispatch: (_) {}, copy: (_) async => true));
    await tester.scrollUntilVisible(find.text(_l10n.settingsRevealKey), 200);
    await tester.pumpAndSettle();

    expect(find.text(npub), findsNothing);
    expect(find.text('npub1abcdefg…456789'), findsOneWidget);

    await tester.tap(find.text(_l10n.settingsRevealKey));
    await tester.pumpAndSettle();
    expect(find.text(npub), findsOneWidget);
    expect(find.text(_l10n.settingsHideKey), findsOneWidget);

    await tester.tap(find.text(_l10n.settingsHideKey));
    await tester.pumpAndSettle();
    expect(find.text(npub), findsNothing);
  });

  testWidgets('key group semantics stay a non-button group separate from copy and reveal buttons', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      const npub = 'npub1abcdefghijklmnopqrstuvwxyz0123456789';
      final core = _FakeCore()..meStream.set(const MeView(pubkey: PeerId('aa'), npub: npub));
      await _host(tester, core, SettingsTab(dispatch: (_) {}, copy: (_) async => true));
      await tester.scrollUntilVisible(find.text(_l10n.settingsNpub), 200);
      await tester.pumpAndSettle();

      final keyGroup = find.ancestor(of: find.text(_l10n.settingsNpub), matching: find.byType(IlchonButtonGroup));
      final groupSemantics = tester.getSemantics(keyGroup);
      expect(groupSemantics.flagsCollection.isButton, isFalse);
      expect(groupSemantics.label, contains(_l10n.settingsNpub));
      expect(groupSemantics.label, contains(_l10n.settingsRelayStatusConnected));
      expect(groupSemantics.label, isNot(contains(_l10n.settingsRevealKey)));
      expect(tester.getSemantics(find.bySemanticsLabel(_l10n.settingsRevealKey)).flagsCollection.isButton, isTrue);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('a build without a version shows only the app name', (tester) async {
    final core = _FakeCore();
    await _host(tester, core, SettingsTab(dispatch: (_) {}, copy: (_) async => true));
    await tester.scrollUntilVisible(find.text(_l10n.settingsReset), 300);
    await tester.pumpAndSettle();

    expect(find.text(_l10n.lockAppName), findsWidgets);
    expect(find.textContaining('dev'), findsNothing);
  });

  test('formatAppVersion handles version, buildNumber, commit, unknown, and duplicate commits', () {
    expect(formatAppVersion(version: '0.1.0', commit: 'ba32e4d'), '0.1.0 (ba32e4d)');
    expect(formatAppVersion(version: '0.2.0', buildNumber: '1', commit: 'ba32e4d'), '0.2.0+1 (ba32e4d)');
    expect(formatAppVersion(version: '0.2.0+1', buildNumber: '9', commit: 'ba32e4d'), '0.2.0+1 (ba32e4d)');
    expect(formatAppVersion(version: '0.2.0', buildNumber: '1'), '0.2.0+1');
    expect(formatAppVersion(version: '0.1.0'), '0.1.0');
    expect(formatAppVersion(version: '0.1.0', commit: 'unknown'), '0.1.0');
    expect(formatAppVersion(version: 'dev', commit: 'ba32e4d'), 'ba32e4d');
    expect(formatAppVersion(version: 'dev', buildNumber: '1', commit: ''), isNull);
    expect(formatAppVersion(version: ' ', commit: 'unknown'), isNull);
    expect(formatAppVersion(version: ' 0.1.0 (ba32e4d) ', commit: 'ba32e4d'), '0.1.0 (ba32e4d)');
  });

  testWidgets('a build with a version, build number, and commit shows all in the about card', (tester) async {
    await _host(
      tester,
      _FakeCore(),
      SettingsTab(
        dispatch: (_) {},
        copy: (_) async => true,
        appVersion: '0.2.0',
        appBuildNumber: '1',
        appCommit: 'ba32e4d',
      ),
    );
    await tester.scrollUntilVisible(find.text(_l10n.settingsReset), 300);
    await tester.pumpAndSettle();

    expect(find.text('${_l10n.lockAppName} · ${_l10n.settingsSupportVersion('0.2.0+1 (ba32e4d)')}'), findsOneWidget);
  });

  testWidgets('a build without a known commit shows only the version', (tester) async {
    await _host(
      tester,
      _FakeCore(),
      SettingsTab(dispatch: (_) {}, copy: (_) async => true, appVersion: '0.1.0', appCommit: 'unknown'),
    );
    await tester.scrollUntilVisible(find.text(_l10n.settingsReset), 300);
    await tester.pumpAndSettle();

    expect(find.text('${_l10n.lockAppName} · ${_l10n.settingsSupportVersion('0.1.0')}'), findsOneWidget);
  });

  testWidgets('a build with only a commit shows that commit under about', (tester) async {
    await _host(
      tester,
      _FakeCore(),
      SettingsTab(dispatch: (_) {}, copy: (_) async => true, appVersion: 'dev', appCommit: 'ba32e4d'),
    );
    await tester.scrollUntilVisible(find.text(_l10n.settingsReset), 300);
    await tester.pumpAndSettle();

    expect(find.text('${_l10n.lockAppName} · ${_l10n.settingsSupportVersion('ba32e4d')}'), findsOneWidget);
  });

  testWidgets('app settings has a back button and opens the theme picker', (tester) async {
    final core = _FakeCore();
    final events = <NavEvent>[];
    var backs = 0;
    await _host(tester, core, SettingsTab(dispatch: events.add, copy: (_) async => true, onBack: () => backs++));
    expect(find.text(_l10n.settingsAppTitle), findsOneWidget);
    expect(find.text(_l10n.settingsThemeLight), findsOneWidget);

    await tester.tap(find.byTooltip(_l10n.lockBack));
    expect(backs, 1);
    await tester.tap(find.text(_l10n.settingsTheme));
    expect(events, [const TapOpen(LayerKind.themeSheet)]);
  });

  testWidgets('app settings names the chosen dark theme', (tester) async {
    final theme = IlchonThemeController(IlchonAppearance.dark);
    addTearDown(theme.dispose);
    await _host(
      tester,
      _FakeCore(),
      SettingsTab(dispatch: (_) {}, copy: (_) async => true),
      theme: theme,
    );
    expect(find.text(_l10n.settingsThemeDark), findsOneWidget);
  });

  testWidgets('the theme picker saves the dark choice and closes', (tester) async {
    final saved = <IlchonAppearance>[];
    final theme = IlchonThemeController(IlchonAppearance.light, saved.add);
    addTearDown(theme.dispose);
    final events = <NavEvent>[];
    await _host(tester, _FakeCore(), ThemeSheet(dispatch: events.add), theme: theme);
    expect(find.text(_l10n.settingsThemeTitle), findsOneWidget);

    await tester.tap(find.text(_l10n.settingsThemeDark));
    await tester.pumpAndSettle();
    expect(theme.appearance, IlchonAppearance.dark);
    expect(saved, [IlchonAppearance.dark]);
    expect(events, [const Close(LayerKind.themeSheet)]);
  });

  testWidgets('auto-lock shows the saved time and saves a new choice', (tester) async {
    final core = _FakeCore();
    await _host(tester, core, SettingsTab(dispatch: (_) {}, copy: (_) async => true));
    final fifteen = find.bySemanticsLabel(_l10n.settingsRelockMin(15));
    await tester.scrollUntilVisible(fifteen, 300);

    expect(tester.getSemantics(find.bySemanticsLabel(_l10n.settingsRelockMin(5))), isSemantics(isSelected: true));
    await tester.tap(fifteen);
    await tester.pumpAndSettle();

    expect(core.watchRelockDelay().current, RelockDelay.fifteenMinutes);
    expect(tester.getSemantics(fifteen), isSemantics(isSelected: true));
  });

  testWidgets('a failed auto-lock save keeps the old time and says so', (tester) async {
    final core = _FakeCore()..relockFails = true;
    await _host(tester, core, SettingsTab(dispatch: (_) {}, copy: (_) async => true));
    final thirty = find.text(_l10n.settingsRelockMin(30));
    await tester.scrollUntilVisible(thirty, 300);
    await tester.tap(thirty);
    await tester.pump();

    expect(core.watchRelockDelay().current, RelockDelay.fiveMinutes);
    expect(find.text(_l10n.settingsRelockSaveFailed), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('the two new start failures show their own text', (tester) async {
    await tester.pumpWidget(const StartFailedApp(locale: _ko, failure: StartFailure.storeNewer));
    await tester.pumpAndSettle();
    expect(find.textContaining(_l10n.shellStoreNewerTitle), findsOneWidget);
    await tester.pumpWidget(const StartFailedApp(locale: _ko, failure: StartFailure.replaced));
    await tester.pumpAndSettle();
    expect(find.textContaining(_l10n.shellReplacedTitle), findsOneWidget);
  });

  testWidgets('settings opens the legal notice sheet and closing it emits Close', (tester) async {
    final events = <NavEvent>[];
    await _host(tester, _FakeCore(), SettingsTab(dispatch: events.add, copy: (_) async => true));
    await tester.scrollUntilVisible(find.text(_l10n.settingsLegalRow), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.settingsLegalRow));
    expect(events, [const TapOpen(LayerKind.legalSheet)]);

    final sheetEvents = <NavEvent>[];
    await _host(tester, _FakeCore(), LegalNoticeSheet(dispatch: sheetEvents.add));
    expect(find.text(_l10n.settingsLegalTitle), findsOneWidget);
    expect(find.text(_l10n.settingsLegalDraftNote), findsOneWidget);
    expect(find.text(_l10n.settingsLegalTermsHeading), findsOneWidget);
    expect(find.text(_l10n.settingsLegalPrivacyHeading), findsOneWidget);

    await tester.scrollUntilVisible(find.text(_l10n.uiClose), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.uiClose));
    expect(sheetEvents, [const Close(LayerKind.legalSheet)]);
  });

  testWidgets('settings omits lock-now while keeping secret words and auto-lock', (tester) async {
    await _host(tester, _FakeCore(), SettingsTab(dispatch: (_) {}, copy: (_) async => true));
    expect(find.text(_l10n.settingsSecretWords), findsOneWidget);
    expect(find.text(_l10n.settingsRelockTitle), findsOneWidget);
    expect(find.text(_l10n.settingsLockNow), findsNothing);
  });

  testWidgets('backup card shows relay verification status and supports check, save and import', (tester) async {
    final core = _BackupCore();
    final transfer = _FakeTransfer()..pickedText = '{"v":1,"format":"ilchon-contact-list-backup","event":{"id":"1"}}';
    await _host(
      tester,
      core,
      SettingsTab(dispatch: (_) {}, copy: (_) async => true),
      transfer: transfer,
    );

    await tester.scrollUntilVisible(find.text(_l10n.settingsBackupVerifyNow), 300);
    await tester.pumpAndSettle();

    expect(find.text(_l10n.settingsBackupTitle), findsOneWidget);
    expect(find.text(_l10n.settingsBackupVerifiedTitle), findsOneWidget);
    expect(find.text(keepKoreanWords(_l10n.settingsBackupRelayCount(4, 3))), findsOneWidget);

    core.verifyOutcome = const Ok(
      BackupStatusView(
        health: BackupHealth.partial,
        verifiedRelays: 1,
        totalRelays: 4,
        checkedAtMs: 1797206400000,
        contactCount: 2,
      ),
    );
    await tester.tap(find.text(_l10n.settingsBackupVerifyNow));
    await tester.pumpAndSettle();
    expect(core.verifyCalls, 1);
    expect(find.text(_l10n.settingsBackupPartialTitle), findsOneWidget);
    expect(find.text(keepKoreanWords(_l10n.settingsBackupRelayCount(4, 1))), findsOneWidget);
    expect(find.text(_l10n.settingsBackupRelayCount(4, 1)), findsOneWidget);

    await tester.scrollUntilVisible(find.text(_l10n.settingsBackupExportFile), 300);
    await tester.tap(find.text(_l10n.settingsBackupExportFile));
    await tester.pumpAndSettle();
    expect(transfer.saved?.filename, startsWith('ilchon-backup-'));
    expect(transfer.saved?.contents, contains('ilchon-contact-list-backup'));
    expect(find.text(_l10n.settingsBackupExported), findsOneWidget);

    await tester.scrollUntilVisible(find.text(_l10n.settingsBackupImportFile), 300);
    await tester.tap(find.text(_l10n.settingsBackupImportFile));
    await tester.pumpAndSettle();
    expect(core.lastImported, transfer.pickedText);
    expect(find.text(_l10n.settingsBackupImported(2)), findsOneWidget);

    core.importOutcome = const Err(CoreFailure.corrupt);
    await tester.tap(find.text(_l10n.settingsBackupImportFile));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.settingsBackupImportInvalid), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
