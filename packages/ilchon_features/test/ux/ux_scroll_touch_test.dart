import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/app/root_tabs.dart';
import 'package:ilchon_features/board/board_tab.dart';
import 'package:ilchon_features/board/offer_sheet.dart';
import 'package:ilchon_features/chats/chats_tab.dart';
import 'package:ilchon_features/connect/connect_screen.dart';
import 'package:ilchon_features/connect/qr_view.dart';
import 'package:ilchon_features/contacts/contacts_tab.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/room/room_screen.dart';
import 'package:ilchon_features/settings/settings_tab.dart';
import 'package:ilchon_features/settings/words_sheet.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

import '../setup/setup_harness.dart';

final _l10n = lookupIlchonLocalizations(const Locale('ko'));
const _now = Instant(1797225600000);
const _alice = PeerId('aa');
const _bob = PeerId('bb');
const _npub = 'npub1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqsqx2k30';
const _bitcoinLink = 'bitcoin:bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4?amount=0.005';

const List<Size> _viewports = [Size(320, 568), Size(390, 844), Size(412, 915)];

final class _Stream<T> implements ViewStream<T> {
  _Stream(this._value);

  T _value;
  final _ctl = StreamController<T>.broadcast(sync: true);

  void set(T value) {
    _value = value;
    _ctl.add(value);
  }

  @override
  T get current => _value;

  @override
  Stream<T> get changes => _ctl.stream;
}

final class _UxFakeCore implements IlchonCore, ContactBackupControl {
  final _relockDelay = _Stream(RelockDelay.fiveMinutes);
  final openRelaysStream = _Stream<int>(0);
  final contactsStream = _Stream<List<ContactView>>([
    ContactView(peer: _alice, name: '민수 일촌', since: const Instant(1790000000000)),
    ContactView(peer: _bob, name: '영희 일촌', since: const Instant(1790100000000), restored: true),
  ]);
  final myOfferStream = _Stream<MyOfferView?>(
    MyOfferView(
      offer: OfferNotice(
        id: 'mine-1',
        n: 1,
        side: Side.buy,
        currency: Currency.krw,
        amount: Money.fromMinor(500000)!,
        feePct: 1.5,
        methods: const {PayMethod.lightning, PayMethod.onchain},
        createdAt: _now,
      ),
      postedAt: _now,
    ),
  );
  final contactOffersStream = _Stream<List<ContactOfferView>>([
    ContactOfferView(
      peer: _alice,
      offer: OfferNotice(
        id: 'peer-1',
        n: 1,
        side: Side.sell,
        currency: Currency.krw,
        amount: Money.fromMinor(500000)!,
        feePct: 1.0,
        methods: const {PayMethod.lightning},
        createdAt: _now,
      ),
      receivedAt: _now,
    ),
  ]);
  final audienceStream = _Stream<Map<PeerId, bool>>({_alice: true, _bob: true});
  final offerSendStream = _Stream<OfferSendState>(const OfferSent());
  final connectStream = _Stream<ConnectView>(
    ConnectShowing(payload: 'ilchon:ux-test-payload', expiresAt: Instant(_now.epochMs + 30000)),
  );
  final secretWordsStream = _Stream<List<String>?>(null);
  final meStream = _Stream<MeView?>(const MeView(pubkey: _alice, npub: _npub));
  final backupStream = _Stream<BackupStatusView>(
    const BackupStatusView(
      health: BackupHealth.verified,
      verifiedRelays: 3,
      totalRelays: 4,
      checkedAtMs: 1797206400000,
      contactCount: 2,
    ),
  );
  late final _roomStream = _Stream<TradeView?>(
    TradeView(
      peer: ContactView(peer: _alice, name: '민수 일촌', since: const Instant(1790000000000)),
      entries: [
        ChatLine(id: 'c2', mine: true, at: _now, text: '확인 후 송금하겠습니다.', delivery: Delivery.sent),
        ChatLine(id: 'c1', mine: false, at: _now, text: _bitcoinLink, delivery: Delivery.sent),
      ],
      theirOffer: contactOffersStream.current.single.offer,
      myOffer: myOfferStream.current?.offer,
      basis: (offer: contactOffersStream.current.single.offer, mySide: Side.sell, paymentAvailable: true),
      paymentCard: const (lineId: 'c1', part: 0),
    ),
  );

