import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/room/done_sheet.dart';
import 'package:ilchon_features/room/payment_card.dart';
import 'package:ilchon_features/room/receive_sheet.dart';
import 'package:ilchon_features/room/room_screen.dart';
import 'package:ilchon_features/room/room_view_models.dart' show DoneStage, doneProgressOf, roomChatMax;
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

final _l10n = lookupIlchonLocalizations(const Locale('ko'));

const _peer = PeerId('aa');
const _contact = ContactView(peer: _peer, name: 'Mina', since: Instant(0));
const _address = 'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4';

/// The BOLT11 specification's 2500 u example: valid, mainnet, and long expired.
const _oldInvoice =
    'lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq'
    '5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7enxv4jsxqzpu9qrsgquk0rl77nj30yxdy8j9vdx85fkpmdla2087ne0xh'
    '8nhedh8w27kyke0lp53ut353s06fv3qfegext0eh0ymjpf39tuven09sam30g4vgpfna3rh';

const _amountlessInvoice =
    'lnbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwz'
    'qfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgq357wnc'
    '5r2ueh7ck6q93dj32dlqnls087fxdwk8qakdyafkq3yap9us6v52vjjsrvywa6rt52cm9r9zqt8r2t7mlcwspyetp5h2tztugp9l'
    'fyql';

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

