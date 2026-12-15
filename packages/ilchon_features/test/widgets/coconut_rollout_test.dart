import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/board/board_tab.dart';
import 'package:ilchon_features/board/offer_sheet.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/room/payment_card.dart';
import 'package:ilchon_features/settings/reset_dialog.dart';
import 'package:ilchon_features/settings/settings_tab.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../setup/setup_harness.dart';

/// Tests read the Korean copy; the test device is en-US by default.
const _ko = Locale('ko');

final _l10n = lookupIlchonLocalizations(const Locale('ko'));

/// The BOLT11 specification's 2500 u example: valid, mainnet, and long expired.
const _oldInvoice =
    'lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq'
    '5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7enxv4jsxqzpu9qrsgquk0rl77nj30yxdy8j9vdx85fkpmdla2087ne0xh'
    '8nhedh8w27kyke0lp53ut353s06fv3qfegext0eh0ymjpf39tuven09sam30g4vgpfna3rh';

const _npub = 'npub1abcdefghijklmnopqrstuvwxyz0123456789';
const _npubShort = 'npub1abcdefg…456789';

/// Every rollout screen is checked in both appearances, with and without reduced motion.
const _variants = <({IlchonThemeMode mode, bool reduceMotion})>[
  (mode: IlchonThemeMode.light, reduceMotion: false),
  (mode: IlchonThemeMode.light, reduceMotion: true),
  (mode: IlchonThemeMode.dark, reduceMotion: false),
  (mode: IlchonThemeMode.dark, reduceMotion: true),
];

String _name(String what, ({IlchonThemeMode mode, bool reduceMotion}) variant) =>
    '$what (${variant.mode.name}, reduced motion: ${variant.reduceMotion})';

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

/// Only what the board and settings screens read; any other member is a test error.
final class _FakeCore implements IlchonCore {
  final relays = _Stream<int>(2);
  final meStream = _Stream<MeView?>(null);
  final words = _Stream<List<String>?>(null);
  final contactList = _Stream<List<ContactView>>([]);
  final mine = _Stream<MyOfferView?>(null);
  final received = _Stream<List<ContactOfferView>>([]);
  final audienceMap = _Stream<Map<PeerId, bool>>({});
  final sendState = _Stream<OfferSendState>(const OfferSent());
  final _relockDelay = _Stream(RelockDelay.fiveMinutes);

  @override
  ViewStream<int> get openRelays => relays;

  @override
  ViewStream<MeView?> get me => meStream;

  @override
  ViewStream<List<String>?> get secretWords => words;

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  ViewStream<List<ContactView>> get contacts => contactList;

  @override
  ViewStream<MyOfferView?> get myOffer => mine;

  @override
  ViewStream<List<ContactOfferView>> get contactOffers => received;

  @override
  ViewStream<Map<PeerId, bool>> get audience => audienceMap;

  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => audienceMap;

