import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/app/root_tabs.dart';
import 'package:ilchon_features/board/audience_sheet.dart';
import 'package:ilchon_features/board/board_tab.dart';
import 'package:ilchon_features/board/offer_sheet.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';

final _l10n = lookupAppLocalizations(const Locale('ko'));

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
  final sendState = _Stream<OfferSendState>(const OfferSent());
  final posted = <OfferInput>[];
  final included = <PeerId>[];
  final excluded = <PeerId>[];
  final openedTrades = <(PeerId, String?)>[];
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
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> exclude(PeerId peer) async {
    excluded.add(peer);
    return const Ok(null);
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

Future<PeerFocus> _host(WidgetTester tester, _FakeCore core, Widget child) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final focus = PeerFocus();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<IlchonCore>.value(value: core),
        ChangeNotifierProvider<PeerFocus>.value(value: focus),
      ],
      child: IlchonApp.router(
        routerDelegate: _Delegate(child),
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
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
      expect(find.text(_l10n.boardViewersChoose), findsOneWidget);
      expect(find.text(_l10n.boardViewersCount(1)), findsNothing);
      expect(find.text('1'), findsNothing);
      core.audienceMap.set({_alice: true});
      await tester.pumpAndSettle();
      expect(find.text(_l10n.boardViewersChoose), findsNothing);
      expect(find.text(_l10n.boardViewersCount(1)), findsOneWidget);
      core.contactList.set([]);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.boardViewersAdd), findsOneWidget);
    });
  }

  testWidgets('zero pending rooms shows guidance instead of a sending count', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice')])
      ..audienceMap.set({_alice: false})
      ..mine.set(MyOfferView(offer: _notice(), postedAt: const Instant(1)))
      ..sendState.set(const OfferSending(0));
    await _host(tester, core, BoardTab(dispatch: (_) {}));
    expect(find.text(_l10n.boardViewersChoose), findsOneWidget);
    expect(find.text(_l10n.boardSendSending(1)), findsNothing);
    expect(find.text(_l10n.boardSendSending(0)), findsNothing);
    core.sendState.set(const OfferSent());
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardViewersChoose), findsOneWidget);
    expect(find.text(_l10n.boardSendSent), findsNothing);
  });

  testWidgets('the board lists what contacts offered and opens that contact room', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice')])
      ..received.set([ContactOfferView(peer: _alice, offer: _notice(), receivedAt: const Instant(2))]);
    final events = <NavEvent>[];
    final focus = await _host(tester, core, BoardTab(dispatch: events.add));
    expect(find.text(_l10n.boardMyEmpty), findsOneWidget);
    expect(find.text('₩50,000 · ${_l10n.boardMarket} +1%'), findsOneWidget);
    await tester.tap(find.textContaining('Alice'));
    await tester.pumpAndSettle();
    expect(focus.peer, _alice);
    expect(events.single, isA<TapOpen>().having((e) => e.kind, 'kind', LayerKind.room));
  });

  testWidgets('without contacts the board sends me to connect', (tester) async {
    final events = <NavEvent>[];
    await _host(tester, _FakeCore(), BoardTab(dispatch: events.add));
    await tester.tap(find.text(_l10n.boardConnectFirst));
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
    expect(find.text(_l10n.boardSendSending(2)), findsOneWidget);
    core.sendState.set(const OfferSent());
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardSendSent), findsOneWidget);
  });

  testWidgets('the home hub selects contacts and opens settings', (tester) async {
    final handle = tester.ensureSemantics();
    final events = <NavEvent>[];
    await _host(tester, _FakeCore(), RootTabs(tab: NavTab.board, dispatch: events.add, child: const SizedBox.expand()));
    await tester.tap(find.text(_l10n.homeTabContacts));
    expect(events.single, isA<TabSelect>().having((e) => e.tab, 'tab', NavTab.contacts));
    await tester.tap(find.bySemanticsLabel(_l10n.homeActionSettings));
    expect(events.last, isA<TapOpen>().having((e) => e.kind, 'kind', LayerKind.settings));
    handle.dispose();
  });

  testWidgets('the home hub names its actions and offers tab', (tester) async {
    final handle = tester.ensureSemantics();
    await _host(tester, _FakeCore(), RootTabs(tab: NavTab.board, dispatch: (_) {}, child: const SizedBox.expand()));
    expect(find.bySemanticsLabel(_l10n.homeActionConnect), findsWidgets);
    expect(find.bySemanticsLabel(_l10n.homeActionSettings), findsWidgets);
    expect(find.text(_l10n.homeTabOffers), findsOneWidget);
    handle.dispose();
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

  testWidgets('a failed trade selection reports a failure and does not open a room', (tester) async {
    final notice = _notice(side: Side.buy);
    final core = _FakeCore()
      ..contactList.set([_contact(_bob, 'Bob')])
      ..received.set([ContactOfferView(peer: _bob, offer: notice, receivedAt: const Instant(2))])
      ..openResult = const Err(CoreFailure.noTradeBasis);
    final events = <NavEvent>[];
    final focus = await _host(tester, core, BoardTab(dispatch: events.add));
    await tester.tap(find.text(_l10n.boardActionSell));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(core.openedTrades, [(_bob, notice.id)]);
    expect(events, isEmpty);
    expect(focus.peer, isNull);
    expect(focus.takeOpening(), isNull);
    expect(find.text(_l10n.roomReqErrRoom), findsOneWidget);
    await tester.pumpAndSettle();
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
    expect(find.text('50,000'), findsOneWidget);
    await tester.tap(find.text(_l10n.boardWithdraw));
    await tester.pumpAndSettle();
    expect(core.withdrawCalls, 0);
    await tester.tap(find.text(_l10n.boardWithdraw));
    await tester.pumpAndSettle();
    expect(core.withdrawCalls, 1);
    expect(events.single, isA<Close>());
  });

  testWidgets('the audience sheet switches contacts; a restored one starts off with its note', (tester) async {
    final core = _FakeCore()
      ..contactList.set([_contact(_alice, 'Alice'), _contact(_bob, 'Bob', restored: true)])
      ..audienceMap.set({_alice: true, _bob: false});
    await _host(tester, core, AudienceSheet(dispatch: (_) {}));
    expect(find.text(_l10n.audienceRestoredNote), findsOneWidget);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(core.excluded, [_alice]);
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    expect(core.included, [_bob]);
  });
}
