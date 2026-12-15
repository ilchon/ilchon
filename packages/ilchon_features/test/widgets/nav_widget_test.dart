import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/board/board_tab.dart';
import 'package:ilchon_features/chats/chats_tab.dart';
import 'package:ilchon_features/contacts/contacts_tab.dart';
import 'package:ilchon_features/contacts/contacts_view_models.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:provider/provider.dart';

import 'nav_harness.dart';

final class _Fixed<T> implements ViewStream<T> {
  const _Fixed(this.current);
  @override
  final T current;
  @override
  Stream<T> get changes => const Stream.empty();
}

final class _EmptyCore implements IlchonCore {
  @override
  final contacts = const _Fixed<List<ContactView>>([]);
  @override
  final contactOffers = const _Fixed<List<ContactOfferView>>([]);
  @override
  final myOffer = const _Fixed<MyOfferView?>(null);
  @override
  final offerSendState = const _Fixed<OfferSendState>(OfferSent());
  @override
  final audience = const _Fixed<Map<PeerId, bool>>({});
  @override
  final defaultAudience = const _Fixed<Map<PeerId, bool>>({});
  @override
  final openRelays = const _Fixed(0);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

bool _isSetup(LayerKind kind) =>
    kind == LayerKind.setupStart ||
    kind == LayerKind.setupWords ||
    kind == LayerKind.setupRestore ||
    kind == LayerKind.setupLock;

void main() {
  testWidgets('switching home tabs keeps the route and model and exposes only the active panel', (tester) async {
    final harness = NavHarness();
    final delegate = IlchonRouterDelegate(
      controller: harness.controller,
      history: harness.history,
      screens: appScreens((event) {
        if (event case TabSelect(:final tab)) harness.controller.selectTab(tab);
      }),
    );
    addTearDown(delegate.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IlchonCore>(create: (_) => _EmptyCore()),
          ChangeNotifierProvider(create: (_) => PeerFocus()),
        ],
        child: IlchonApp.router(
          locale: const Locale('ko'),
          routerDelegate: delegate,
          routeInformationParser: const IlchonRouteParser(),
          routeInformationProvider: harness.history,
          localizationsDelegates: const [IlchonLocalizations.delegate],
          supportedLocales: IlchonLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final board = tester.element(find.byType(BoardTab));
    final model = board.read<ContactsViewModel>();
    final route = ModalRoute.of(board)!;
    final l10n = IlchonLocalizations.of(board)!;
    expect(route.settings, isA<ScreenPage<void>>());
    expect((route.settings as ScreenPage<void>).key, const ValueKey('root'));
    expect(find.byType(ContactsTab, skipOffstage: false), findsNothing);
    expect(find.text(l10n.boardZeroContactsTitle), findsOneWidget);
    expect(find.text(l10n.contactsEmptyTitle, skipOffstage: false), findsNothing);

    await tester.tap(find.text(l10n.homeTabContacts));
    await tester.pump();
    final contacts = tester.element(find.byType(ContactsTab));

    void checkPanel(Element active, Element hidden, String shown, String excluded) {
      expect(ModalRoute.of(active), same(route));
      expect(active.read<ContactsViewModel>(), same(model));
      expect(TickerMode.valuesOf(active).enabled, isTrue);
      expect(TickerMode.valuesOf(hidden).enabled, isFalse);
      expect(find.text(shown), findsOneWidget);
      expect(find.text(excluded), findsNothing);
      expect(find.text(excluded, skipOffstage: false), findsOneWidget);
      expect(find.semantics.byLabel(RegExp(RegExp.escape(shown))), findsOne);
      expect(find.semantics.byLabel(RegExp(RegExp.escape(excluded))), findsNothing);
      expect(find.text(l10n.contactsConnect), findsOneWidget);
      expect(find.semantics.byLabel(l10n.contactsConnect), findsNWidgets(2));
    }

    checkPanel(contacts, board, l10n.contactsEmptyTitle, l10n.boardZeroContactsTitle);
    await tester.tap(find.text(l10n.homeTabChats));
    await tester.pump();
    final chats = tester.element(find.byType(ChatsTab));
    expect(ModalRoute.of(chats), same(route));
    expect(chats.read<ContactsViewModel>(), same(model));
    expect(TickerMode.valuesOf(chats).enabled, isTrue);
    expect(find.text(l10n.chatsEmptyTitle), findsOneWidget);
    await tester.tap(find.text(l10n.homeTabOffers));
    await tester.pump();
    checkPanel(board, contacts, l10n.boardZeroContactsTitle, l10n.contactsEmptyTitle);
    expect(TickerMode.valuesOf(chats).enabled, isFalse);
    expect(tester.element(find.byType(ContactsTab, skipOffstage: false)), same(contacts));
    expect(tester.element(find.byType(ChatsTab, skipOffstage: false)), same(chats));
  });

  for (final reduced in [false, true]) {
    testWidgets('screen and sheet durations follow reduced motion ($reduced)', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final harness = NavHarness();
      await tester.pumpWidget(harness.app);
      await tester.pumpAndSettle();
      for (final kind in [LayerKind.room, LayerKind.receiveSheet]) {
        await harness.tapOpen(tester, kind);
        final route = ModalRoute.of(tester.element(find.text('layer-${kind.name}')))!;
        expect(route.transitionDuration, reduced ? Duration.zero : const Duration(milliseconds: 200));
        expect(route.reverseTransitionDuration, reduced ? Duration.zero : const Duration(milliseconds: 160));
      }
    });
  }

  testWidgets('NAVW-01 every non-root layer except setupStart has exactly one nav-close', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final spec in routeTable) {
      final harness = NavHarness(identity: !_isSetup(spec.kind));
      await tester.pumpWidget(harness.app);
      await tester.pumpAndSettle();
      if (_isSetup(spec.kind)) {
        // The setup flow starts on its first screen.
        expect(harness.controller.state.layers, [LayerKind.setupStart], reason: spec.token);
      }
      await harness.reach(tester, spec.kind);
      expect(harness.controller.state.layers.last, spec.kind, reason: spec.token);
      expect(
        find.bySemanticsIdentifier('nav-close'),
        spec.kind == LayerKind.setupStart ? findsNothing : findsOneWidget,
        reason: spec.token,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
    semantics.dispose();
  });

  Future<NavHarness> openSheet(WidgetTester tester) async {
    final harness = NavHarness();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();
    await harness.tapOpen(tester, LayerKind.offerSheet);
    expect(find.text('layer-offerSheet'), findsOneWidget);
    expect(harness.history.pushCalls, 1);
    return harness;
  }

  Future<void> expectClosedByBackOnce(WidgetTester tester, NavHarness harness) async {
    await tester.pumpAndSettle();
    expect(harness.history.backCalls, 1);
    expect(harness.controller.state.layers, isEmpty);
    expect(find.text('layer-offerSheet'), findsNothing);
  }

  testWidgets('NAVW-02 barrier tap, drag, Escape and the close button each end in one history back', (tester) async {
    final semantics = tester.ensureSemantics();

    var harness = await openSheet(tester);
    await tester.tapAt(const Offset(10, 10));
    await expectClosedByBackOnce(tester, harness);

    harness = await openSheet(tester);
    await tester.fling(find.text('layer-offerSheet'), const Offset(0, 400), 2000);
    await expectClosedByBackOnce(tester, harness);

    harness = await openSheet(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await expectClosedByBackOnce(tester, harness);

    harness = await openSheet(tester);
    await tester.tap(find.bySemanticsIdentifier('nav-close'));
    await expectClosedByBackOnce(tester, harness);

    semantics.dispose();
  });

  testWidgets('NAVW-03 closing the sending sheet does not cancel the send', (tester) async {
    final job = FakeSendJob();
    final harness = NavHarness(job: job);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    await harness.tapOpen(tester, LayerKind.room);
    await harness.tapOpen(tester, LayerKind.receiveSheet);
    expect(find.text('sending'), findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('nav-close'));
    await tester.pumpAndSettle();
    expect(harness.controller.state.layers, [LayerKind.room]);
    expect(find.text('sending'), findsNothing);
    expect(job.cancelCalls, 0);

    job.finish();
    await tester.pumpAndSettle();
    expect(job.cancelCalls, 0);
    expect(find.text('card-done'), findsOneWidget);
    semantics.dispose();
  });
}