  @override
  ViewStream<OfferSendState> get offerSendState => sendState;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// A router delegate that shows one page in a Navigator.
final class _Delegate extends RouterDelegate<Object> with ChangeNotifier {
  _Delegate(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [ScreenPage<void>(key: const ValueKey('rollout'), child: child, closeLabel: 'close')],
    onDidRemovePage: (_) {},
  );

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Future<bool> popRoute() async => false;
}

/// Hosts [child] in IlchonApp under [variant]'s appearance and motion setting.
Future<void> _host(
  WidgetTester tester,
  Widget child,
  ({IlchonThemeMode mode, bool reduceMotion}) variant, {
  List<SingleChildWidget> providers = const [],
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<Clock>.value(value: VirtualClock(const Instant(1767225600000))),
        ...providers,
      ],
      child: IlchonApp.router(
        locale: _ko,
        themeMode: variant.mode,
        routerDelegate: _Delegate(child),
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: IlchonLocalizations.localizationsDelegates,
        supportedLocales: IlchonLocalizations.supportedLocales,
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: variant.reduceMotion),
          child: app!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Checks that the host really applied [variant] where [anchor] is built.
void _expectVariant(WidgetTester tester, Finder anchor, ({IlchonThemeMode mode, bool reduceMotion}) variant) {
  final element = tester.element(anchor.first);
  expect(
    IlchonTheme.of(element).colors.brightness,
    variant.mode == IlchonThemeMode.dark ? Brightness.dark : Brightness.light,
  );
  expect(MediaQuery.disableAnimationsOf(element), variant.reduceMotion);
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

ContactView _contact(PeerId peer, String name) =>
    ContactView(peer: peer, name: name, since: const Instant(1700000000000));

void main() {
  for (final variant in _variants) {
    group(_name('rollout', variant), () {
      testWidgets('the start screen fades in the intro and slides up two path cards', (tester) async {
        final h = await SetupHarness.open();
        await _host(
          tester,
          StartScreen(dispatch: h.dispatch),
          variant,
          providers: [
            Provider<SetupFlow>.value(value: h.flow),
            Provider<LockSession>.value(value: h.lock),
          ],
        );
        _expectVariant(tester, find.byType(StartScreen), variant);

        expect(find.byType(IlchonWordmark), findsOneWidget);
        expect(find.byType(CoconutFadeInAnimation), findsWidgets);
        expect(find.byType(CoconutSlideUpAnimation), findsWidgets);
        expect(
          find.descendant(of: find.byType(CoconutFadeInAnimation), matching: find.byType(IlchonWordmark)),
          findsOneWidget,
        );
        expect(find.byType(CoconutShrinkAnimationButton), findsNWidgets(2));
        expect(
          find.descendant(
            of: find.byType(CoconutSlideUpAnimation),
            matching: find.byType(CoconutShrinkAnimationButton),
          ),
          findsNWidgets(2),
        );

        await tester.tap(find.text(_l10n.lockPathNew));
        await tester.pumpAndSettle();
        await tester.tap(find.text(_l10n.lockPathRestore));
        await tester.pumpAndSettle();
        expect(h.events, [const TapOpen(LayerKind.setupWords), const TapOpen(LayerKind.setupRestore)]);
      });

      testWidgets('the words screen shows the phishing warning as an error tooltip above a sliding word grid', (
        tester,
      ) async {
        final h = await SetupHarness.open();
        await _host(
          tester,
          SetupWordsScreen(dispatch: h.dispatch, copy: (_) async => true),
          variant,
          providers: [
            Provider<SetupFlow>.value(value: h.flow),
            Provider<LockSession>.value(value: h.lock),
          ],
        );
        _expectVariant(tester, find.byType(SetupWordsScreen), variant);

        final warning = find.widgetWithText(CoconutToolTip, _l10n.lockWordsPhishing);
        expect(warning, findsOneWidget);
        final tooltip = tester.widget<CoconutToolTip>(warning);
        expect(tooltip.tooltipState, CoconutTooltipState.error);
        expect(tooltip.richText.text.toPlainText(), _l10n.lockWordsPhishing);

        final grid = find.byType(CoconutSlideUpAnimation);
        expect(grid, findsOneWidget);
        for (final word in h.flow.draftNewWords()) {
          expect(find.descendant(of: grid, matching: find.text(word)), findsWidgets);
        }
      });

      testWidgets('the unlock screen scales its brand mark in', (tester) async {
        final h = await SetupHarness.open();
        await h.lock.create(goodPin, initial: const []);
        h.lock.lock();
        await _host(tester, const UnlockScreen(), variant, providers: [Provider<LockSession>.value(value: h.lock)]);
        _expectVariant(tester, find.byType(UnlockScreen), variant);

        expect(find.byType(IlchonBrandMark), findsOneWidget);
        expect(
          find.descendant(of: find.byType(CoconutScaleInAnimation), matching: find.byType(IlchonBrandMark)),
          findsOneWidget,
        );
      });

      testWidgets('the offline strip is a warning toast banner that goes away online', (tester) async {
        final online = ValueNotifier<bool>(false);
        addTearDown(online.dispose);
        await _host(tester, OfflineLayout(online: online, child: const SizedBox.expand()), variant);
        _expectVariant(tester, find.byType(OfflineLayout), variant);

        final banner = find.byKey(const ValueKey('offline-banner'));
        expect(banner, findsOneWidget);
        expect(tester.widget(banner), isA<CoconutToastBanner>());
        expect(tester.widget<CoconutToastBanner>(banner).level, CoconutToastLevel.warning);
        expect(find.text(_l10n.shellOfflineBanner), findsOneWidget);

        online.value = true;
        await tester.pumpAndSettle();
        expect(find.byType(CoconutToastBanner), findsNothing);
        expect(find.text(_l10n.shellOfflineBanner), findsNothing);
      });

      testWidgets('the board disclaimer is a warning tooltip', (tester) async {
        final core = _FakeCore();
        await _host(
          tester,
          BoardTab(dispatch: (_) {}),
          variant,
          providers: [
            Provider<IlchonCore>.value(value: core),
            ChangeNotifierProvider(create: (_) => PeerFocus()),
          ],
        );
        _expectVariant(tester, find.byType(BoardTab), variant);

        final disclaimer = find.widgetWithText(CoconutToolTip, _l10n.shellBanner);
        expect(disclaimer, findsOneWidget);
        expect(tester.widget<CoconutToolTip>(disclaimer).tooltipState, CoconutTooltipState.warning);
      });

      testWidgets('every chip in the offer sheet is rounded', (tester) async {
        final core = _FakeCore()
          ..contactList.set([_contact(const PeerId('aa'), 'Alice')])
          ..audienceMap.set({const PeerId('aa'): true});
        await _host(
          tester,
          OfferSheet(dispatch: (_) {}),
          variant,
          providers: [
            Provider<IlchonCore>.value(value: core),
            ChangeNotifierProvider(create: (_) => PeerFocus()),
          ],
        );
        _expectVariant(tester, find.byType(OfferSheet), variant);

        final chips = tester.widgetList<IlchonChip>(find.byType(IlchonChip, skipOffstage: false)).toList();
        expect(chips, isNotEmpty);
        expect(chips.map((chip) => chip.shape), everyElement(IlchonChipShape.rounded));
      });

      testWidgets('settings copy the key from a copy container and toggle the shortened key', (tester) async {
        final core = _FakeCore()..meStream.set(const MeView(pubkey: PeerId('aa'), npub: _npub));
        final copied = <String>[];
        await _host(
          tester,
          SettingsTab(
            dispatch: (_) {},
            copy: (text) async {
              copied.add(text);
              return true;
            },
          ),
          variant,
          providers: [Provider<IlchonCore>.value(value: core)],
        );
        _expectVariant(tester, find.byType(SettingsTab), variant);

        final container = find.byType(CoconutCopyTextContainer);
        final toggle = find.byType(CoconutUnderlinedButton);
        await _scrollTo(tester, container);
        expect(container, findsOneWidget);
        expect(toggle, findsOneWidget);
        expect(tester.widget<CoconutCopyTextContainer>(container).text, _npubShort);

        await tester.tap(container);
        await tester.pumpAndSettle();
        expect(copied, [_npub]);

        await _scrollTo(tester, toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.widget<CoconutCopyTextContainer>(container).text, _npub);
        expect(find.text(_l10n.settingsHideKey), findsOneWidget);

        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.widget<CoconutCopyTextContainer>(container).text, _npubShort);
        expect(find.text(_l10n.settingsRevealKey), findsOneWidget);
        expect(copied, [_npub]);
      });

      testWidgets('an expired invoice card shows its issue as an error tooltip', (tester) async {
        final request = paymentRequestOf(_oldInvoice)!;
        expect(request, isA<LightningPaymentRequest>());
        await _host(
          tester,
          Center(
            child: Padding(
              padding: const EdgeInsets.all(IlchonSpace.page),
              child: PaymentCard(request: request, now: const Instant(1767225600000)),
            ),
          ),
          variant,
        );
        _expectVariant(tester, find.byType(PaymentCard), variant);

        final issue = find.widgetWithText(CoconutToolTip, _l10n.roomInvIssueExpired);
        expect(issue, findsOneWidget);
        expect(tester.widget<CoconutToolTip>(issue).tooltipState, CoconutTooltipState.error);
        expect(find.text(_l10n.roomInvExpired), findsOneWidget);
      });

      testWidgets('settings danger section uses a trash icon row and ResetDialog uses CoconutPopup with dangerText', (
        tester,
      ) async {
        final core = _FakeCore()..meStream.set(const MeView(pubkey: PeerId('aa'), npub: _npub));
        final events = <NavEvent>[];
        await _host(
          tester,
          SettingsTab(dispatch: events.add, copy: (_) async => true),
          variant,
          providers: [Provider<IlchonCore>.value(value: core)],
        );
        _expectVariant(tester, find.byType(SettingsTab), variant);

        final colors = IlchonTheme.of(tester.element(find.byType(SettingsTab))).colors;
        final dangerRow = find.widgetWithText(IlchonGroupRow, _l10n.settingsReset);
        await _scrollTo(tester, dangerRow);
        expect(dangerRow, findsOneWidget);

        final trashIcon = tester.widget<IlchonIcon>(find.descendant(of: dangerRow, matching: find.byType(IlchonIcon)));
        expect(trashIcon.kind, IlchonIconKind.delete);
        expect(trashIcon.color, colors.danger);

        await tester.tap(dangerRow);
        await tester.pumpAndSettle();
        expect(events, [const TapOpen(LayerKind.confirmDialog)]);

        await _host(
          tester,
          ResetDialog(dispatch: events.add),
          variant,
          providers: [Provider<IlchonCore>.value(value: core)],
        );
        _expectVariant(tester, find.byType(ResetDialog), variant);

        final popup = tester.widget<CoconutPopup>(find.byType(CoconutPopup));
        final dialogColors = IlchonTheme.of(tester.element(find.byType(ResetDialog))).colors;
        expect(popup.rightButtonText, _l10n.settingsResetConfirm);
        expect(popup.rightButtonColor, dialogColors.dangerText);
      });
    });
  }
}