/// Only what the room reads and sends; any other member is a test error.
final class _FakeCore implements IlchonCore {
  final _relockDelay = _Stream(RelockDelay.fiveMinutes);

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) async {
    _relockDelay.set(delay);
    return const Ok(null);
  }

  _FakeCore(
    List<RoomLine> entries, {
    OfferNotice? theirOffer,
    OfferNotice? myOffer,
    bool selectTheirs = true,
    ({OfferNotice offer, Side mySide, bool paymentAvailable})? basis,
    ({String lineId, int part})? paymentCard,
  }) : room = _Stream(
         TradeView(
           peer: _contact,
           entries: entries,
           theirOffer: theirOffer,
           myOffer: myOffer,
           basis:
               basis ??
               (!selectTheirs || theirOffer == null
                   ? null
                   : (offer: theirOffer, mySide: Side.buy, paymentAvailable: true)),
           paymentCard: paymentCard,
         ),
       );

  final _Stream<TradeView?> room;
  @override
  final _Stream<List<ContactView>> contacts = _Stream([_contact]);
  final selections = <String?>[];
  Completer<void>? sending;
  final sent = <String>[];
  final retried = <String>[];
  final done = <int>[];
  IlchonFailure? sendFailure;
  IlchonFailure? doneFailure;

  TradeView get _trade => room.current!;

  void add(RoomLine line) => room.set(
    TradeView(
      peer: _trade.peer,
      entries: [..._trade.entries, line],
      theirOffer: _trade.theirOffer,
      myOffer: _trade.myOffer,
      basis: _trade.basis,
      paymentCard: _trade.paymentCard,
    ),
  );

  @override
  ViewStream<TradeView?> tradeView(PeerId peer) => room;

  @override
  Future<Result<void, IlchonFailure>> sendChat(PeerId peer, String text) async {
    sent.add(text);
    if (sending != null) await sending!.future;
    final failure = sendFailure;
    return failure == null ? const Ok(null) : Err(failure);
  }

  @override
  Future<Result<void, IlchonFailure>> retryChat(PeerId peer, String entryId) async {
    retried.add(entryId);
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> markDone(PeerId peer, Money amount, {OfferUnit? unit}) async {
    done.add(amount.minor);
    final failure = doneFailure;
    return failure == null ? const Ok(null) : Err(failure);
  }

  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) async {
    selections.add(offerId);
    final mine = offerId == null;
    final offer = mine ? _trade.myOffer! : _trade.theirOffer!;
    room.set(
      TradeView(
        peer: _trade.peer,
        entries: _trade.entries,
        myOffer: _trade.myOffer,
        theirOffer: _trade.theirOffer,
        basis: (offer: offer, mySide: mine ? Side.sell : Side.buy, paymentAvailable: true),
      ),
    );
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

Future<ValueNotifier<ReferenceRates>> _host(
  WidgetTester tester,
  _FakeCore core,
  Widget child, {
  RoomDrafts? drafts,
  PeerFocus? peerFocus,
  double width = 390,
  ReferenceRates rates = const ReferenceRates({Currency.krw: 100000000}),
  Instant? now,
  IlchonThemeMode themeMode = IlchonThemeMode.light,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final focus = (peerFocus ?? PeerFocus())..choose(_peer);
  final prices = ValueNotifier(rates);
  addTearDown(prices.dispose);
  await tester.pumpWidget(
    ValueListenableBuilder(
      valueListenable: prices,
      builder: (_, value, app) => Provider<ReferenceRates>.value(value: value, child: app),
      child: MultiProvider(
        providers: [
          Provider<IlchonCore>.value(value: core),
          Provider<Clock>.value(value: VirtualClock(now ?? Instant(DateTime.utc(2026, 12, 8).millisecondsSinceEpoch))),
          ChangeNotifierProvider<PeerFocus>.value(value: focus),
          Provider<RoomDrafts>.value(value: drafts ?? RoomDrafts()),
        ],
        child: IlchonApp.router(
          locale: const Locale('ko'),
          routerDelegate: _Delegate(child),
          routeInformationParser: const IlchonRouteParser(),
          localizationsDelegates: IlchonLocalizations.localizationsDelegates,
          supportedLocales: IlchonLocalizations.supportedLocales,
          themeMode: themeMode,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return prices;
}

ChatLine _chat(String id, String text, {bool mine = false, Delivery? delivery}) =>
    ChatLine(id: id, at: const Instant(1), mine: mine, text: text, delivery: mine ? (delivery ?? Delivery.sent) : null);

OfferNotice _offer({
  int minor = 500000,
  double feePct = 0,
  Currency currency = Currency.krw,
  OfferUnit unit = OfferUnit.fiat,
  Set<PayMethod> methods = const {PayMethod.lightning, PayMethod.onchain},
}) => OfferNotice(
  id: (currency == Currency.krw ? '0' : '1') * 32,
  n: 1,
  side: Side.sell,
  currency: currency,
  amount: Money.fromMinor(minor)!,
  feePct: feePct,
  methods: methods,
  createdAt: const Instant(1),
  unit: unit,
);

DoneLine _done(
  String id, {
  required bool mine,
  required bool isForCurrentTrade,
  int minor = 5000,
  Currency currency = Currency.krw,
  OfferUnit unit = OfferUnit.fiat,
}) => DoneLine(
  id: id,
  at: const Instant(2),
  mine: mine,
  amount: Money.fromMinor(minor)!,
  currency: currency,
  unit: unit,
  isForCurrentTrade: isForCurrentTrade,
);

Finder _field(int index) => find.byType(EditableText).at(index);

void main() {
  testWidgets('an expired invoice in chat is a card with the expired warning', (tester) async {
    final core = _FakeCore([_chat('1', 'here you go $_oldInvoice')]);
    await _host(tester, core, RoomScreen(dispatch: (_) {}, copy: (_) async => true));
    expect(find.text('here you go'), findsOneWidget);
    expect(find.text(_l10n.roomInvLabel), findsOneWidget);
    expect(find.text(_l10n.roomInvIssueExpired), findsOneWidget);
    expect(find.text(_l10n.roomInvExpired), findsOneWidget);
  });

  testWidgets('a failed line of mine is retried by tapping its status', (tester) async {
    final core = _FakeCore([_chat('7', 'hello', mine: true, delivery: Delivery.failed)]);
    await _host(tester, core, RoomScreen(dispatch: (_) {}, copy: (_) async => true));
    await tester.tap(find.text(_l10n.roomStatusFailed));
    await tester.pumpAndSettle();
    expect(core.retried, ['7']);
  });

  testWidgets('a done line is a system line and the actions open the two sheets', (tester) async {
    final core = _FakeCore([_done('d', mine: false, isForCurrentTrade: true)], theirOffer: _offer());
    final events = <NavEvent>[];
    await _host(tester, core, RoomScreen(dispatch: events.add, copy: (_) async => true));
    expect(find.text(_l10n.roomSysDoneTheirs(formatMoney(5000, Currency.krw))), findsOneWidget);
    await tester.tap(find.text(_l10n.roomBuyInvoice));
    await tester.tap(find.text(_l10n.roomDoneApply(formatMoney(5000, Currency.krw))));
    expect(events, [const TapOpen(LayerKind.receiveSheet), const TapOpen(LayerKind.doneSheet)]);
  });

  testWidgets('the done button and banner follow the marks', (tester) async {
    final core = _FakeCore([], theirOffer: _offer());
    await _host(tester, core, RoomScreen(dispatch: (_) {}, copy: (_) async => true));
    expect(find.text(_l10n.roomMarkDone), findsOneWidget);
    expect(find.text(_l10n.roomDoneWaitingStatus(formatMoney(5000, Currency.krw))), findsNothing);

    core.add(_done('m', mine: true, isForCurrentTrade: true));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneWaitingStatus(formatMoney(5000, Currency.krw))), findsOneWidget);
    expect(find.text(_l10n.roomMarkDone), findsNothing);

    core.add(_done('t', mine: false, isForCurrentTrade: true));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneCompleted), findsOneWidget);
    expect(find.text(_l10n.roomDoneWaitingStatus(formatMoney(5000, Currency.krw))), findsNothing);
  });

  testWidgets('a new trade in the same room has its own done button and banner', (tester) async {
    final core = _FakeCore([
      _done('old-mine', mine: true, isForCurrentTrade: true),
      _done('old-theirs', mine: false, isForCurrentTrade: true),
    ]);
    final events = <NavEvent>[];
    await _host(tester, core, RoomScreen(dispatch: events.add, copy: (_) async => true));
    expect(find.text(_l10n.roomDoneCompleted), findsOneWidget);

    core.room.set(
      TradeView(
        peer: core.room.current!.peer,
        entries: [
          _done('old-mine', mine: true, isForCurrentTrade: false),
          _done('old-theirs', mine: false, isForCurrentTrade: false),
        ],
        theirOffer: _offer(minor: 120000),
        basis: (offer: _offer(minor: 120000), mySide: Side.buy, paymentAvailable: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneCompleted), findsNothing);
    expect(find.text(_l10n.roomSysDoneTheirs(formatMoney(5000, Currency.krw))), findsOneWidget);
    await tester.tap(find.text(_l10n.roomMarkDone));
    expect(events, [const TapOpen(LayerKind.doneSheet)]);

    core.add(_done('new-mine', mine: true, isForCurrentTrade: true, minor: 20000));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneWaitingStatus(formatMoney(20000, Currency.krw))), findsOneWidget);
    expect(find.text(_l10n.roomDoneCompleted), findsNothing);

    core.add(_done('new-theirs', mine: false, isForCurrentTrade: true, minor: 20000));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneCompleted), findsOneWidget);
    expect(find.text(_l10n.roomDoneWaitingStatus(formatMoney(20000, Currency.krw))), findsNothing);
  });

  testWidgets('a seller without a basis after full completion sees both marks but no actions', (tester) async {
    const fullAmount = 5000;
    final displayAmount = formatMoney(fullAmount, Currency.krw);
    final offer = _offer(minor: fullAmount);
    final core = _FakeCore(
      [_done('buyer', mine: false, isForCurrentTrade: true, minor: fullAmount)],
      myOffer: offer,
      basis: (offer: offer, mySide: Side.sell, paymentAvailable: true),
    );
    final events = <NavEvent>[];
    await _host(tester, core, RoomScreen(dispatch: events.add, copy: (_) async => true));
    expect(find.text(_l10n.roomDoneApply(displayAmount)), findsOneWidget);

    core.room.set(
      TradeView(
        peer: core.room.current!.peer,
        entries: [
          _done('buyer', mine: false, isForCurrentTrade: false, minor: fullAmount),
          _done('seller', mine: true, isForCurrentTrade: false, minor: fullAmount),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_l10n.roomSysDoneTheirs(displayAmount)), findsOneWidget);
    expect(find.text(_l10n.roomSysDoneMine(displayAmount)), findsOneWidget);
    expect(find.text(_l10n.roomDoneWaitingStatus(formatMoney(5000, Currency.krw))), findsNothing);
    expect(find.text(_l10n.roomDoneCompleted), findsNothing);
    expect(find.text(_l10n.roomDoneApply(displayAmount)), findsNothing);
    expect(find.text(_l10n.roomMarkDone), findsNothing);
    expect(find.text(_l10n.roomBuyInvoice), findsNothing);
    expect(events, isEmpty);
  });

  testWidgets('different amounts warn instead of announcing completion', (tester) async {
    final core = _FakeCore([
      _done('a', mine: true, isForCurrentTrade: true),
      _done('b', mine: false, isForCurrentTrade: true, minor: 6000),
    ], theirOffer: _offer());
    await _host(tester, core, RoomScreen(dispatch: (_) {}));
    final warning = _l10n.roomDoneMismatchStatus(formatMoney(5000, Currency.krw), formatMoney(6000, Currency.krw));
    expect(find.text(warning), findsOneWidget);
    expect(find.text(_l10n.roomDoneCompleted), findsNothing);
    expect(find.text(_l10n.roomMarkDone), findsNothing);
  });

  for (final mine in [false, true]) {
    testWidgets('selects the ${mine ? "local" : "received"} offer from a room without a basis', (tester) async {
      final theirs = _offer(currency: Currency.usd, methods: {PayMethod.onchain});
      final core = _FakeCore([], theirOffer: theirs, myOffer: _offer(), selectTheirs: false);
      await _host(tester, core, RoomScreen(dispatch: (_) {}));
      expect(find.text(keepKoreanWords(_l10n.roomNoBasisHint)), findsOneWidget);
      expect(find.text(_l10n.roomMarkDone), findsNothing);
      expect(find.text(_l10n.roomBuyInvoice), findsNothing);
      await tester.tap(find.text(mine ? _l10n.roomSelectOfferMine : _l10n.roomSelectOfferTheirs));
      await tester.pumpAndSettle();
      expect(core.selections, [mine ? null : theirs.id]);
      expect(find.text(keepKoreanWords(_l10n.roomNoBasisHint)), findsNothing);
      expect(find.text(mine ? _l10n.roomRoleSeller : _l10n.roomRoleBuyer), findsOneWidget);
      expect(find.text(keepKoreanWords(mine ? _l10n.roomEmptyEither : _l10n.roomEmptyOnchain)), findsOneWidget);
      expect(find.text(_l10n.roomMarkDone), findsOneWidget);
      expect(find.text(_l10n.roomBuyInvoice), mine ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('a buyer without payment availability sees only the done action', (tester) async {
    final offer = _offer(methods: {PayMethod.lightning});
    final core = _FakeCore([], theirOffer: offer, basis: (offer: offer, mySide: Side.buy, paymentAvailable: false));
    await _host(tester, core, RoomScreen(dispatch: (_) {}));
    expect(find.text(_l10n.roomNeutralHint), findsNothing);
    expect(find.text(keepKoreanWords(_l10n.roomEmptyBody)), findsOneWidget);
    expect(find.textContaining(_l10n.boardOptLightning), findsOneWidget);
    expect(find.textContaining(formatMoney(offer.amount.minor, offer.currency)), findsOneWidget);
    expect(find.text(_l10n.roomBuyInvoice), findsNothing);
    expect(find.text(_l10n.roomMarkDone), findsOneWidget);
  });

  testWidgets('opening a room and receiving a new incoming line both clear unread state', (tester) async {
    final focus = PeerFocus();
    final core = _FakeCore([_chat('incoming', 'hello'), _chat('outgoing', 'hi', mine: true)]);
    expect(focus.hasUnread(_peer, 'incoming'), isTrue);
    await _host(tester, core, RoomScreen(dispatch: (_) {}), peerFocus: focus);
    expect(focus.hasUnread(_peer, 'incoming'), isFalse);
    core.add(_chat('next', 'again'));
    await tester.pump();
    expect(focus.hasUnread(_peer, 'next'), isFalse);
  });

  testWidgets('a pending room becomes unavailable when the contact is removed', (tester) async {
    final core = _FakeCore([]);
    final events = <NavEvent>[];
    await _host(tester, core, RoomScreen(dispatch: events.add));
    core.room.set(null);
    await tester.pump();
    expect(find.text(keepKoreanWords(_l10n.roomOpeningLoading)), findsOneWidget);
    expect(find.text(_l10n.roomUnnamed), findsNothing);
    core.contacts.set([]);
    await tester.pumpAndSettle();
    expect(find.text(keepKoreanWords(_l10n.roomUnavailableBody)), findsOneWidget);
    expect(find.byType(IlchonSpinner), findsNothing);
    await tester.tap(find.text(_l10n.lockBack));
    expect(events, [const Close(LayerKind.room)]);
  });

  testWidgets('the prefilled greeting stays a draft and a pending send preserves newer text', (tester) async {
    final focus = PeerFocus()..prefillOpening('hello');
    final drafts = RoomDrafts();
    final pending = Completer<void>();
    final core = _FakeCore([])..sending = pending;
    await _host(
      tester,
      core,
      RoomScreen(dispatch: (_) {}),
      peerFocus: focus,
      drafts: drafts,
    );
    expect(find.text(keepKoreanWords(_l10n.roomDraftHint)), findsOneWidget);
    final input = tester.widget<EditableText>(_field(0));
    expect(input.minLines, 1);
    expect(input.maxLines, 4);
    await tester.tap(find.text(_l10n.roomSend));
    await tester.pump();
    expect(core.sent, ['hello']);
    await tester.enterText(_field(0), 'next\nline');
    await tester.pump();
    expect(find.text(keepKoreanWords(_l10n.roomDraftHint)), findsNothing);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('next\nline'), findsOneWidget);
    expect(drafts.of(_peer), 'next\nline');
  });

  testWidgets('the composer sends text and a failure is shown', (tester) async {
    final core = _FakeCore([])..sendFailure = IlchonFailure.tooLong;
    await _host(tester, core, RoomScreen(dispatch: (_) {}, copy: (_) async => true));
    await tester.enterText(find.byType(EditableText), 'hi');
    await tester.tap(find.text(_l10n.roomSend));
    await tester.pumpAndSettle();
    expect(core.sent, ['hi']);
    expect(find.text(_l10n.roomTooLong(roomChatMax)), findsOneWidget);
  });

  testWidgets('a draft survives leaving the room and is gone once sent', (tester) async {
    final drafts = RoomDrafts();
    final core = _FakeCore([]);
    await _host(
      tester,
      core,
      RoomScreen(dispatch: (_) {}, copy: (_) async => true),
      drafts: drafts,
    );
    await tester.enterText(find.byType(EditableText), 'half a thought');
    await tester.pumpWidget(const SizedBox());

    await _host(
      tester,
      core,
      RoomScreen(dispatch: (_) {}, copy: (_) async => true),
      drafts: drafts,
    );
    expect(find.text('half a thought'), findsOneWidget);

    await tester.tap(find.text(_l10n.roomSend));
    await tester.pumpAndSettle();
    expect(core.sent, ['half a thought']);
    expect(drafts.of(_peer), isEmpty);
  });

  testWidgets('a wallet handoff leaves the copy guidance hidden and the invoice copy available', (tester) async {
    final core = _FakeCore(
      [_chat('1', _oldInvoice)],
      basis: (offer: _offer(), mySide: Side.sell, paymentAvailable: true),
      paymentCard: (lineId: '1', part: 0),
    );
    final opened = <String>[];
    final handoff = Completer<bool>();
    final copied = <String>[];
    await _host(
      tester,
      core,
      RoomScreen(
        dispatch: (_) {},
        openLink: (uri) {
          opened.add(uri);
          return handoff.future;
        },
        copy: (text) async {
          copied.add(text);
          return true;
        },
      ),
      now: Instant((decodeInvoice(_oldInvoice)!.expiresAt - 3600) * 1000),
    );
    await tester.tap(find.text(_l10n.roomInvOpenWallet));
    await tester.pump();
    expect(opened, ['lightning:$_oldInvoice']);
    expect(find.text(keepKoreanWords(_l10n.roomInvOpenHint)), findsNothing);
    expect(find.text(_l10n.roomWalletOpenUncertain), findsNothing);
    // Pump an extra frame before the handoff completes to verify no premature error banner appears.
    await tester.pump();
    handoff.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomWalletOpenUncertain), findsNothing);
    expect(find.text(keepKoreanWords(_l10n.roomInvOpenHint)), findsNothing);
    expect(copied, isEmpty);

    await tester.tap(find.text(_l10n.roomCopy));
    await tester.pumpAndSettle();
    expect(copied, [_oldInvoice]);
    expect(find.text(_l10n.roomCopied), findsOneWidget);
  });

  testWidgets('a failed wallet open shows copy guidance and offers the same payment link', (tester) async {
    const link = 'bitcoin:$_address?amount=0.001';
    final core = _FakeCore(
      [_chat('1', link)],
      basis: (offer: _offer(), mySide: Side.sell, paymentAvailable: true),
      paymentCard: (lineId: '1', part: 0),
    );
    final opened = <String>[];
    final handoff = Completer<bool>();
    final copied = <String>[];
    await _host(
      tester,
      core,
      RoomScreen(
        dispatch: (_) {},
        openLink: (uri) {
          opened.add(uri);
          return handoff.future;
        },
        copy: (text) async {
          copied.add(text);
          return true;
        },
      ),
    );
    await tester.tap(find.text(_l10n.roomInvOpenWallet));
    await tester.pump();
    expect(opened, [link]);
    expect(find.text(_l10n.roomWalletOpenUncertain), findsNothing);
    expect(find.text(keepKoreanWords(_l10n.roomInvOpenHintOnchain)), findsNothing);

    handoff.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomWalletOpenUncertain), findsOneWidget);
    expect(find.text(keepKoreanWords(_l10n.roomInvOpenHintOnchain)), findsOneWidget);
    expect(copied, isEmpty);

    await tester.tap(find.text(_l10n.roomCopyLink));
    await tester.pumpAndSettle();
    expect(copied, [link]);
    expect(find.text(_l10n.roomCopied), findsOneWidget);

    await tester.tap(find.text(_l10n.roomCopyAddressOnly));
    await tester.pumpAndSettle();
    expect(copied, [link, _address]);
    expect(find.text(_l10n.roomCopied), findsOneWidget);
    await tester.tap(find.text(_l10n.roomWalletRetryOpen));
    await tester.pumpAndSettle();
    expect(opened, [link, link]);
  });

  testWidgets('launchPayment receives PaymentRequest directly and takes precedence over openLink', (tester) async {
    const link = 'bitcoin:$_address?amount=0.001';
    final core = _FakeCore(
      [_chat('1', link)],
      basis: (offer: _offer(), mySide: Side.sell, paymentAvailable: true),
      paymentCard: (lineId: '1', part: 0),
    );
    final launched = <PaymentRequest>[];
    final legacyLinks = <String>[];
    await _host(
      tester,
      core,
      RoomScreen(
        dispatch: (_) {},
        openLink: (uri) async {
          legacyLinks.add(uri);
          return true;
        },
        launchPayment: (request) async {
          launched.add(request);
          return true;
        },
      ),
    );

    await tester.tap(find.text(_l10n.roomInvOpenWallet));
    await tester.pumpAndSettle();

    expect(legacyLinks, isEmpty);
    expect(launched, hasLength(1));
    expect(launched.single, isA<OnchainPaymentRequest>());
    expect(walletLinkOf(launched.single), link);
  });

  testWidgets('PaymentCard keeps container group semantics separate from nested copy container button', (tester) async {
    final handle = tester.ensureSemantics();
    const link = 'bitcoin:$_address?amount=0.001';
    final core = _FakeCore(
      [_chat('1', link)],
      basis: (offer: _offer(), mySide: Side.sell, paymentAvailable: true),
      paymentCard: (lineId: '1', part: 0),
    );
    await _host(tester, core, RoomScreen(dispatch: (_) {}, openLink: (_) async => true, copy: (_) async => true));

    final cardSemantics = tester.getSemantics(find.byType(PaymentCard));
    expect(cardSemantics.flagsCollection.isButton, isFalse);
    expect(cardSemantics.label, startsWith(_l10n.roomOnchainLabel));
    final copySemantics = tester.getSemantics(find.bySemanticsLabel(_l10n.roomCopyAddressOnly));
    expect(copySemantics.flagsCollection.isButton, isTrue);
    handle.dispose();
  });

  testWidgets('only the active received card can open a wallet and uses the selected offer for its warning', (
    tester,
  ) async {
    const link = 'bitcoin:$_address?amount=0.002';
    final own = _offer(minor: 500000);
    final selected = _offer(currency: Currency.usd, minor: 10000);
    final core = _FakeCore(
      [_chat('older', link), _chat('mine', link, mine: true), _chat('latest', link)],
      myOffer: own,
      theirOffer: selected,
      basis: (offer: selected, mySide: Side.sell, paymentAvailable: true),
      paymentCard: (lineId: 'latest', part: 0),
    );
    final opened = <String>[];
    final rates = await _host(
      tester,
      core,
      RoomScreen(
        dispatch: (_) {},
        openLink: (link) async {
          opened.add(link);
          return true;
        },
      ),
      rates: const ReferenceRates({Currency.krw: 100000000, Currency.usd: 100000}),
    );
    expect(find.text(_l10n.roomInvIssueOverOnchain), findsOneWidget);
    final button = find.text(_l10n.roomInvOpenWallet);
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(opened, [link]);

    rates.value = const ReferenceRates({Currency.krw: 100000000, Currency.usd: 25000});
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomInvIssueDifferentAmount), findsOneWidget);
    expect(find.text(_l10n.roomInvIssueOverOnchain), findsNothing);

    core.room.set(TradeView(peer: core._trade.peer, entries: core._trade.entries));
    await tester.pumpAndSettle();
    expect(button, findsNothing);
  });

  testWidgets('an expired current invoice shows its warnings, without offering a wallet link', (tester) async {
    final core = _FakeCore(
      [_chat('expired', _oldInvoice)],
      basis: (offer: _offer(minor: 10000), mySide: Side.sell, paymentAvailable: true),
      paymentCard: (lineId: 'expired', part: 0),
    );
    await _host(tester, core, RoomScreen(dispatch: (_) {}, openLink: (_) async => true));
    expect(find.text(_l10n.roomInvIssueExpired), findsOneWidget);
    expect(find.text(_l10n.roomInvIssueOver), findsOneWidget);
    expect(find.text(_l10n.roomInvOpenWallet), findsNothing);
  });

  testWidgets('the buyer can copy the current address they sent without opening a wallet', (tester) async {
    final core = _FakeCore(
      [_chat('mine', 'bitcoin:$_address?amount=0.001', mine: true)],
      basis: (offer: _offer(), mySide: Side.buy, paymentAvailable: true),
      paymentCard: (lineId: 'mine', part: 0),
    );
    final copied = <String>[];
    await _host(
      tester,
      core,
      RoomScreen(
        dispatch: (_) {},
        copy: (text) async {
          copied.add(text);
          return true;
        },
      ),
    );
    expect(find.text(_l10n.roomInvOpenWallet), findsNothing);
    await tester.tap(find.text(_l10n.roomCopyAddressOnly));
    await tester.pumpAndSettle();
    expect(copied, [_address]);
  });

  group('the request sheet', () {
    for (final onchain in [true, false]) {
      testWidgets('a single allowed method guides input and places mismatches on the address ($onchain)', (
        tester,
      ) async {
        final offer = _offer(methods: {onchain ? PayMethod.onchain : PayMethod.lightning});
        final core = _FakeCore([], theirOffer: offer);
        await _host(tester, core, ReceiveSheet(dispatch: (_) {}));
        final prompt = onchain ? _l10n.roomReceivePromptOnchain : _l10n.roomReceivePromptLightning;
        expect(find.text(prompt), findsOneWidget);
        await tester.enterText(find.byType(EditableText).last, onchain ? _oldInvoice : _address);
        await tester.pumpAndSettle();
        final address = tester.widget<IlchonTextField>(find.byType(IlchonTextField).last);
        expect(address.label, _l10n.roomReqAddressLabel);
        expect(
          address.errorText,
          onchain ? _l10n.roomReceiveMethodMismatchOnchain : _l10n.roomReceiveMethodMismatchLightning,
        );
        expect(find.text(_l10n.roomReqChanged), findsNothing);
        await tester.tap(find.text(_l10n.roomReqSend));
        expect(core.sent, isEmpty);
      });
    }

    for (final invoice in [true, false]) {
      testWidgets('embedded amounts override the manual field and hide the preset ($invoice)', (tester) async {
        final core = _FakeCore([], theirOffer: _offer());
        final request = invoice ? _oldInvoice : 'bitcoin:$_address?amount=0.001';
        await _host(
          tester,
          core,
          ReceiveSheet(dispatch: (_) {}),
          now: Instant((decodeInvoice(_oldInvoice)!.expiresAt - 3600) * 1000),
        );
        expect(find.text(_l10n.roomReceivePromptBoth), findsOneWidget);
        expect(core.sent, isEmpty);
        expect(tester.widget<IlchonTextField>(find.byType(IlchonTextField).first).kind, IlchonTextFieldKind.number);
        await tester.enterText(_field(0), '1000');
        await tester.enterText(_field(1), request);
        await tester.pumpAndSettle();
        expect(find.byType(EditableText), findsOneWidget);
        expect(find.text(_l10n.roomReqPreset(formatMoney(500000, Currency.krw))), findsNothing);
        expect(find.text(keepKoreanWords(_l10n.roomReceiveEmbeddedAmount)), findsOneWidget);
        await tester.tap(find.text(_l10n.roomReqSend));
        await tester.pumpAndSettle();
        expect(core.sent, [request]);
      });
    }

    testWidgets('only an amountless on-chain address can use the earlier manual amount', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      await _host(
        tester,
        core,
        ReceiveSheet(dispatch: (_) {}),
        now: Instant((decodeInvoice(_amountlessInvoice)!.expiresAt - 600) * 1000),
      );
      await tester.enterText(_field(0), '1000');
      await tester.enterText(_field(1), _amountlessInvoice);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsOneWidget);
      expect(find.text(keepKoreanWords(_l10n.roomReceiveEmbeddedAmount)), findsNothing);
      expect(find.text(_l10n.roomInvIssueNoAmount), findsOneWidget);
      await tester.enterText(_field(0), _address);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsNWidgets(2));
      expect(find.text(_l10n.roomReqSats('1,000')), findsOneWidget);
      await tester.tap(find.text(_l10n.roomReqSend));
      await tester.pumpAndSettle();
      expect(core.sent, ['bitcoin:$_address?amount=0.00001']);
    });

    final cases = <String, ({String input, String Function() message})>{
      'not an address': (input: 'hello there', message: () => _l10n.roomReqErrBadAddress),
      'a lightning address that is not an invoice': (
        input: 'lnurl1dp68gurn8ghj7',
        message: () => _l10n.roomReqErrAddrLightning,
      ),
      'a broken invoice': (input: 'lnbc1notaninvoice', message: () => _l10n.roomPasteInvalid),
      'a testnet address': (
        input: 'tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx',
        message: () => _l10n.roomReqErrAddrTestnet,
      ),
      'a mistyped address': (
        input: 'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t5',
        message: () => _l10n.roomReqErrAddrTypo,
      ),
      'an address of a kind not supported': (
        input: 'bc1pw508d6qejxtdg4y5r3zarvary0c5xw7kw508d6qejxtdg4y5r3zarvary0c5xw7k7grplx',
        message: () => _l10n.roomReqErrAddrUnsupported,
      ),
      'an expired invoice': (input: _oldInvoice, message: () => _l10n.roomPasteExpired),
    };
    for (final MapEntry(key: name, value: scenario) in cases.entries) {
      testWidgets('says what is wrong with $name and sends nothing', (tester) async {
        final core = _FakeCore([], theirOffer: _offer());
        await _host(tester, core, ReceiveSheet(dispatch: (_) {}));
        await tester.enterText(_field(1), scenario.input);
        await tester.pumpAndSettle();
        expect(find.text(scenario.message()), findsOneWidget);
        await tester.tap(find.text(_l10n.roomReqSend));
        expect(core.sent, isEmpty);
      });
    }

    testWidgets('refuses an address already used in this room', (tester) async {
      final core = _FakeCore([_chat('1', 'bitcoin:$_address?amount=0.001', mine: true)], theirOffer: _offer());
      await _host(tester, core, ReceiveSheet(dispatch: (_) {}));
      await tester.enterText(_field(1), _address);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqErrReused), findsOneWidget);
    });

    testWidgets('refuses an amount over the offer, a zero amount and an amount without a price', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      await _host(tester, core, ReceiveSheet(dispatch: (_) {}));
      await tester.enterText(_field(1), _address);
      await tester.enterText(_field(0), '600000');
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqTooMuch(formatMoney(500000, Currency.krw))), findsOneWidget);

      await tester.enterText(_field(0), '0');
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneErrPositive), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await _host(tester, core, ReceiveSheet(dispatch: (_) {}), rates: const ReferenceRates.none());
      await tester.enterText(_field(1), _address);
      await tester.enterText(_field(0), '1000');
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqNoRate), findsOneWidget);
    });

    testWidgets('updates the open sheet as the price changes, expires and returns', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      final prices = await _host(tester, core, ReceiveSheet(dispatch: (_) {}));
      final amount = _field(0);
      final address = _field(1);
      final send = find.widgetWithText(IlchonButton, _l10n.roomReqSend);
      const amountValue = TextEditingValue(text: '1000', selection: TextSelection(baseOffset: 1, extentOffset: 3));

      await tester.enterText(address, _address);
      await tester.enterText(amount, amountValue.text);
      tester.testTextInput.updateEditingValue(amountValue);
      await tester.pumpAndSettle();

      void expectInputPreserved() {
        expect(tester.widget<EditableText>(amount).controller.value, amountValue);
        expect(tester.widget<EditableText>(address).controller.text, _address);
      }

      expect(find.text(_l10n.roomReqSats('1,000')), findsOneWidget);
      expect(tester.getSemantics(send), isSemantics(isEnabled: true, hasTapAction: true));

      prices.value = const ReferenceRates({Currency.krw: 200000000});
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqSats('500')), findsOneWidget);
      expect(find.text(_l10n.roomReqSats('1,000')), findsNothing);
      expectInputPreserved();

      prices.value = const ReferenceRates.none();
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqNoRate), findsOneWidget);
      expect(find.text(_l10n.roomReqSats('500')), findsNothing);
      expect(tester.getSemantics(send), isSemantics(hasEnabledState: true, isEnabled: false, hasTapAction: false));
      expectInputPreserved();
      expect(core.sent, isEmpty);

      prices.value = const ReferenceRates({Currency.krw: 50000000});
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqNoRate), findsNothing);
      expect(find.text(_l10n.roomReqSats('2,000')), findsOneWidget);
      expect(tester.getSemantics(send), isSemantics(isEnabled: true, hasTapAction: true));
      expectInputPreserved();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(core.sent, ['bitcoin:$_address?amount=0.00002']);
    });

    testWidgets('says the terms are gone when there is no offer to price the amount', (tester) async {
      final core = _FakeCore([]);
      await _host(tester, core, ReceiveSheet(dispatch: (_) {}));
      await tester.enterText(_field(1), _address);
      await tester.enterText(_field(0), '1000');
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqChanged), findsOneWidget);
    });

    testWidgets('sends the amount and address as a payment link and closes', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      final events = <NavEvent>[];
      await _host(tester, core, ReceiveSheet(dispatch: events.add));
      await tester.tap(find.text(_l10n.roomReqPreset(formatMoney(500000, Currency.krw))));
      await tester.enterText(_field(1), _address);
      await tester.pumpAndSettle();
      expect(find.text(keepKoreanWords(_l10n.roomPasteCheck)), findsOneWidget);
      await tester.tap(find.text(_l10n.roomReqSend));
      await tester.pumpAndSettle();
      expect(core.sent, ['bitcoin:$_address?amount=0.005']);
      expect(events, [const Close(LayerKind.receiveSheet)]);
    });

    testWidgets('prices the selected USD offer even while my KRW offer is active', (tester) async {
      final core = _FakeCore(
        [],
        myOffer: _offer(),
        theirOffer: _offer(currency: Currency.usd, minor: 50000, feePct: 25),
      );
      await _host(
        tester,
        core,
        ReceiveSheet(dispatch: (_) {}),
        rates: const ReferenceRates({Currency.krw: 100000000, Currency.usd: 80000}),
      );
      await tester.enterText(_field(0), '10.50');
      await tester.enterText(_field(1), _address);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqSats('10,500')), findsOneWidget);
      await tester.tap(find.text(_l10n.roomReqSend));
      await tester.pumpAndSettle();
      expect(core.sent, ['bitcoin:$_address?amount=0.000105']);
    });

    testWidgets('shows a failed send under the address', (tester) async {
      final core = _FakeCore([], theirOffer: _offer())..sendFailure = IlchonFailure.noContact;
      await _host(tester, core, ReceiveSheet(dispatch: (_) {}));
      await tester.tap(find.text(_l10n.roomReqPreset(formatMoney(500000, Currency.krw))));
      await tester.enterText(_field(1), _address);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomReqSend));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomReqErrRoom), findsOneWidget);
    });
  });

  group('the done sheet', () {
    testWidgets('asks one sentence first, then marks the typed amount and closes', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      final events = <NavEvent>[];
      await _host(tester, core, DoneSheet(dispatch: events.add));
      await tester.enterText(find.byType(EditableText), '0');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneErrPositive), findsOneWidget);
      expect(core.done, isEmpty);

      await tester.enterText(find.byType(EditableText), '5000');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneAsk(formatMoney(5000, Currency.krw))), findsOneWidget);
      expect(core.done, isEmpty);

      await tester.tap(find.text(_l10n.uiCancel));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneAsk(formatMoney(5000, Currency.krw))), findsNothing);

      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(core.done, [5000]);
      expect(events, [const Close(LayerKind.doneSheet)]);
    });

    testWidgets('keeps the peer mark separate from my edited confirmation', (tester) async {
      final core = _FakeCore([_done('t', mine: false, isForCurrentTrade: true, minor: 3000)], theirOffer: _offer());
      await _host(tester, core, DoneSheet(dispatch: (_) {}), width: 384);
      expect(find.text(minorToInput(3000, Currency.krw)), findsOneWidget);
      expect(find.text(_l10n.roomDonePeerMarkedLabel(formatMoney(3000, Currency.krw))), findsOneWidget);
      expect(find.text(_l10n.roomDoneCheckBuyer), findsOneWidget);
      expect(find.text(_l10n.roomDoneDeductMine), findsNothing);
      final field = tester.widget<IlchonTextField>(find.byType(IlchonTextField));
      expect(field.label, _l10n.roomDoneMyConfirmedLabel);
      expect(field.kind, IlchonTextFieldKind.number);
      await tester.enterText(find.byType(EditableText), '2500');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneAsk(formatMoney(2500, Currency.krw))), findsOneWidget);
      expect(find.text(_l10n.roomDoneApply(formatMoney(3000, Currency.krw))), findsNothing);
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(core.done, [2500]);
    });

    testWidgets('prefills the current offer amount when the only peer mark is from another trade', (tester) async {
      final core = _FakeCore([
        _done('old', mine: false, isForCurrentTrade: false, minor: 3000),
      ], theirOffer: _offer(minor: 120000));
      await _host(tester, core, DoneSheet(dispatch: (_) {}));
      expect(find.text(minorToInput(120000, Currency.krw)), findsOneWidget);
      expect(find.text(_l10n.roomDoneApply(formatMoney(3000, Currency.krw))), findsNothing);
    });

    testWidgets('warns about my own deduction and refuses an amount over my offer', (tester) async {
      final offer = _offer();
      final core = _FakeCore([], myOffer: offer, basis: (offer: offer, mySide: Side.sell, paymentAvailable: true));
      await _host(tester, core, DoneSheet(dispatch: (_) {}));
      expect(find.text(_l10n.roomDoneCheckSeller), findsOneWidget);
      expect(find.text(_l10n.roomDoneDeductMine), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '600000');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneErrTooMuch(formatMoney(500000, Currency.krw))), findsOneWidget);
    });

    testWidgets('the core refusing the amount shows the invalid amount message and stays open', (tester) async {
      final core = _FakeCore([], theirOffer: _offer())..doneFailure = IlchonFailure.invalidAmount;
      final events = <NavEvent>[];
      await _host(tester, core, DoneSheet(dispatch: events.add));
      await tester.enterText(find.byType(EditableText), '5000');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneErrPositive), findsOneWidget);
      expect(events, isEmpty);
    });

    testWidgets('the core failing to save shows the failure and stays open', (tester) async {
      final core = _FakeCore([], theirOffer: _offer())..doneFailure = IlchonFailure.notSaved;
      final events = <NavEvent>[];
      await _host(tester, core, DoneSheet(dispatch: events.add));
      await tester.enterText(find.byType(EditableText), '5000');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneFailed), findsOneWidget);
      expect(events, isEmpty);
    });

    testWidgets('completes the selected USD offer using cents while my KRW offer is visible', (tester) async {
      final core = _FakeCore(
        [],
        myOffer: _offer(),
        theirOffer: _offer(currency: Currency.usd, minor: 50000),
      );
      await _host(tester, core, DoneSheet(dispatch: (_) {}));
      await tester.enterText(find.byType(EditableText), '10.50');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneAsk(formatMoney(1050, Currency.usd))), findsOneWidget);
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(core.done, [1050]);
    });
  });

  testWidgets('the back button in the room bar closes the room', (tester) async {
    final events = <NavEvent>[];
    await _host(tester, _FakeCore([]), RoomScreen(dispatch: events.add, copy: (_) async => true));
    expect(find.text('Mina'), findsOneWidget);
    expect(find.bySemanticsIdentifier(IlchonCloseButton.semanticsIdentifier), findsOneWidget);
    await tester.tap(find.byTooltip(_l10n.lockBack));
    expect(events, [const Close(LayerKind.room)]);
  });

  group('in the dark theme', () {
    testWidgets('the room draws its bubbles, payment card and actions', (tester) async {
      final core = _FakeCore(
        [_chat('1', 'here you go $_oldInvoice'), _chat('2', 'thanks', mine: true)],
        theirOffer: _offer(),
        paymentCard: (lineId: '1', part: 0),
      );
      await _host(
        tester,
        core,
        RoomScreen(dispatch: (_) {}, copy: (_) async => true, openLink: (_) async => true),
        themeMode: IlchonThemeMode.dark,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('thanks'), findsOneWidget);
      expect(find.text(_l10n.roomInvLabel), findsOneWidget);
      expect(find.text(_l10n.roomSend), findsOneWidget);
    });

    testWidgets('the receive sheet draws its fields and the previewed card', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      await _host(tester, core, ReceiveSheet(dispatch: (_) {}), themeMode: IlchonThemeMode.dark);
      await tester.tap(find.text(_l10n.roomReqPreset(formatMoney(500000, Currency.krw))));
      await tester.enterText(_field(1), _address);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(_l10n.roomOnchainLabel), findsOneWidget);
      expect(find.text(_l10n.roomReqSend), findsOneWidget);
    });

    testWidgets('the done sheet draws its question and both answers', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      await _host(tester, core, DoneSheet(dispatch: (_) {}), themeMode: IlchonThemeMode.dark);
      await tester.enterText(find.byType(EditableText), '1000');
      await tester.tap(find.text(_l10n.roomDoneConfirmShort));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(_l10n.roomDoneConfirmShort), findsOneWidget);
      expect(find.text(_l10n.uiCancel), findsOneWidget);
    });
  });

  test('the marks of done are told apart by who marked first', () {
    expect(doneProgressOf([]).stage, DoneStage.open);
    final mine = _done('a', mine: true, isForCurrentTrade: true);
    final theirs = _done('b', mine: false, isForCurrentTrade: true);
    expect(doneProgressOf([mine]).stage, DoneStage.waitingForThem);
    expect(doneProgressOf([theirs]).stage, DoneStage.theyMarkedFirst);
    expect(doneProgressOf([theirs, mine]).stage, DoneStage.completed);
    final otherCurrency = _done('c', mine: false, isForCurrentTrade: true, currency: Currency.usd);
    expect(doneProgressOf([mine, otherCurrency]).stage, DoneStage.mismatch);
    expect(doneProgressOf([mine, theirs, mine]).stage, DoneStage.waitingForThem);
    expect(doneProgressOf([theirs, mine, theirs]).stage, DoneStage.theyMarkedFirst);
    expect(doneProgressOf([mine, theirs]).stage, DoneStage.completed);
    final satsMine = _done('s', mine: true, isForCurrentTrade: true, minor: 50000, unit: OfferUnit.sats);
    final krwTheirs = _done('k', mine: false, isForCurrentTrade: true, minor: 50000);
    expect(doneProgressOf([satsMine, krwTheirs]).stage, DoneStage.mismatch);
  });

  testWidgets('sats offers format terms, validate payment without rate, and record sats done', (tester) async {
    final satsOffer = _offer(minor: 100000, unit: OfferUnit.sats);
    final core = _FakeCore(
      [_chat('1', 'bitcoin:$_address?amount=0.002')],
      theirOffer: satsOffer,
      basis: (offer: satsOffer, mySide: Side.sell, paymentAvailable: true),
      paymentCard: (lineId: '1', part: 0),
    );
    await _host(
      tester,
      core,
      RoomScreen(dispatch: (_) {}, openLink: (_) async => true),
      rates: const ReferenceRates.none(),
    );
    expect(find.textContaining('100,000 sats'), findsWidgets);
    expect(find.text(_l10n.roomInvIssueOverOnchain), findsOneWidget);
    expect(find.text(_l10n.roomReqNoRate), findsNothing);
    expect(find.text(_l10n.boardRefUnavailable), findsOneWidget);

    await _host(
      tester,
      _FakeCore([], theirOffer: satsOffer),
      ReceiveSheet(dispatch: (_) {}),
      rates: const ReferenceRates.none(),
    );
    await tester.enterText(_field(0), '80000');
    await tester.enterText(_field(1), _address);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.roomReqSend));
    await tester.pumpAndSettle();

    final doneCore = _FakeCore([], theirOffer: satsOffer);
    await _host(tester, doneCore, DoneSheet(dispatch: (_) {}));
    await tester.enterText(find.byType(EditableText), '40000');
    await tester.tap(find.text(_l10n.roomDoneConfirmShort));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneAsk('40,000 sats')), findsOneWidget);
    await tester.tap(find.text(_l10n.roomDoneConfirmShort));
    await tester.pumpAndSettle();
    expect(doneCore.done, [40000]);
  });

  testWidgets('receive sheet warns when showing stale reference rate on sats offer', (tester) async {
    final satsOffer = _offer(minor: 100000, unit: OfferUnit.sats);
    await _host(
      tester,
      _FakeCore([], theirOffer: satsOffer),
      ReceiveSheet(dispatch: (_) {}),
      rates: const ReferenceRates(
        {Currency.krw: 100000000},
        snapshots: {
          Currency.krw: RateSnapshot(price: 100000000, freshness: RateFreshness.stale, updatedAt: Instant(1000)),
        },
      ),
    );
    await tester.enterText(_field(0), '80000');
    await tester.enterText(_field(1), _address);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardRefKrw(formatMoney(80000, Currency.krw))), findsOneWidget);
    expect(find.text(_l10n.boardRefStale), findsOneWidget);
  });
}
