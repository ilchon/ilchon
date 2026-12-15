import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/connect/connect_screen.dart';
import 'package:ilchon_features/connect/qr_view.dart';
import 'package:ilchon_features/contacts/contact_sheet.dart';
import 'package:ilchon_features/contacts/contacts_tab.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

import '../widgets/nav_harness.dart' show FakeActivation, FakeHistory;

final _l10n = lookupIlchonLocalizations(const Locale('ko'));
const _now = Instant(1767225600000);
const _ana = PeerId('aa');
const _bo = PeerId('bb');

final class _Stream<T> implements ViewStream<T> {
  _Stream(this.current);

  @override
  T current;
  final _ctl = StreamController<T>.broadcast();

  void push(T value) {
    current = value;
    _ctl.add(value);
  }

  @override
  Stream<T> get changes => _ctl.stream;
}

final class _FakeCore implements IlchonCore {
  final _relockDelay = _Stream(RelockDelay.fiveMinutes);

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) async {
    _relockDelay.push(delay);
    return const Ok(null);
  }

  final connectStream = _Stream<ConnectView>(const ConnectIdle());
  final contactsStream = _Stream<List<ContactView>>(const []);
  final audienceStream = _Stream<Map<PeerId, bool>>(const {});
  final offerStream = _Stream<MyOfferView?>(null);
  final rooms = <PeerId, _Stream<TradeView?>>{};
  final calls = <String>[];
  bool audienceResult = true;

  @override
  ViewStream<ConnectView> get connect => connectStream;

  @override
  ViewStream<List<ContactView>> get contacts => contactsStream;

  @override
  ViewStream<Map<PeerId, bool>> get audience => audienceStream;

  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => audienceStream;

  @override
  ViewStream<MyOfferView?> get myOffer => offerStream;

  @override
  ViewStream<TradeView?> tradeView(PeerId peer) => rooms.putIfAbsent(peer, () => _Stream<TradeView?>(null));

  @override
  Future<Result<void, IlchonFailure>> include(PeerId peer) async {
    calls.add('include:${peer.hex}');
    if (!audienceResult) return const Err(IlchonFailure.notSaved);
    audienceStream.push({...audienceStream.current, peer: true});
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> exclude(PeerId peer) async {
    calls.add('exclude:${peer.hex}');
    if (!audienceResult) return const Err(IlchonFailure.notSaved);
    audienceStream.push({...audienceStream.current, peer: false});
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> startConnect() async {
    calls.add('start');
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> cancelConnect() async {
    calls.add('cancel');
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> submitScan(String text, {ScanVia via = ScanVia.camera}) async {
    calls.add('scan:$text:${via.name}');
    return const Ok(null);
  }

  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) async => const Ok(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

final class _RenamingCore extends _FakeCore implements ContactRenaming {
  bool renameResult = true;

  @override
  Future<bool> rename(PeerId peer, String name) async {
    calls.add('rename:${peer.hex}:$name');
    return renameResult;
  }
}

MyOfferView _myOffer() => MyOfferView(
  offer: OfferNotice(
    id: 'a' * 32,
    n: 1,
    side: Side.sell,
    currency: Currency.krw,
    amount: Money.fromMinor(50000)!,
    feePct: 1,
    methods: const {PayMethod.lightning},
    createdAt: const Instant(1),
  ),
  postedAt: const Instant(1),
);

const _cameraPreview = ValueKey('camera-preview');

final class _CameraAttempt {
  _CameraAttempt(this.scan);

  final ValueChanged<String> scan;
  final started = Completer<QrCameraStart>();
}

final class _FakeCamera implements QrCamera {
  final attempts = <_CameraAttempt>[];
  late VoidCallback attachPreview;
  int stops = 0;

  @override
  Widget preview(VoidCallback onReady) {
    attachPreview = onReady;
    return const SizedBox(key: _cameraPreview);
  }

  @override
  Future<QrCameraStart> start(ValueChanged<String> onScan) {
    final attempt = _CameraAttempt(onScan);
    attempts.add(attempt);
    return attempt.started.future;
  }

  @override
  void stop() => stops++;
}

final class _Delegate extends RouterDelegate<Object> with ChangeNotifier {
  _Delegate(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [ScreenPage<void>(key: const ValueKey('page'), child: child, closeLabel: 'close')],
    onDidRemovePage: (_) {},
  );

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Future<bool> popRoute() async => false;
}

Future<void> _host(
  WidgetTester tester, {
  required _FakeCore core,
  required Widget Function(NavDispatch) screen,
  required List<NavEvent> events,
  PeerFocus? focus,
  QrEncode? qr,
  IlchonThemeMode themeMode = IlchonThemeMode.light,
}) => _hostApp(
  tester,
  core: core,
  focus: focus,
  qr: qr,
  app: IlchonApp.router(
    routerDelegate: _Delegate(screen(events.add)),
    themeMode: themeMode,
    routeInformationParser: const IlchonRouteParser(),
    locale: const Locale('ko'),
    localizationsDelegates: IlchonLocalizations.localizationsDelegates,
    supportedLocales: IlchonLocalizations.supportedLocales,
  ),
);

Future<void> _hostApp(
  WidgetTester tester, {
  required _FakeCore core,
  required Widget app,
  PeerFocus? focus,
  QrEncode? qr,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<IlchonCore>.value(value: core),
        Provider<Clock>.value(value: VirtualClock(_now)),
        ChangeNotifierProvider<PeerFocus>.value(value: focus ?? PeerFocus()),
        if (qr != null) Provider<QrEncode>.value(value: qr),
      ],
      child: app,
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

Future<_FakeCore> _showCamera(WidgetTester tester, _FakeCamera camera) async {
  final core = _FakeCore();
  await _host(
    tester,
    core: core,
    events: [],
    screen: (dispatch) => ConnectScreen(dispatch: dispatch, camera: camera),
  );
  core.connectStream.push(ConnectShowing(payload: 'ilchon:mine', expiresAt: Instant(_now.epochMs + 30000)));
  await tester.pump();
  return core;
}

Future<_CameraAttempt> _startCamera(WidgetTester tester, _FakeCamera camera, {String? label}) async {
  await tester.tap(find.text(label ?? _l10n.connectTabScan));
  await tester.pump();
  camera.attachPreview();
  return camera.attempts.last;
}

ContactView _contact(PeerId peer, String name, {ChannelView channel = ChannelView.open, bool restored = false}) =>
    ContactView(peer: peer, name: name, since: _now, channel: channel, restored: restored);

void main() {
  group('connect camera', () {
    testWidgets('waits for scan tab selection and a video preview, requests permission, and lets the user stop', (
      tester,
    ) async {
      final camera = _FakeCamera();
      await _showCamera(tester, camera);
      expect(find.text(_l10n.connectTabMine), findsOneWidget);
      expect(find.text(_l10n.connectTabScan), findsOneWidget);
      expect(find.text(_l10n.connectStep1), findsOneWidget);
      expect(find.text(_l10n.connectStep2), findsOneWidget);
      expect(find.text(_l10n.connectStepTodo), findsNWidgets(2));
      expect(find.byKey(_cameraPreview), findsNothing);
      expect(camera.attempts, isEmpty);

      await tester.tap(find.text(_l10n.connectTabScan));
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectCameraRequest)), findsOneWidget);
      expect(find.byKey(_cameraPreview), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AspectRatio && w.aspectRatio == 1), findsOneWidget);
      expect(camera.attempts, isEmpty);

      camera.attachPreview();
      camera.attempts.single.started.complete(QrCameraStart.scanning);
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectScanHint)), findsOneWidget);
      expect(find.byKey(_cameraPreview), findsOneWidget);

      await tester.tap(find.text(_l10n.connectCameraStop));
      await tester.pump();
      expect(camera.stops, 1);
      expect(find.byKey(_cameraPreview), findsNothing);
      expect(find.text(_l10n.connectCameraStart), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets('denial explains site settings, allows retry, and leads to the paste field', (tester) async {
      final camera = _FakeCamera();
      final core = await _showCamera(tester, camera);
      final first = await _startCamera(tester, camera);
      first.started.complete(QrCameraStart.denied);
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectCameraSettings)), findsOneWidget);
      expect(find.byKey(_cameraPreview), findsNothing);

      final retry = await _startCamera(tester, camera, label: _l10n.connectRetry);
      expect(retry, isNot(same(first)));
      retry.started.complete(QrCameraStart.denied);
      await tester.pump();
      await tester.tap(find.text(_l10n.connectJumpPaste));
      await tester.pump();
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);

      await tester.enterText(find.byType(EditableText), 'ilchon:paste');
      await tester.ensureVisible(find.widgetWithText(IlchonButton, _l10n.connectPasteSubmit));
      await tester.tap(find.widgetWithText(IlchonButton, _l10n.connectPasteSubmit));
      expect(core.calls, ['start', 'scan:ilchon:paste:paste']);
      await _unmount(tester);
    });

    for (final (state, message, canRetry) in [
      (QrCameraStart.dismissed, _l10n.connectCamDismissed, true),
      (QrCameraStart.unavailable, _l10n.connectCamUnavailable, true),
      (QrCameraStart.insecure, _l10n.connectCamHttps, false),
    ]) {
      testWidgets('${state.name} gives a paste alternative', (tester) async {
        final camera = _FakeCamera();
        await _showCamera(tester, camera);
        final attempt = await _startCamera(tester, camera);
        attempt.started.complete(state);
        await tester.pump();
        expect(find.text(keepKoreanWords(message)), findsOneWidget);
        expect(find.text(_l10n.connectJumpPaste), findsOneWidget);
        expect(find.text(_l10n.connectRetry), canRetry ? findsOneWidget : findsNothing);
        expect(find.byKey(_cameraPreview), findsNothing);
        expect(find.byType(EditableText), findsOneWidget);
        await _unmount(tester);
      });
    }

    testWidgets('an unavailable camera can be retried and scan a code', (tester) async {
      final camera = _FakeCamera();
      final core = await _showCamera(tester, camera);
      final first = await _startCamera(tester, camera);
      first.started.complete(QrCameraStart.unavailable);
      await tester.pump();

      final retry = await _startCamera(tester, camera, label: _l10n.connectRetry);
      retry.started.complete(QrCameraStart.scanning);
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectScanHint)), findsOneWidget);

      retry.scan('ilchon:theirs');
      expect(core.calls, ['start', 'scan:ilchon:theirs:camera']);
      await _unmount(tester);
    });

    testWidgets('stops on the first read and submits only once to the connection flow', (tester) async {
      final camera = _FakeCamera();
      final core = await _showCamera(tester, camera);
      final attempt = await _startCamera(tester, camera);
      attempt.started.complete(QrCameraStart.scanning);
      await tester.pump();

      attempt.scan('ilchon:theirs');
      attempt.scan('ilchon:theirs');
      expect(camera.stops, 1);
      expect(core.calls, ['start', 'scan:ilchon:theirs:camera']);

      core.connectStream.push(const ConnectLinking());
      await tester.pump();
      expect(find.text(_l10n.connectLinking), findsOneWidget);
      expect(find.byKey(_cameraPreview), findsNothing);
      await _unmount(tester);
    });

    testWidgets('leaving stops the camera and ignores late reads', (tester) async {
      final camera = _FakeCamera();
      final core = await _showCamera(tester, camera);
      final attempt = await _startCamera(tester, camera);
      attempt.started.complete(QrCameraStart.scanning);
      await tester.pump();

      await _unmount(tester);
      attempt.scan('ilchon:late');
      expect(camera.stops, 1);
      expect(core.calls, ['start', 'cancel']);
    });

    testWidgets('the close button and browser back stop reads before the screen is removed', (tester) async {
      final semantics = tester.ensureSemantics();
      final core = _FakeCore();
      final camera = _FakeCamera();
      final history = FakeHistory();
      final activation = FakeActivation();
      final clock = VirtualClock(_now);
      final navigation = NavController(history: history, activation: activation, clock: clock)
        ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);
      final delegate = IlchonRouterDelegate(
        controller: navigation,
        history: history,
        screens: ScreenTable(
          root: (_, _) => const SizedBox.shrink(),
          ownAppBarLayers: const {LayerKind.connect},
          layers: {
            LayerKind.connect: (_) => ConnectScreen(
              dispatch: (event) {
                if (event is Close) navigation.close(event.kind);
              },
              camera: camera,
            ),
          },
        ),
      );
      await _hostApp(
        tester,
        core: core,
        app: IlchonApp.router(
          routerDelegate: delegate,
          routeInformationParser: const IlchonRouteParser(),
          routeInformationProvider: history,
          locale: const Locale('ko'),
          localizationsDelegates: IlchonLocalizations.localizationsDelegates,
          supportedLocales: IlchonLocalizations.supportedLocales,
        ),
      );
      core.connectStream.push(ConnectShowing(payload: 'ilchon:mine', expiresAt: Instant(_now.epochMs + 30000)));

      Future<void> closeButton() async {
        final close = find.bySemanticsIdentifier('nav-close');
        expect(close, findsOneWidget);
        await tester.tap(close);
      }

      Future<void> browserBack() async => history.back();

      for (final leave in [closeButton, browserBack]) {
        clock.setWallClock(Instant(clock.now().epochMs + 1000));
        activation.lastActivation = clock.now();
        navigation.open(LayerKind.connect);
        await tester.pumpAndSettle();
        final attempt = await _startCamera(tester, camera);
        attempt.started.complete(QrCameraStart.scanning);
        await tester.pump();

        final stops = camera.stops;
        await leave();
        await tester.idle();
        expect(find.byKey(_cameraPreview), findsOneWidget);
        expect(camera.stops, stops + 1);
        attempt.scan('ilchon:late');
        expect(core.calls.last, 'start');

        await tester.pumpAndSettle();
        expect(find.byType(ConnectScreen), findsNothing);
        expect(core.calls.last, 'cancel');
      }
      await _unmount(tester);
      delegate.dispose();
      navigation.dispose();
      history.dispose();
      semantics.dispose();
    });

    testWidgets('hiding the tab cancels a pending request, and showing it needs a new tap', (tester) async {
      final camera = _FakeCamera();
      final core = await _showCamera(tester, camera);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final first = await _startCamera(tester, camera);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(camera.stops, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text(_l10n.connectCameraStart), findsOneWidget);
      expect(find.byKey(_cameraPreview), findsNothing);
      expect(camera.attempts, [first]);

      final second = await _startCamera(tester, camera, label: _l10n.connectCameraStart);
      first.started.complete(QrCameraStart.denied);
      first.scan('ilchon:late');
      second.started.complete(QrCameraStart.scanning);
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectScanHint)), findsOneWidget);
      expect(core.calls, ['start']);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(camera.stops, 2);
      second.scan('ilchon:hidden');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text(_l10n.connectCameraStart), findsOneWidget);
      expect(camera.attempts, [first, second]);
      expect(core.calls, ['start']);
      await _unmount(tester);
    });

    testWidgets('switching back to my QR stops the camera and scanned updates steps to mine tab', (tester) async {
      final camera = _FakeCamera();
      final core = await _showCamera(tester, camera);
      final attempt = await _startCamera(tester, camera);
      attempt.started.complete(QrCameraStart.scanning);
      await tester.pump();
      expect(find.byKey(_cameraPreview), findsOneWidget);

      await tester.tap(find.text(_l10n.connectTabMine));
      await tester.pump();
      expect(camera.stops, 1);
      expect(find.byKey(_cameraPreview), findsNothing);
      expect(find.text('ilchon:mine'), findsOneWidget);

      final second = await _startCamera(tester, camera);
      second.started.complete(QrCameraStart.scanning);
      await tester.pump();
      expect(find.byKey(_cameraPreview), findsOneWidget);

      core.connectStream.push(
        ConnectShowing(payload: 'ilchon:mine', expiresAt: Instant(_now.epochMs + 30000), scanned: true),
      );
      await tester.pump();
      expect(camera.stops, 2);
      expect(find.byKey(_cameraPreview), findsNothing);
      expect(find.text(_l10n.connectStepWaiting), findsOneWidget);
      expect(find.text(_l10n.connectStepDone), findsOneWidget);
      expect(find.text(_l10n.connectScanDone), findsOneWidget);
      await _unmount(tester);
    });
  });

  group('connect screen', () {
    testWidgets('renders the QR card in dark mode', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        themeMode: IlchonThemeMode.dark,
        qr: (_) => const [
          [true, false],
          [false, true],
        ],
        screen: (dispatch) => ConnectScreen(dispatch: dispatch),
      );
      core.connectStream.push(ConnectShowing(payload: 'ilchon:mine', expiresAt: Instant(_now.epochMs + 30000)));
      await tester.pump();

      final qr = find.byType(QrView);
      expect(qr, findsOneWidget);
      expect(
        find.descendant(
          of: qr,
          matching: find.byWidgetPredicate(
            (widget) => widget is ColoredBox && widget.color == IlchonColors.homeSurface,
          ),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });

    testWidgets('starts on open, cancels on close, shows my code and its countdown', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      expect(core.calls, ['start']);
      expect(find.text(_l10n.connectPreparing), findsOneWidget);

      core.connectStream.push(ConnectShowing(payload: 'ilchon:abc', expiresAt: Instant(_now.epochMs + 30000)));
      await tester.pump();
      expect(find.text('ilchon:abc'), findsOneWidget);
      expect(find.text(_l10n.connectRotatesIn(30)), findsOneWidget);

      await _unmount(tester);
      expect(core.calls.last, 'cancel');
    });

    testWidgets('a pasted code is submitted as pasted', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectShowing(payload: 'p', expiresAt: Instant(_now.epochMs + 30000)));
      await tester.pump();

      await tester.tap(find.text(_l10n.connectJumpPaste));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), '  ilchon:theirs ');
      await tester.tap(find.widgetWithText(IlchonButton, _l10n.connectPasteSubmit));
      await tester.pump(const Duration(milliseconds: 400));
      expect(core.calls, ['start', 'scan:ilchon:theirs:paste']);

      await _unmount(tester);
    });

    testWidgets('each state shows its words', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      final future = Instant(_now.epochMs + 30000);

      core.connectStream.push(ConnectShowing(payload: 'p', expiresAt: future, scanned: true));
      await tester.pump();
      expect(find.text(_l10n.connectScanDone), findsOneWidget);

      core.connectStream.push(const ConnectLinking());
      await tester.pump();
      expect(find.text(_l10n.connectLinking), findsOneWidget);

      core.connectStream.push(const ConnectLinking(waitingPeer: true));
      await tester.pump();
      expect(find.text(_l10n.connectWaitingPeer), findsOneWidget);

      core.connectStream.push(ConnectAlready(_contact(_ana, 'Ana')));
      await tester.pump();
      expect(find.text(_l10n.connectAlreadyTitle), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);

      for (final reason in ConnectFailure.values) {
        core.connectStream.push(ConnectFailed(reason));
        await tester.pump();
        await tester.pump();
        expect(find.text(_l10n.connectFailedTitle), findsOneWidget);
        expect(find.text(_l10n.connectRetry), findsOneWidget);
      }
      await tester.tap(find.text(_l10n.connectRetry));
      await tester.pump();
      expect(core.calls.last, 'start');
      await _unmount(tester);
    });

    testWidgets('done opens the room in place of this screen right away', (tester) async {
      final core = _FakeCore();
      final focus = PeerFocus();
      final events = <NavEvent>[];
      await _host(
        tester,
        core: core,
        events: events,
        focus: focus,
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, 'Bo')));
      await tester.pump();
      expect(find.text(_l10n.connectDoneTitle), findsOneWidget);

      await tester.tap(find.text(_l10n.contactsOpenRoom));
      await tester.pump();
      expect(focus.peer, _bo);
      expect(events, [const TapOpen(LayerKind.room)]);
      await tester.pump(const Duration(seconds: 1));
      expect(events, [const TapOpen(LayerKind.room)]);
      await _unmount(tester);
    });

    testWidgets('after I scan first, my QR, its copy button and the scan banner stay', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        qr: (_) => const [
          [true],
        ],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(
        ConnectShowing(payload: 'ilchon:mine', expiresAt: Instant(_now.epochMs + 30000), scanned: true),
      );
      await tester.pump();
      expect(find.text(_l10n.connectScanDone), findsOneWidget);
      expect(find.text(keepKoreanWords(_l10n.connectScannedHint)), findsOneWidget);
      expect(find.byType(QrView), findsOneWidget);
      expect(find.text(_l10n.connectCopy), findsOneWidget);
      expect(find.text(keepKoreanWords(_l10n.connectLead)), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets('my QR image is announced to screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        qr: (_) => const [
          [true],
        ],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectShowing(payload: 'ilchon:mine', expiresAt: Instant(_now.epochMs + 30000)));
      await tester.pump();
      expect(find.bySemanticsLabel(_l10n.connectMyQrImageLabel), findsOneWidget);
      await _unmount(tester);
      semantics.dispose();
    });

    testWidgets('the jump button moves focus to the code field', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d, camera: _FakeCamera()),
      );
      core.connectStream.push(ConnectShowing(payload: 'p', expiresAt: Instant(_now.epochMs + 30000)));
      await tester.pump();
      await tester.tap(find.text(_l10n.connectJumpPaste));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      await _unmount(tester);
    });

    testWidgets('the lead shows only while my QR is up', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, 'Bo')));
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectLead)), findsNothing);
      core.connectStream.push(ConnectFailed(ConnectFailure.expired));
      await tester.pump();
      expect(find.text(keepKoreanWords(_l10n.connectLead)), findsNothing);
      await _unmount(tester);
    });

    testWidgets('already a contact can go back to my QR', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectAlready(_contact(_ana, 'Ana')));
      await tester.pump();
      expect(core.calls, ['start']);
      await tester.tap(find.text(_l10n.connectGoMine));
      await tester.pump();
      expect(core.calls, ['start', 'start']);
      await _unmount(tester);
    });

    testWidgets('done offers my posted offer to the new contact, off until I turn it on', (tester) async {
      final core = _FakeCore()..offerStream.current = _myOffer();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, 'Bo')));
      await tester.pump();
      expect(find.text(_l10n.connectShareOfferTitle), findsOneWidget);
      expect(tester.widget<IlchonToggle>(find.byType(IlchonToggle)).value, isFalse);

      await tester.tap(find.byType(IlchonToggle));
      await tester.pump();
      expect(core.calls.last, 'include:${_bo.hex}');
      expect(tester.widget<IlchonToggle>(find.byType(IlchonToggle)).value, isTrue);
      await _unmount(tester);
    });

    testWidgets('done without a posted offer has no sharing switch', (tester) async {
      final core = _FakeCore();
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, 'Bo')));
      await tester.pump();
      expect(find.byType(IlchonToggle), findsNothing);
      await _unmount(tester);
    });

    testWidgets('a failed sharing change tells the user', (tester) async {
      final core = _RenamingCore()
        ..offerStream.current = _myOffer()
        ..audienceResult = false;
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, 'Bo')));
      await tester.pump();
      await tester.ensureVisible(find.byType(IlchonToggle));
      await tester.tap(find.byType(IlchonToggle));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_l10n.contactsAudienceFailed), findsOneWidget);
      expect(tester.widget<IlchonToggle>(find.byType(IlchonToggle)).value, isFalse);
      await _unmount(tester);
    });

    testWidgets('opening the room saves the typed name first, then opens the room once', (tester) async {
      final core = _RenamingCore();
      final focus = PeerFocus();
      final events = <NavEvent>[];
      await _host(
        tester,
        core: core,
        events: events,
        focus: focus,
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, '')));
      await tester.pump();
      await tester.enterText(find.byType(EditableText).first, '  Bo  ');
      await tester.tap(find.text(_l10n.contactsOpenRoom));
      await tester.pump();
      expect(core.calls.last, 'rename:${_bo.hex}:Bo');
      expect(focus.peer, _bo);
      expect(events, [const TapOpen(LayerKind.room)]);
      await tester.pump(const Duration(seconds: 1));
      expect(events, [const TapOpen(LayerKind.room)]);
      await _unmount(tester);
    });

    testWidgets('a failed name save keeps the screen and the typed name', (tester) async {
      final core = _RenamingCore()..renameResult = false;
      final events = <NavEvent>[];
      await _host(
        tester,
        core: core,
        events: events,
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, '')));
      await tester.pump();
      await tester.enterText(find.byType(EditableText).first, 'Bo');
      await tester.tap(find.text(_l10n.contactsOpenRoom));
      await tester.pump();
      expect(events, isEmpty);
      expect(find.text(_l10n.connectNameSaveFailed), findsOneWidget);
      expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, 'Bo');
      await _unmount(tester);
    });
  });

  group('contacts', () {
    testWidgets('empty state offers connecting', (tester) async {
      final core = _FakeCore();
      final events = <NavEvent>[];
      await _host(
        tester,
        core: core,
        events: events,
        screen: (d) => ContactsTab(dispatch: d),
      );
      expect(find.text(_l10n.contactsEmptyTitle), findsOneWidget);
      await tester.tap(find.text(_l10n.contactsConnect));
      expect(events, [const TapOpen(LayerKind.connect)]);
    });

    testWidgets('the list shows badges and a tap opens the sheet for that contact', (tester) async {
      final core = _FakeCore();
      core.contactsStream.current = [
        _contact(_ana, 'Ana', channel: ChannelView.reopening),
        _contact(_bo, 'Bo', restored: true),
      ];
      final focus = PeerFocus();
      final events = <NavEvent>[];
      await _host(
        tester,
        core: core,
        events: events,
        focus: focus,
        screen: (d) => ContactsTab(dispatch: d),
      );
      expect(find.text(_l10n.contactsBadgeReopening), findsOneWidget);
      expect(find.text(_l10n.contactsBadgeRestored), findsOneWidget);

      await tester.tap(find.text('Bo'));
      expect(focus.peer, _bo);
      expect(events, [const TapOpen(LayerKind.contactSheet)]);
    });

    testWidgets('the sheet tells the channel and offers, and opens the room', (tester) async {
      final core = _FakeCore();
      core.contactsStream.current = [_contact(_ana, 'Ana', channel: ChannelView.reopening)];
      core.audienceStream.current = {_ana: true};
      final focus = PeerFocus()..choose(_ana);
      final events = <NavEvent>[];
      await _host(
        tester,
        core: core,
        events: events,
        focus: focus,
        screen: (d) => ContactSheet(dispatch: d),
      );
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text(_l10n.contactsChannelReopening), findsOneWidget);
      final toggle = tester.widget<IlchonToggle>(find.byType(IlchonToggle));
      expect(toggle.value, isTrue);

      await tester.tap(find.text(_l10n.contactsOpenRoom));
      expect(events, [const TapOpen(LayerKind.room)]);
    });
  });
}
