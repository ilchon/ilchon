import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';
import 'package:ilchon_features/room/done_sheet.dart';
import 'package:ilchon_features/room/receive_sheet.dart';
import 'package:ilchon_features/room/room_screen.dart';
import 'package:ilchon_features/room/room_view_models.dart' show DoneStage, doneProgressOf, roomChatMax;
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

final _l10n = lookupAppLocalizations(const Locale('ko'));

const _peer = PeerId('aa');
const _address = 'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4';

/// The BOLT11 specification's 2500 u example: valid, mainnet, and long expired.
const _oldInvoice =
    'lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7enxv4jsxqzpu9qrsgquk0rl77nj30yxdy8j9vdx85fkpmdla2087ne0xh8nhedh8w27kyke0lp53ut353s06fv3qfegext0eh0ymjpf39tuven09sam30g4vgpfna3rh';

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
    ({OfferNotice offer, Side mySide, bool paymentAvailable})? basis,
    ({String lineId, int part})? paymentCard,
  }) : room = _Stream(
         TradeView(
           peer: ContactView(peer: _peer, name: 'Mina', since: const Instant(0)),
           entries: entries,
           theirOffer: theirOffer,
           myOffer: myOffer,
           basis: basis ?? (theirOffer == null ? null : (offer: theirOffer, mySide: Side.buy, paymentAvailable: true)),
           paymentCard: paymentCard,
         ),
       );

  final _Stream<TradeView?> room;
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
    final failure = sendFailure;
    return failure == null ? const Ok(null) : Err(failure);
  }

  @override
  Future<Result<void, IlchonFailure>> retryChat(PeerId peer, String entryId) async {
    retried.add(entryId);
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> markDone(PeerId peer, Money amount) async {
    done.add(amount.minor);
    final failure = doneFailure;
    return failure == null ? const Ok(null) : Err(failure);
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

Future<ValueNotifier<ReferenceRates>> _host(
  WidgetTester tester,
  _FakeCore core,
  Widget child, {
  RoomDrafts? drafts,
  ReferenceRates rates = const ReferenceRates({Currency.krw: 100000000}),
  Instant? now,
  IlchonThemeMode themeMode = IlchonThemeMode.light,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final focus = PeerFocus()..choose(_peer);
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
          routerDelegate: _Delegate(child),
          routeInformationParser: const IlchonRouteParser(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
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

OfferNotice _offer({int minor = 500000, double feePct = 0, Currency currency = Currency.krw}) => OfferNotice(
  id: (currency == Currency.krw ? '0' : '1') * 32,
  n: 1,
  side: Side.sell,
  currency: currency,
  amount: Money.fromMinor(minor)!,
  feePct: feePct,
  methods: const {PayMethod.lightning, PayMethod.onchain},
  createdAt: const Instant(1),
);

DoneLine _done(String id, {required bool mine, required bool isForCurrentTrade, int minor = 5000}) => DoneLine(
  id: id,
  at: const Instant(2),
  mine: mine,
  amount: Money.fromMinor(minor)!,
  currency: Currency.krw,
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
    final core = _FakeCore([_done('d', mine: false, isForCurrentTrade: true)]);
    final events = <NavEvent>[];
    await _host(tester, core, RoomScreen(dispatch: events.add, copy: (_) async => true));
    expect(find.text(_l10n.roomSysDoneTheirs(formatMoney(5000, Currency.krw))), findsOneWidget);
    await tester.tap(find.text(_l10n.roomBuyInvoice));
    await tester.tap(find.text(_l10n.roomDoneApply(formatMoney(5000, Currency.krw))));
    expect(events, [const TapOpen(LayerKind.receiveSheet), const TapOpen(LayerKind.doneSheet)]);
  });

  testWidgets('the done button and banner follow the marks', (tester) async {
    final core = _FakeCore([]);
    await _host(tester, core, RoomScreen(dispatch: (_) {}, copy: (_) async => true));
    expect(find.text(_l10n.roomMarkDone), findsOneWidget);
    expect(find.text(_l10n.roomDoneWaiting), findsNothing);

    core.add(_done('m', mine: true, isForCurrentTrade: true));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneWaiting), findsOneWidget);

    core.add(_done('t', mine: false, isForCurrentTrade: true));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneCompleted), findsOneWidget);
    expect(find.text(_l10n.roomDoneWaiting), findsNothing);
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
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneCompleted), findsNothing);
    expect(find.text(_l10n.roomSysDoneTheirs(formatMoney(5000, Currency.krw))), findsOneWidget);
    await tester.tap(find.text(_l10n.roomMarkDone));
    expect(events, [const TapOpen(LayerKind.doneSheet)]);

    core.add(_done('new-mine', mine: true, isForCurrentTrade: true, minor: 20000));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneWaiting), findsOneWidget);
    expect(find.text(_l10n.roomDoneCompleted), findsNothing);

    core.add(_done('new-theirs', mine: false, isForCurrentTrade: true, minor: 20000));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomDoneCompleted), findsOneWidget);
    expect(find.text(_l10n.roomDoneWaiting), findsNothing);
  });

  testWidgets('a seller without a basis after full completion sees both marks and an enabled done button', (
    tester,
  ) async {
    const fullAmount = 5000;
    final displayAmount = formatMoney(fullAmount, Currency.krw);
    final core = _FakeCore([
      _done('buyer', mine: false, isForCurrentTrade: true, minor: fullAmount),
    ], myOffer: _offer(minor: fullAmount));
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
    expect(find.text(_l10n.roomDoneWaiting), findsNothing);
    expect(find.text(_l10n.roomDoneCompleted), findsNothing);
    expect(find.text(_l10n.roomDoneApply(displayAmount)), findsNothing);
    await tester.tap(find.text(_l10n.roomMarkDone));
    expect(events, [const TapOpen(LayerKind.doneSheet)]);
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
    expect(find.text(_l10n.roomInvWalletNotFound), findsNothing);
    expect(find.text(_l10n.roomInvOpenHint), findsNothing);

    handoff.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomInvWalletNotFound), findsNothing);
    expect(find.text(_l10n.roomInvOpenHint), findsNothing);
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
    expect(find.text(_l10n.roomInvWalletNotFound), findsNothing);
    expect(find.text(_l10n.roomInvOpenHintOnchain), findsNothing);

    handoff.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.roomInvWalletNotFound), findsOneWidget);
    expect(find.text(_l10n.roomInvOpenHintOnchain), findsOneWidget);
    expect(copied, isEmpty);

    await tester.tap(find.text(_l10n.roomCopyLink));
    await tester.pumpAndSettle();
    expect(copied, [link]);
    expect(find.text(_l10n.roomCopied), findsOneWidget);

    await tester.tap(find.text(_l10n.roomCopyAddressOnly));
    await tester.pumpAndSettle();
    expect(copied, [link, _address]);
    expect(find.text(_l10n.roomCopied), findsOneWidget);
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
      expect(find.text(_l10n.roomPasteCheck), findsOneWidget);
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
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneErrPositive), findsOneWidget);
      expect(core.done, isEmpty);

      await tester.enterText(find.byType(EditableText), '5000');
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneAsk(formatMoney(5000, Currency.krw))), findsOneWidget);
      expect(core.done, isEmpty);

      await tester.tap(find.text(_l10n.uiCancel));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneAsk(formatMoney(5000, Currency.krw))), findsNothing);

      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(core.done, [5000]);
      expect(events, [const Close(LayerKind.doneSheet)]);
    });

    testWidgets('applies the amount the contact marked first', (tester) async {
      final core = _FakeCore([_done('t', mine: false, isForCurrentTrade: true, minor: 3000)], theirOffer: _offer());
      await _host(tester, core, DoneSheet(dispatch: (_) {}));
      expect(find.text(minorToInput(3000, Currency.krw)), findsOneWidget);
      await tester.tap(find.text(_l10n.roomDoneApply(formatMoney(3000, Currency.krw))));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(core.done, [3000]);
    });

    testWidgets('prefills the current offer amount when the only peer mark is from another trade', (tester) async {
      final core = _FakeCore([
        _done('old', mine: false, isForCurrentTrade: false, minor: 3000),
      ], theirOffer: _offer(minor: 120000));
      await _host(tester, core, DoneSheet(dispatch: (_) {}));
      expect(find.text(minorToInput(120000, Currency.krw)), findsOneWidget);
      expect(find.text(_l10n.roomDoneApply(formatMoney(3000, Currency.krw))), findsNothing);
    });

    testWidgets('refuses an amount over the offer', (tester) async {
      final core = _FakeCore([], theirOffer: _offer());
      await _host(tester, core, DoneSheet(dispatch: (_) {}));
      await tester.enterText(find.byType(EditableText), '600000');
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneErrTooMuch(formatMoney(500000, Currency.krw))), findsOneWidget);
    });

    testWidgets('the core refusing the amount shows the invalid amount message and stays open', (tester) async {
      final core = _FakeCore([], theirOffer: _offer())..doneFailure = IlchonFailure.invalidAmount;
      final events = <NavEvent>[];
      await _host(tester, core, DoneSheet(dispatch: events.add));
      await tester.enterText(find.byType(EditableText), '5000');
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneErrPositive), findsOneWidget);
      expect(events, isEmpty);
    });

    testWidgets('the core failing to save shows the failure and stays open', (tester) async {
      final core = _FakeCore([], theirOffer: _offer())..doneFailure = IlchonFailure.notSaved;
      final events = <NavEvent>[];
      await _host(tester, core, DoneSheet(dispatch: events.add));
      await tester.enterText(find.byType(EditableText), '5000');
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.roomDoneConfirm));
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
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.roomDoneAsk(formatMoney(1050, Currency.usd))), findsOneWidget);
      await tester.tap(find.text(_l10n.roomDoneConfirm));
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
      await tester.tap(find.text(_l10n.roomDoneConfirm));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(_l10n.roomDoneConfirm), findsOneWidget);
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
    expect(doneProgressOf([mine, theirs]).stage, DoneStage.completed);
  });
}