  int startConnectCalls = 0;
  final List<(String, ScanVia)> submittedScans = [];

  @override
  ViewStream<int> get openRelays => openRelaysStream;

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) async {
    _relockDelay.set(delay);
    return const Ok(null);
  }

  @override
  ViewStream<List<ContactView>> get contacts => contactsStream;

  @override
  ViewStream<MyOfferView?> get myOffer => myOfferStream;

  @override
  ViewStream<List<ContactOfferView>> get contactOffers => contactOffersStream;

  @override
  ViewStream<Map<PeerId, bool>> get audience => audienceStream;

  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => audienceStream;

  @override
  ViewStream<OfferSendState> get offerSendState => offerSendStream;

  @override
  ViewStream<ConnectView> get connect => connectStream;

  @override
  ViewStream<TradeView?> tradeView(PeerId peer) => _roomStream;

  @override
  ViewStream<List<String>?> get secretWords => secretWordsStream;

  @override
  ViewStream<MeView?> get me => meStream;

  @override
  ViewStream<BackupStatusView> get backupStatus => backupStream;

  @override
  Future<Result<void, IlchonFailure>> startConnect() async {
    startConnectCalls++;
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> cancelConnect() async => const Ok(null);

  @override
  Future<Result<void, IlchonFailure>> include(PeerId peer) async => const Ok(null);

  @override
  Future<Result<void, IlchonFailure>> exclude(PeerId peer) async => const Ok(null);

  @override
  Future<Result<void, IlchonFailure>> postOffer(OfferInput input) async => const Ok(null);

  @override
  Future<Result<void, IlchonFailure>> withdrawOffer() async => const Ok(null);

  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) async => const Ok(null);

  @override
  Future<Result<void, IlchonFailure>> submitScan(String text, {ScanVia via = ScanVia.camera}) async {
    submittedScans.add((text, via));
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> openSecretView({required String pin}) async {
    if (pin != '482915') return const Err(IlchonFailure.wrongPin);
    secretWordsStream.set([for (var i = 1; i <= 12; i++) 'word$i']);
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> closeSecretView() async {
    secretWordsStream.set(null);
    return const Ok(null);
  }

  @override
  Future<Result<BackupStatusView, CoreFailure>> verifyBackup() async => Ok(backupStream.current);

  @override
  Future<Result<String, CoreFailure>> exportBackupFile() async =>
      const Ok('{"v":1,"format":"ilchon-contact-list-backup","event":{}}');

  @override
  Future<Result<({int imported}), CoreFailure>> importBackupFile(String fileText) async => const Ok((imported: 2));

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

final class _FakeTransfer implements BackupFileTransfer {
  @override
  Future<bool> saveTextFile(String filename, String contents) async => true;

  @override
  Future<String?> pickTextFile() async => null;
}

final class _CameraAttempt {
  _CameraAttempt(this.onScan);

  final ValueChanged<String> onScan;
  final started = Completer<QrCameraStart>();
}

final class _FakeCamera implements QrCamera {
  final attempts = <_CameraAttempt>[];
  late VoidCallback attachPreview;

  @override
  Widget preview(VoidCallback onReady) {
    attachPreview = onReady;
    return const SizedBox.expand();
  }

  @override
  Future<QrCameraStart> start(ValueChanged<String> onScan) {
    final attempt = _CameraAttempt(onScan);
    attempts.add(attempt);
    return attempt.started.future;
  }

  @override
  void stop() {}
}

final class _Delegate extends RouterDelegate<Object> with ChangeNotifier {
  _Delegate(this.child, this.textScaler);

  final Widget child;
  final TextScaler textScaler;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: textScaler),
    child: Navigator(
      pages: [ScreenPage<void>(key: ObjectKey(child), child: child, closeLabel: 'close')],
      onDidRemovePage: (_) {},
    ),
  );

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Future<bool> popRoute() async => false;
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required Size size,
  required TextScaler textScaler,
  required Brightness brightness,
  required Widget child,
  _UxFakeCore? core,
  SetupHarness? setup,
  PeerFocus? focus,
  QrEncode? qrEncode,
  BackupFileTransfer? transfer,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();

  final themeController = IlchonThemeController(
    brightness == Brightness.dark ? IlchonAppearance.dark : IlchonAppearance.light,
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    themeController.dispose();
  });

  final resolvedCore = core ?? _UxFakeCore();
  final resolvedFocus = focus ?? (PeerFocus()..choose(_alice));

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<IlchonCore>.value(value: resolvedCore),
        Provider<Clock>.value(value: setup?.clock ?? VirtualClock(_now)),
        Provider<RoomDrafts>(create: (_) => RoomDrafts()),
        Provider<ReferenceRates>.value(value: const ReferenceRates({Currency.krw: 130000000, Currency.usd: 95000})),
        ChangeNotifierProvider<PeerFocus>.value(value: resolvedFocus),
        ChangeNotifierProvider<IlchonThemeController>.value(value: themeController),
        if (setup != null) ...[
          Provider<SetupFlow>.value(value: setup.flow),
          Provider<LockSession>.value(value: setup.lock),
        ],
        if (qrEncode != null) Provider<QrEncode>.value(value: qrEncode),
        if (transfer != null) Provider<BackupFileTransfer>.value(value: transfer),
      ],
      child: IlchonApp.router(
        locale: const Locale('ko'),
        routerDelegate: _Delegate(child, textScaler),
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: IlchonLocalizations.localizationsDelegates,
        supportedLocales: IlchonLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: 'size=$size scale=$textScaler brightness=$brightness');
}

