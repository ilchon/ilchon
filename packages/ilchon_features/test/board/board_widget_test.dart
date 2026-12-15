import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/app/root_tabs.dart';
import 'package:ilchon_features/board/audience_sheet.dart';
import 'package:ilchon_features/board/board_tab.dart';
import 'package:ilchon_features/board/offer_sheet.dart';
import 'package:ilchon_features/board/withdraw_dialog.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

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

const _alice = PeerId('aa');
const _bob = PeerId('bb');

ContactView _contact(PeerId peer, String name, {bool restored = false}) =>
    ContactView(peer: peer, name: name, since: const Instant(1700000000000), restored: restored);

final class _FakeCore implements IlchonCore {
  final relays = _Stream<int>(2);

  @override
  ViewStream<int> get openRelays => relays;

  final _relockDelay = _Stream(RelockDelay.fiveMinutes);

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) async {
    _relockDelay.set(delay);
    return const Ok(null);
  }

  final contactList = _Stream<List<ContactView>>([]);
  final mine = _Stream<MyOfferView?>(null);
  final received = _Stream<List<ContactOfferView>>([]);
  final audienceMap = _Stream<Map<PeerId, bool>>({});
  _Stream<Map<PeerId, bool>>? defaultAudienceMap;
  final sendState = _Stream<OfferSendState>(const OfferSent());
  final posted = <OfferInput>[];
  final included = <PeerId>[];
  final excluded = <PeerId>[];
  final openedTrades = <(PeerId, String?)>[];
  Result<void, IlchonFailure> audienceResult = const Ok(null);
  Result<void, CoreFailure> openResult = const Ok(null);
  Result<void, IlchonFailure> postResult = const Ok(null);
  Result<void, IlchonFailure> withdrawResult = const Ok(null);
  int withdrawCalls = 0;

  @override
  ViewStream<List<ContactView>> get contacts => contactList;
  @override
  ViewStream<MyOfferView?> get myOffer => mine;
  @override
  ViewStream<List<ContactOfferView>> get contactOffers => received;
  @override
  ViewStream<Map<PeerId, bool>> get audience => audienceMap;
  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => defaultAudienceMap ?? audienceMap;
  @override
  ViewStream<OfferSendState> get offerSendState => sendState;

  @override
  Future<Result<void, IlchonFailure>> postOffer(OfferInput input) async {
    posted.add(input);
    return postResult;
  }

  @override
  Future<Result<void, IlchonFailure>> withdrawOffer() async {
    withdrawCalls++;
    return withdrawResult;
  }

  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) async {
    openedTrades.add((peer, offerId));
    return openResult;
  }

  @override
  Future<Result<void, IlchonFailure>> include(PeerId peer) async {
    included.add(peer);
    return audienceResult;
  }

  @override
  Future<Result<void, IlchonFailure>> exclude(PeerId peer) async {
    excluded.add(peer);
    return audienceResult;
  }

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