void _expectMinTouchTargets(WidgetTester tester, Finder finder, {double minSize = 44.0}) {
  final elements = finder.evaluate().toList();
  expect(elements, isNotEmpty, reason: 'Expected at least one match for $finder');
  for (final element in elements) {
    final box = element.renderObject as RenderBox?;
    if (box == null || !box.hasSize) continue;
    expect(box.size.height, greaterThanOrEqualTo(minSize), reason: '${element.widget} height ${box.size.height}');
    expect(box.size.width, greaterThanOrEqualTo(minSize), reason: '${element.widget} width ${box.size.width}');
  }
}

void main() {
  group('Responsive overflow and touch-target matrix', () {
    for (final viewport in _viewports) {
      for (final scale in [1.0, 2.0]) {
        for (final brightness in Brightness.values) {
          testWidgets('SetupStart & SetupWords fit without overflow ($viewport, ${scale}x, $brightness)', (
            tester,
          ) async {
            final setup = await SetupHarness.open();
            await _pumpApp(
              tester,
              size: viewport,
              textScaler: TextScaler.linear(scale),
              brightness: brightness,
              setup: setup,
              child: StartScreen(dispatch: setup.dispatch),
            );
            await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -180));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            setup.flow.draftNewWords();
            await _pumpApp(
              tester,
              size: viewport,
              textScaler: TextScaler.linear(scale),
              brightness: brightness,
              setup: setup,
              child: SetupWordsScreen(dispatch: setup.dispatch),
            );
            _expectMinTouchTargets(tester, find.byType(IlchonButton));
            _expectMinTouchTargets(tester, find.byType(CoconutCopyTextContainer));
            await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -320));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          });

          testWidgets(
            'RootTabs header badge and Board/Contacts/Settings stay overflow-free ($viewport, ${scale}x, $brightness)',
            (tester) async {
              final core = _UxFakeCore();
              for (final (tab, body) in [
                (NavTab.board, BoardTab(dispatch: (_) {})),
                (NavTab.contacts, ContactsTab(dispatch: (_) {})),
                (NavTab.chats, ChatsTab(dispatch: (_) {})),
                (
                  NavTab.settings,
                  SettingsTab(
                    dispatch: (_) {},
                    appVersion: '0.2.0',
                    appBuildNumber: '1',
                    appCommit: 'deadbee',
                    copy: (_) async => true,
                  ),
                ),
              ]) {
                await _pumpApp(
                  tester,
                  size: viewport,
                  textScaler: TextScaler.linear(scale),
                  brightness: brightness,
                  core: core,
                  transfer: _FakeTransfer(),
                  child: RootTabs(tab: tab, dispatch: (_) {}, child: body),
                );
                if (tab == NavTab.settings) {
                  _expectMinTouchTargets(tester, find.byType(IlchonSegmentedControl<RelockDelay>));
                } else {
                  expect(tester.getSize(find.byType(IlchonTabBar)).height, greaterThanOrEqualTo(IlchonSize.bottomNav));
                  if (tab != NavTab.chats) _expectMinTouchTargets(tester, find.byType(IlchonButton));
                }
                await tester.drag(find.byType(ListView).first, const Offset(0, -320));
                await tester.pumpAndSettle();
                if (tab == NavTab.settings) {
                  await tester.scrollUntilVisible(
                    find.text(_l10n.settingsBackupVerifyNow),
                    220,
                    scrollable: find.byType(Scrollable).first,
                  );
                  await tester.pumpAndSettle();
                  _expectMinTouchTargets(tester, find.byType(IlchonButton));
                }
                expect(tester.takeException(), isNull);
              }
            },
          );
        }
      }
    }
  });

  group('Small-screen scroll reachability, drag stability, and PIN shake', () {
    testWidgets('Settings backup controls and version are reachable via drag scroll at 320x568 with 2x text', (
      tester,
    ) async {
      final core = _UxFakeCore();
      await _pumpApp(
        tester,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(2.0),
        brightness: Brightness.dark,
        core: core,
        transfer: _FakeTransfer(),
        child: SettingsTab(
          dispatch: (_) {},
          appVersion: '0.2.0',
          appBuildNumber: '1',
          appCommit: 'deadbee',
          copy: (_) async => true,
        ),
      );

      final resetFinder = find.text(_l10n.settingsReset);
      await tester.scrollUntilVisible(resetFinder, 220, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(resetFinder, findsOneWidget);
      expect(find.textContaining('0.2.0+1 (deadbee)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('OfferSheet meets minimum touch targets and scrolls cleanly at 320x568 2x text', (tester) async {
      await _pumpApp(
        tester,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(2.0),
        brightness: Brightness.light,
        child: OfferSheet(dispatch: (_) {}),
      );

      _expectMinTouchTargets(tester, find.byType(IlchonChip));
      _expectMinTouchTargets(tester, find.byType(IlchonButton));
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -280));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('RoomScreen & ConnectScreen handle narrow drag scroll and segment drag without accidental tab switch', (
      tester,
    ) async {
      final core = _UxFakeCore();
      await _pumpApp(
        tester,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(2.0),
        brightness: Brightness.dark,
        core: core,
        child: RoomScreen(dispatch: (_) {}),
      );
      if (find.byType(CoconutCopyTextContainer).evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          find.byType(CoconutCopyTextContainer),
          -80,
          scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)),
        );
      }
      await tester.pumpAndSettle();
      _expectMinTouchTargets(tester, find.byType(CoconutCopyTextContainer));
      await tester.drag(find.byType(ListView), const Offset(0, 80));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await _pumpApp(
        tester,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(1.0),
        brightness: Brightness.light,
        core: core,
        qrEncode: (_) => const [
          [true, false],
          [false, true],
        ],
        child: ConnectScreen(dispatch: (_) {}),
      );
      _expectMinTouchTargets(tester, find.byType(CoconutCopyTextContainer));
      expect(find.byType(QrView), findsOneWidget);

      // Hold past kPressTimeout before dragging vertically on a segment to prove onTap fires on release only.
      final segmentGesture = await tester.startGesture(tester.getCenter(find.text(_l10n.connectTabScan)));
      await tester.pump(const Duration(milliseconds: 120));
      await segmentGesture.moveBy(const Offset(0, -120));
      await segmentGesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(QrView), findsOneWidget);

      // Explicit tap switches to scan/paste fallback.
      await tester.tap(find.text(_l10n.connectTabScan));
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ConnectScreen ignores tab switches while scanned code is submitting', (tester) async {
      final core = _UxFakeCore();
      final camera = _FakeCamera();
      await _pumpApp(
        tester,
        size: const Size(390, 844),
        textScaler: const TextScaler.linear(1.0),
        brightness: Brightness.light,
        core: core,
        child: ConnectScreen(dispatch: (_) {}, camera: camera),
      );
      await tester.tap(find.text(_l10n.connectTabScan));
      await tester.pump();
      camera.attachPreview();
      camera.attempts.single.started.complete(QrCameraStart.scanning);
      await tester.pump();

      camera.attempts.single.onScan('ilchon:scanned');
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectPreparing)), findsOneWidget);

      await tester.tap(find.text(_l10n.connectTabMine));
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectPreparing)), findsOneWidget);
    });

    testWidgets('ConnectScreen keeps paste submit button inside viewport after entering code at 390x844 and 320x568', (
      tester,
    ) async {
      for (final viewport in [const Size(390, 844), const Size(320, 568)]) {
        final core = _UxFakeCore();
        final sampleCode = 'ilchon:${'a' * 250}';
        await _pumpApp(
          tester,
          size: viewport,
          textScaler: const TextScaler.linear(1.0),
          brightness: Brightness.light,
          core: core,
          qrEncode: (_) => const [
            [true, false],
            [false, true],
          ],
          child: ConnectScreen(dispatch: (_) {}),
        );
        final jumpPaste = find.text(_l10n.connectJumpPaste);
        await tester.ensureVisible(jumpPaste);
        await tester.pumpAndSettle();
        await tester.tap(jumpPaste);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(EditableText), sampleCode);
        await tester.pumpAndSettle();

        final submit = find.widgetWithText(IlchonButton, _l10n.connectPasteSubmit);
        expect(submit, findsOneWidget);
        expect(tester.getBottomRight(submit).dy, lessThanOrEqualTo(viewport.height));

        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(core.submittedScans, [(sampleCode, ScanVia.paste)]);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('UnlockScreen and WordsSheet shake boxes horizontally on wrong PIN', (tester) async {
      final setup = await SetupHarness.open();
      await setup.lock.create('135790', initial: const []);
      setup.lock.lock();
      await _pumpApp(
        tester,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(1.0),
        brightness: Brightness.light,
        setup: setup,
        child: const UnlockScreen(),
      );

      final unlockBox = find.byKey(const ValueKey('ilchon-pin-box-0'));
      final unlockBefore = tester.getTopLeft(unlockBox);
      for (final d in '111111'.split('')) {
        await tester.tap(find.descendant(of: find.byType(IlchonPinPad), matching: find.text(d)));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getTopLeft(unlockBox).dx, isNot(unlockBefore.dx));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(unlockBox), unlockBefore);

      final core = _UxFakeCore();
      await _pumpApp(
        tester,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(1.0),
        brightness: Brightness.dark,
        core: core,
        child: WordsSheet(dispatch: (_) {}),
      );
      final sheetBox = find.byKey(const ValueKey('ilchon-pin-box-0'));
      final sheetBefore = tester.getTopLeft(sheetBox);
      for (final d in '000000'.split('')) {
        await tester.tap(find.descendant(of: find.byType(IlchonPinPad), matching: find.text(d)));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getTopLeft(sheetBox).dx, isNot(sheetBefore.dx));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(sheetBox), sheetBefore);
      expect(find.text(_l10n.lockErrWrongPin), findsOneWidget);
    });
  });
}