Future<PeerFocus> _host(
  WidgetTester tester,
  _FakeCore core,
  Widget child, {
  Locale? locale,
  Clock? clock,
  ReferenceRates? rates,
  RateRefreshAction? refreshAction,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final focus = PeerFocus();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<IlchonCore>.value(value: core),
        ChangeNotifierProvider<PeerFocus>.value(value: focus),
        if (clock != null) Provider<Clock>.value(value: clock),
        if (rates != null) Provider<ReferenceRates>.value(value: rates),
        if (refreshAction != null) Provider<RateRefreshAction>.value(value: refreshAction),
      ],
      child: IlchonApp.router(
        locale: locale ?? const Locale('ko'),
        routerDelegate: _Delegate(child),
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: IlchonLocalizations.localizationsDelegates,
        supportedLocales: IlchonLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return focus;
}

OfferNotice _notice({Side side = Side.sell}) => OfferNotice(
  id: 'a' * 32,
  n: 1,
  side: side,
  currency: Currency.krw,
  amount: Money.fromMinor(50000)!,
  feePct: 1,
  methods: const {PayMethod.lightning, PayMethod.onchain},
  createdAt: const Instant(1),
);

void main() {
  for (final sheet in ['offer', 'audience']) {
    testWidgets('$sheet shows guidance for zero viewers and a count after selection', (tester) async {
      final core = _FakeCore()
        ..contactList.set([_contact(_alice, 'Alice')])
        ..audienceMap.set({_alice: false});
      await _host(tester, core, sheet == 'offer' ? OfferSheet(dispatch: (_) {}) : AudienceSheet(dispatch: (_) {}));
      expect(find.text(_l10n.boardChooseViewers), findsOneWidget);
      expect(find.text(_l10n.boardViewersCount(1)), findsNothing);
      expect(find.text('1'), findsNothing);
      core.audienceMap.set({_alice: true});
      await tester.pumpAndSettle();
      expect(find.text(_l10n.boardChooseViewers), findsNothing);
      expect(find.text(_l10n.boardViewersCount(1)), findsOneWidget);
      core.contactList.set([]);
      await tester.pumpAndSettle();
      expect(find.text(sheet == 'offer' ? _l10n.contactsConnect : _l10n.boardNoContacts), findsOneWidget);
    });
  }

  testWidgets('zero pending rooms shows guidance instead of a sending count', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice')])
      ..audienceMap.set({_alice: false})
      ..mine.set(MyOfferView(offer: _notice(), postedAt: const Instant(1)))
      ..sendState.set(const OfferSending(0));
    await _host(tester, core, BoardTab(dispatch: (_) {}));
    expect(find.text(_l10n.boardChooseViewers), findsOneWidget);
    expect(find.text(_l10n.boardSendSending(1)), findsNothing);
    expect(find.text(_l10n.boardSendSending(0)), findsNothing);
    core.sendState.set(const OfferSent());
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardChooseViewers), findsOneWidget);
    expect(find.text(_l10n.boardSendSent), findsNothing);
  });

  testWidgets('the board lists what contacts offered and opens that contact room', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice')])
      ..received.set([ContactOfferView(peer: _alice, offer: _notice(), receivedAt: const Instant(2))]);
    final events = <NavEvent>[];
    final focus = await _host(tester, core, BoardTab(dispatch: events.add));
    expect(find.text(_l10n.boardMyEmpty), findsOneWidget);
    expect(find.textContaining('₩50,000 · ${_l10n.boardMarket} +1%'), findsOneWidget);
    await tester.tap(find.ancestor(of: find.textContaining('Alice'), matching: find.byType(IlchonListRow)));
    await tester.pumpAndSettle();
    expect(core.openedTrades, [(_alice, _notice().id)]);
    expect(focus.takeOpening(), isNull);
    expect(focus.peer, _alice);
    expect(events.single, isA<TapOpen>().having((e) => e.kind, 'kind', LayerKind.room));
  });

  testWidgets('without contacts the board sends me to connect', (tester) async {
    final events = <NavEvent>[];
    await _host(tester, _FakeCore(), BoardTab(dispatch: events.add));
    expect(find.text(_l10n.shellBanner), findsOneWidget);
    expect(find.text(_l10n.boardZeroContactsTitle), findsOneWidget);
    expect(find.text(keepKoreanWords(_l10n.boardZeroContactsBody)), findsOneWidget);
    expect(find.text(_l10n.boardMine), findsNothing);
    expect(find.text(_l10n.boardReceivedTitle), findsNothing);
    expect(find.text(_l10n.boardFootnote), findsNothing);
    expect(find.byType(IlchonButton), findsOneWidget);
    expect(find.text('일촌 추가'), findsOneWidget);
    await tester.tap(find.text(_l10n.contactsConnect));
    await tester.pumpAndSettle();
    expect(events.single, isA<TapOpen>().having((e) => e.kind, 'kind', LayerKind.connect));
  });

  testWidgets('my posted offer shows how far sending got', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice')])
      ..mine.set(
        MyOfferView(
          offer: _notice(side: Side.buy),
          postedAt: const Instant(1),
        ),
      )
      ..sendState.set(const OfferSending(2));
    await _host(tester, core, BoardTab(dispatch: (_) {}));
    expect(find.textContaining('₩50,000'), findsOneWidget);
    expect(find.textContaining(_l10n.boardOptLightning), findsOneWidget);
    expect(find.textContaining(_l10n.boardOptOnchain), findsOneWidget);
    expect(find.textContaining('${_l10n.boardMarket} +1%'), findsOneWidget);
    expect(find.text(_l10n.boardFootnote), findsNothing);
    expect(find.text(_l10n.boardSendSending(2)), findsOneWidget);
    core.sendState.set(const OfferSent());
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardSendSent), findsOneWidget);
  });

  testWidgets('withdrawing from the card opens withdraw dialog and WithdrawDialog cancels, fails, or confirms', (
    tester,
  ) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice')])
      ..mine.set(MyOfferView(offer: _notice(), postedAt: const Instant(1)));
    final events = <NavEvent>[];
    await _host(tester, core, BoardTab(dispatch: events.add), clock: VirtualClock(const Instant(1 + 2 * 86400000)));
    expect(find.text(_l10n.boardEdit), findsNothing);
    expect(find.text(_l10n.boardExpiresDays(5)), findsOneWidget);
    await tester.tap(find.text(_l10n.boardWithdraw));
    await tester.pumpAndSettle();
    expect(events, [const TapOpen(LayerKind.withdrawDialog)]);

    final dialogEvents = <NavEvent>[];
    await _host(tester, core, WithdrawDialog(dispatch: dialogEvents.add));
    expect(find.text(_l10n.boardWithdrawBody), findsOneWidget);
    await tester.tap(find.text(_l10n.uiCancel));
    await tester.pumpAndSettle();
    expect(core.withdrawCalls, 0);
    expect(dialogEvents, [const Close(LayerKind.withdrawDialog)]);

    dialogEvents.clear();
    core.withdrawResult = const Err(IlchonFailure.notSaved);
    await tester.tap(find.descendant(of: find.byType(IlchonConfirmDialog), matching: find.text(_l10n.boardWithdraw)));
    await tester.pumpAndSettle();
    expect(core.withdrawCalls, 1);
    expect(find.text(keepKoreanWords(_l10n.boardWithdrawFailed)), findsOneWidget);
    expect(dialogEvents, isEmpty);

    core.withdrawResult = const Ok(null);
    await tester.tap(find.descendant(of: find.byType(IlchonConfirmDialog), matching: find.text(_l10n.boardWithdraw)));
    await tester.pumpAndSettle();
    expect(core.withdrawCalls, 2);
    expect(find.text(_l10n.boardWithdrawn), findsOneWidget);
    expect(dialogEvents, [const Close(LayerKind.withdrawDialog)]);
  });

  testWidgets('the home hub selects contacts and chats and opens settings', (tester) async {
    final handle = tester.ensureSemantics();
    final events = <NavEvent>[];
    await _host(tester, _FakeCore(), RootTabs(tab: NavTab.board, dispatch: events.add, child: const SizedBox.expand()));
    await tester.tap(find.text(_l10n.homeTabContacts));
    expect(events.single, isA<TabSelect>().having((e) => e.tab, 'tab', NavTab.contacts));
    await tester.tap(find.text(_l10n.homeTabChats));
    expect(events.last, isA<TabSelect>().having((e) => e.tab, 'tab', NavTab.chats));
    await tester.tap(find.bySemanticsLabel(_l10n.homeActionSettings));
    expect(events.last, isA<TapOpen>().having((e) => e.kind, 'kind', LayerKind.settings));
    handle.dispose();
  });

  testWidgets('the home hub names its actions and 3 bottom tabs', (tester) async {
    final handle = tester.ensureSemantics();
    await _host(tester, _FakeCore(), RootTabs(tab: NavTab.board, dispatch: (_) {}, child: const SizedBox.expand()));
    expect(_l10n.homeActionConnect, '일촌 추가');
    expect(find.bySemanticsLabel(_l10n.homeActionConnect), findsWidgets);
    expect(find.bySemanticsLabel(_l10n.homeActionSettings), findsWidgets);
    expect(find.text(_l10n.homeTabContacts), findsOneWidget);
    expect(find.text(_l10n.homeTabOffers), findsOneWidget);
    expect(find.text(_l10n.homeTabChats), findsOneWidget);
    handle.dispose();
  });

  testWidgets('home header hides relay indicator when connected and shows connecting badge at zero', (tester) async {
    final core = _FakeCore()..relays.set(2);
    await _host(tester, core, RootTabs(tab: NavTab.board, dispatch: (_) {}, child: const SizedBox.expand()));
    expect(find.text(_l10n.settingsRelayStatusConnecting), findsNothing);
    expect(find.text(_l10n.settingsRelayStatusConnected), findsNothing);

    core.relays.set(0);
    await tester.pump();
    expect(find.text(_l10n.settingsRelayStatusConnecting), findsOneWidget);

    core.relays.set(1);
    await tester.pump();
    expect(find.text(_l10n.settingsRelayStatusConnecting), findsNothing);
  });

  testWidgets('a received offer has an action that opens the room with an opening line ready', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice'), _contact(_bob, 'Bob')])
      ..received.set([
        ContactOfferView(peer: _alice, offer: _notice(), receivedAt: const Instant(2)),
        ContactOfferView(
          peer: _bob,
          offer: _notice(side: Side.buy),
          receivedAt: const Instant(2),
        ),
      ]);
    final events = <NavEvent>[];
    final focus = await _host(tester, core, BoardTab(dispatch: events.add));
    expect(find.text(_l10n.boardActionBuy), findsOneWidget);
    expect(find.text(_l10n.boardActionSell), findsOneWidget);
    await tester.tap(find.text(_l10n.boardActionBuy));
    await tester.pumpAndSettle();
    expect(core.openedTrades, [(_alice, _notice().id)]);
    expect(focus.peer, _alice);
    expect(events.single, isA<TapOpen>().having((e) => e.kind, 'kind', LayerKind.room));
    expect(focus.takeOpening(), _l10n.boardOpeningBuy('₩50,000'));
    expect(focus.takeOpening(), isNull);
  });

  for (final target in ['row', 'action']) {
    testWidgets('a failed trade selection from the $target reports a failure without opening a room', (tester) async {
      final notice = _notice(side: Side.buy);
      final core = _FakeCore()
        ..contactList.set([_contact(_bob, 'Bob')])
        ..received.set([ContactOfferView(peer: _bob, offer: notice, receivedAt: const Instant(2))])
        ..openResult = const Err(CoreFailure.noTradeBasis);
      final events = <NavEvent>[];
      final focus = await _host(tester, core, BoardTab(dispatch: events.add));
      await tester.tap(
        target == 'row'
            ? find.ancestor(of: find.textContaining('Bob'), matching: find.byType(IlchonListRow))
            : find.text(_l10n.boardActionSell),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(core.openedTrades, [(_bob, notice.id)]);
      expect(events, isEmpty);
      expect(focus.peer, isNull);
      expect(focus.takeOpening(), isNull);
      expect(find.text(_l10n.roomReqErrRoom), findsOneWidget);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('OfferSheet switches between KRW and sats without exposing USD and shows rate guards', (tester) async {
    final core = _FakeCore();
    var refreshed = 0;
    await _host(
      tester,
      core,
      OfferSheet(dispatch: (_) {}),
      rates: const ReferenceRates(
        {},
        snapshots: {Currency.krw: RateSnapshot(freshness: RateFreshness.stale, price: 100000000)},
      ),
      refreshAction: RateRefreshAction(() => refreshed++),
    );
    expect(find.text(_l10n.boardOptUSD), findsNothing);
    expect(find.text(_l10n.boardOptKRW), findsOneWidget);
    expect(find.text(_l10n.boardOptSats), findsOneWidget);
    expect(find.text(_l10n.boardRefStale), findsOneWidget);

    await tester.tap(find.text(_l10n.boardRateRetry));
    expect(refreshed, 1);

    await tester.tap(find.text(_l10n.boardOptSats));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.boardAddSats2));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardRefKrw('₩100,000')), findsOneWidget);
    await tester.tap(find.text(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();
    expect(core.posted.single.unit, OfferUnit.sats);
    expect(core.posted.single.currency, Currency.krw);
    expect(core.posted.single.amount.minor, 100000);
  });

  testWidgets('OfferSheet distinguishes loading vs unavailable rate states', (tester) async {
    await _host(tester, _FakeCore(), OfferSheet(dispatch: (_) {}), rates: const ReferenceRates.none(loading: true));
    expect(find.text(_l10n.boardRefLoading), findsOneWidget);
    await _host(tester, _FakeCore(), OfferSheet(dispatch: (_) {}), rates: const ReferenceRates.none());
    expect(find.text(_l10n.boardRefUnavailable), findsOneWidget);
  });

  testWidgets('amount and premium use numeric and decimal keyboards', (tester) async {
    await _host(tester, _FakeCore(), OfferSheet(dispatch: (_) {}));
    final fields = tester.widgetList<EditableText>(find.byType(EditableText)).toList();
    expect(fields.first.keyboardType, TextInputType.number);
    expect(fields.last.keyboardType, const TextInputType.numberWithOptions(decimal: true, signed: true));
  });

  testWidgets('taking my offer back still shows the sending state', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice')])
      ..sendState.set(const OfferSending(1));
    await _host(tester, core, BoardTab(dispatch: (_) {}));
    expect(find.text(_l10n.boardSendSending(1)), findsOneWidget);
  });

  testWidgets('an offer the core finds out of range says so', (tester) async {
    final core = _FakeCore()..postResult = const Err(IlchonFailure.invalidOffer);
    await _host(tester, core, OfferSheet(dispatch: (_) {}));
    await tester.enterText(find.byType(EditableText).first, '50000');
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardErrRange), findsOneWidget);
    expect(find.text(_l10n.boardPostFailed), findsNothing);
  });

  testWidgets('posting releases the amount field before closing over the board', (tester) async {
    late final FocusNode amountFocus;
    bool? focusedAtClose;
    await _host(
      tester,
      _FakeCore(),
      OfferSheet(
        dispatch: (event) {
          if (event is Close) focusedAtClose = amountFocus.hasFocus;
        },
      ),
    );
    tester.view.physicalSize = const Size(412, 784);
    amountFocus = tester.widget<EditableText>(find.byType(EditableText).first).focusNode;
    await tester.enterText(find.byType(EditableText).first, '100000');
    tester.view.viewInsets = const FakeViewPadding(bottom: 312);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    tester.semantics.tap(find.semantics.byLabel(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();
    expect(focusedAtClose, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('posting sends the typed offer and closes the sheet', (tester) async {
    final core = _FakeCore();
    final events = <NavEvent>[];
    await _host(tester, core, OfferSheet(dispatch: events.add));
    await tester.enterText(find.byType(EditableText).first, '50000');
    await tester.tap(find.text(_l10n.boardColSell).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();
    final input = core.posted.single;
    expect(input.side, Side.sell);
    expect(input.currency, Currency.krw);
    expect(input.amount.minor, 50000);
    expect(input.methods, {PayMethod.lightning, PayMethod.onchain});
    expect(events.single, isA<Close>().having((e) => e.kind, 'kind', LayerKind.offerSheet));
  });

  testWidgets('the post button waits for an amount and a failure shows its words', (tester) async {
    final core = _FakeCore()..postResult = const Err(IlchonFailure.notSaved);
    final events = <NavEvent>[];
    await _host(tester, core, OfferSheet(dispatch: events.add));
    await tester.tap(find.text(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();
    expect(core.posted, isEmpty);
    await tester.enterText(find.byType(EditableText).first, '1000');
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardPostFailed), findsOneWidget);
    expect(events, isEmpty);
  });

  testWidgets('an offer on show opens the sheet filled, and withdrawing asks first', (tester) async {
    final core = _FakeCore()..mine.set(MyOfferView(offer: _notice(), postedAt: const Instant(1)));
    final events = <NavEvent>[];
    await _host(tester, core, OfferSheet(dispatch: events.add));
    expect(find.text(_l10n.boardSheetEdit), findsOneWidget);
    expect(find.text(keepKoreanWords(_l10n.boardOfferEditNotice)), findsOneWidget);
    expect(find.text(_l10n.boardChangeWarn), findsNothing);
    expect(find.text(_l10n.boardMatchesKept), findsNothing);
    expect(find.text('50,000'), findsOneWidget);
    await tester.tap(find.text(_l10n.boardWithdraw));
    await tester.pumpAndSettle();
    expect(core.withdrawCalls, 0);
    await tester.tap(find.text(_l10n.boardWithdraw));
    await tester.pumpAndSettle();
    expect(core.withdrawCalls, 1);
    expect(events.single, isA<Close>());
  });

  testWidgets('the audience sheet switches contacts; a restored or current-excluded contact shows its note', (
    tester,
  ) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice'), _contact(_bob, 'Bob', restored: true)])
      ..mine.set(MyOfferView(offer: _notice(), postedAt: const Instant(1)))
      ..audienceMap.set({_alice: false, _bob: false})
      ..defaultAudienceMap = _Stream<Map<PeerId, bool>>({_alice: true, _bob: false});
    await _host(tester, core, AudienceSheet(dispatch: (_) {}));
    expect(find.text(_l10n.audienceImmediateNote), findsOneWidget);
    expect(find.text(_l10n.audienceRestoredNote), findsOneWidget);
    expect(find.text(_l10n.audienceExcludedCurrentNote), findsOneWidget);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(core.included, [_alice]);
    core.audienceMap.set({_alice: true, _bob: false});
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    expect(core.included, [_alice, _bob]);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(core.excluded, [_alice]);
  });

  testWidgets('a sharing failure stays on that row and retains the actual switch value', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice'), _contact(_bob, 'Bob')])
      ..audienceResult = const Err(IlchonFailure.notSaved);
    await _host(tester, core, AudienceSheet(dispatch: (_) {}));
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    final row = find.ancestor(of: find.text('Alice'), matching: find.byType(IlchonListRow));
    expect(find.descendant(of: row, matching: find.text(_l10n.audienceFailed)), findsOneWidget);
    expect(tester.widget<IlchonToggle>(find.byType(IlchonToggle).first).value, isTrue);
    core.audienceResult = const Ok(null);
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.audienceFailed), findsOneWidget);
    await tester.tap(find.text('Alice'));
    core.audienceMap.set({_alice: false});
    await tester.pumpAndSettle();
    expect(find.text(_l10n.audienceFailed), findsNothing);
    expect(tester.widget<IlchonToggle>(find.byType(IlchonToggle).first).value, isFalse);
  });
}
