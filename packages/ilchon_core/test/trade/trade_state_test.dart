@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/matching/matching.dart';
import 'package:ilchon_core/src/domain/shared/currency.dart';
import 'package:ilchon_core/src/domain/shared/ids.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:ilchon_core/src/domain/shared/money.dart';
import 'package:ilchon_core/src/domain/trade/trade.dart';
import 'package:ilchon_core/src/domain/wire/messages.dart';
import 'package:test/test.dart';

const String offerId = '0123456789abcdef0123456789abcdef';
const String theirOfferId = 'fedcba9876543210fedcba9876543210';
const PeerId contact = PeerId('$offerId$theirOfferId');
const Instant made = Instant(1700000000000);
const Instant now = Instant(1700000100000);

Money money(int minor) => Money.fromMinor(minor)!;

MyOffer offerOf({Side side = Side.sell, int amount = 100000, Currency currency = Currency.krw}) => MyOffer.create(
  id: offerId,
  side: side,
  currency: currency,
  amount: money(amount),
  premium: 1,
  methods: const {PayMethod.lightning, PayMethod.onchain},
  createdAt: made,
  version: 1,
  postedAt: made,
).offer!;

TextRoomEntry text(String id, {required bool mine, int atMs = 1700000001000}) =>
    TextRoomEntry(id: id, contactId: contact, mine: mine, at: Instant(atMs), text: 'lnbc...');

DoneRoomEntry myDone(String id, int amount, {int atMs = 1700000002000}) => DoneRoomEntry.mine(
  id: id,
  contactId: contact,
  at: Instant(atMs),
  amount: money(amount),
  currency: Currency.krw,
  offerId: offerId,
);

DoneRoomEntry theirDone(String id, int amount, {int atMs = 1700000002000}) => DoneRoomEntry.theirs(
  id: id,
  contactId: contact,
  at: Instant(atMs),
  amount: money(amount),
  currency: Currency.krw,
  offerId: theirOfferId,
  basisOfferId: offerId,
);

TradeCardRef card(
  String key,
  int index, {
  required bool fromMine,
  String? requestId,
  bool sendFailed = false,
  bool mainnet = true,
  int? expiresAtS,
  PayMethod method = PayMethod.lightning,
}) => TradeCardRef(
  key: key,
  messageIndex: index,
  fromMine: fromMine,
  sendFailed: sendFailed,
  requestId: requestId ?? 'req-$key',
  method: method,
  mainnet: mainnet,
  expiresAtS: expiresAtS,
);

void main() {
  group('trade steps', () {
    test('each side has its own guide', () {
      expect(tradeStepsFor(Side.buy), [TradeStep.agree, TradeStep.receive, TradeStep.transfer, TradeStep.done]);
      expect(tradeStepsFor(Side.sell), [
        TradeStep.agree,
        TradeStep.account,
        TradeStep.verify,
        TradeStep.pay,
        TradeStep.done,
      ]);
    });

    test('a step of the other side is not allowed', () {
      expect(isTradeStepAllowed(Side.buy, TradeStep.receive), isTrue);
      expect(isTradeStepAllowed(Side.buy, TradeStep.pay), isFalse);
      expect(isTradeStepAllowed(Side.sell, TradeStep.account), isTrue);
      expect(isTradeStepAllowed(Side.sell, TradeStep.transfer), isFalse);
      expect(isTradeStepAllowed(Side.sell, TradeStep.done), isTrue);
    });
  });

  group('chat text', () {
    test('outgoing text is trimmed as the web trims', () {
      expect(validateOutgoingChat('\u3000 hi \u00a0\n').text, 'hi');
      expect(validateOutgoingChat(' \t\u2028').problem, ChatValidationProblem.empty);
      expect(validateOutgoingChat('').problem, ChatValidationProblem.empty);
    });

    test('outgoing text holds at most 2000 UTF-16 units', () {
      expect(validateOutgoingChat('a' * chatMaxLength).text, hasLength(chatMaxLength));
      expect(validateOutgoingChat('a' * (chatMaxLength + 1)).problem, ChatValidationProblem.tooLong);
      expect(validateOutgoingChat('\u{1F600}' * 1001).problem, ChatValidationProblem.tooLong);
      expect(validateOutgoingChat('\u{1F600}' * 1000).text, hasLength(chatMaxLength));
    });

    test('incoming text is cut without splitting a surrogate pair', () {
      final cut = truncateIncomingChat('${'a' * (chatMaxLength - 1)}\u{1F600}');
      expect(cut, 'a' * (chatMaxLength - 1));
      expect(truncateIncomingChat('short'), 'short');
    });
  });

  group('DoneRoomEntry', () {
    test('mine never names a basis offer', () {
      final mine = myDone('d1', 100);
      expect(mine.mine, isTrue);
      expect(mine.basisOfferId, isNull);
    });

    test('theirs may name a basis offer', () {
      final theirs = theirDone('d2', 100);
      expect(theirs.mine, isFalse);
      expect(theirs.basisOfferId, offerId);
      expect(
        DoneRoomEntry.theirs(
          id: 'd3',
          contactId: contact,
          at: made,
          amount: money(1),
          currency: Currency.krw,
          offerId: theirOfferId,
        ).basisOfferId,
        isNull,
      );
    });
  });

  group('computeTradeBounds', () {
    test('my completion that nobody answered ends the trade at itself', () {
      final bounds = computeTradeBounds([text('t0', mine: false), myDone('d1', 500)], offerOf());
      expect(bounds.cutIndex, 1);
      expect(bounds.lastDoneAtMs, 1700000002000);
      expect(bounds.peerOpenDoneIndexes, isEmpty);
    });

    test('my answer to their completion ends the trade at theirs', () {
      final entries = [text('t0', mine: false), theirDone('d1', 500), text('t2', mine: false), myDone('d3', 500)];
      final bounds = computeTradeBounds(entries, offerOf());
      expect(bounds.cutIndex, 1);
      expect(bounds.peerOpenDoneIndexes, isEmpty);
    });

    test('their completions within my offer wait for my answer', () {
      final entries = [theirDone('d0', 500), theirDone('d1', 700), theirDone('old', 900, atMs: 1)];
      final bounds = computeTradeBounds(entries, offerOf());
      expect(bounds.cutIndex, -1);
      expect(bounds.lastDoneAtMs, isNull);
      expect(bounds.peerOpenDoneIndexes, [0, 1]);
    });
  });

  group('evaluateTradeCards', () {
    Map<String, TradeCardView> evaluate({
      MyOffer? myOffer,
      bool isMatched = true,
      List<TradeRoomEntry> entries = const [],
      required List<TradeCardRef> cards,
      bool requireSelfCheck = false,
    }) => evaluateTradeCards(
      myOffer: myOffer,
      isMatched: isMatched,
      entries: entries,
      cards: cards,
      now: now,
      requireSelfCheck: requireSelfCheck,
    );

    test('only the last card the buyer sent is active', () {
      final views = evaluate(
        myOffer: offerOf(),
        cards: [card('a', 0, fromMine: false), card('b', 1, fromMine: false), card('c', 2, fromMine: true)],
      );
      expect(views['a']!.status, TradeCardStatus.inactive);
      expect(views['b']!.status, TradeCardStatus.active);
      expect(views['b']!.canPay, isTrue);
      expect(views['c']!.status, TradeCardStatus.inactive);
      expect(views.values.where((v) => v.status == TradeCardStatus.active), hasLength(1));
    });

    test('a failed send is never active', () {
      final views = evaluate(
        myOffer: offerOf(side: Side.buy),
        cards: [card('a', 0, fromMine: true), card('b', 1, fromMine: true, sendFailed: true)],
      );
      expect(views['a']!.status, TradeCardStatus.active);
      expect(views['a']!.canPay, isFalse);
      expect(views['b']!.status, TradeCardStatus.inactive);
    });

    test('a request of a finished trade stays inactive when pasted again', () {
      final entries = <TradeRoomEntry>[text('t0', mine: false), myDone('d1', 500), text('t2', mine: false)];
      final views = evaluate(
        myOffer: offerOf(),
        entries: entries,
        cards: [
          card('a', 0, fromMine: false, requestId: 'r1'),
          card('b', 2, fromMine: false, requestId: 'r1'),
        ],
      );
      expect(views['a']!.status, TradeCardStatus.inactive);
      expect(views['b']!.status, TradeCardStatus.inactive);
    });

    test('a buyer never pays the cards of the contact', () {
      final views = evaluate(
        myOffer: offerOf(side: Side.buy),
        cards: [card('a', 0, fromMine: false)],
      );
      expect(
        views['a'],
        const TradeCardView(
          status: TradeCardStatus.notPayer,
          canPay: false,
          selfCheckRecorded: false,
          selfCheckRequired: false,
        ),
      );
    });

    test('without an offer every card is inactive', () {
      final views = evaluate(cards: [card('a', 0, fromMine: false), card('b', 1, fromMine: true)]);
      expect(views.values.every((v) => v.status == TradeCardStatus.inactive && !v.canPay), isTrue);
    });

    test('paying needs a match, the main network and an unexpired request', () {
      final nowS = now.epochMs ~/ 1000;
      expect(
        evaluate(myOffer: offerOf(), isMatched: false, cards: [card('a', 0, fromMine: false)])['a']!.canPay,
        isFalse,
      );
      expect(
        evaluate(myOffer: offerOf(), cards: [card('a', 0, fromMine: false, mainnet: false)])['a']!.canPay,
        isFalse,
      );
      expect(
        evaluate(
          myOffer: offerOf(),
          cards: [card('a', 0, fromMine: false, expiresAtS: nowS)],
        )['a']!.canPay,
        isFalse,
      );
      expect(
        evaluate(
          myOffer: offerOf(),
          cards: [card('a', 0, fromMine: false, expiresAtS: nowS + 1)],
        )['a']!.canPay,
        isTrue,
      );
    });

    test('a scam check is optional unless required', () {
      final cards = [card('a', 0, fromMine: false)];
      final checked = <TradeRoomEntry>[
        text('t0', mine: false),
        ScamCheckRoomEntry(id: 's1', contactId: contact, mine: true, at: now, gate: 'pay', answer: 'no', cardId: 'a'),
      ];

      final optional = evaluate(myOffer: offerOf(), cards: cards)['a']!;
      expect(optional.canPay, isTrue);
      expect(optional.selfCheckRecorded, isFalse);
      expect(optional.selfCheckRequired, isFalse);

      final optionalChecked = evaluate(myOffer: offerOf(), entries: checked, cards: cards)['a']!;
      expect(optionalChecked.canPay, isTrue);
      expect(optionalChecked.selfCheckRecorded, isTrue);

      final mandatory = evaluate(myOffer: offerOf(), cards: cards, requireSelfCheck: true)['a']!;
      expect(mandatory.canPay, isFalse);
      expect(mandatory.selfCheckRequired, isTrue);

      final requiredChecked = evaluate(
        myOffer: offerOf(),
        entries: checked,
        cards: cards,
        requireSelfCheck: true,
      )['a']!;
      expect(requiredChecked.canPay, isTrue);
      expect(requiredChecked.selfCheckRecorded, isTrue);
      expect(requiredChecked.selfCheckRequired, isFalse);
    });
  });

  group('validateMarkDone', () {
    MarkDoneOutcome mark({bool active = true, MyOffer? offer, Currency currency = Currency.krw, int amount = 100}) =>
        validateMarkDone(isActiveContact: active, myOffer: offer, currency: currency, tradedAmount: money(amount));

    test('refuses an inactive contact, no offer, another currency and too much', () {
      expect(mark(active: false, offer: offerOf()), const MarkDoneRejected(MarkDoneRejection.notActiveContact));
      expect(mark(), const MarkDoneRejected(MarkDoneRejection.noOffer));
      expect(
        mark(offer: offerOf(), currency: Currency.usd),
        const MarkDoneRejected(MarkDoneRejection.currencyMismatch),
      );
      expect(
        mark(offer: offerOf(amount: 100), amount: 101),
        const MarkDoneRejected(MarkDoneRejection.exceedsOpenAmount),
      );
    });

    test('reduces or ends the offer', () {
      final partial = mark(offer: offerOf(amount: 100), amount: 40);
      expect(partial, isA<MarkDoneAccepted>());
      final reduced = (partial as MarkDoneAccepted).deduction as OfferReduced;
      expect(reduced.updated.amount, money(60));
      expect(mark(offer: offerOf(amount: 100), amount: 100), const MarkDoneAccepted(OfferExhausted()));
    });
  });

  group('resolveTradeGuideStep', () {
    TradeStep? resolve({
      MyOffer? offer,
      TradeStepProgress? saved,
      String stepKey = 'k',
      String activeCard = '',
      TradeReceiveStatus receive = TradeReceiveStatus.none,
      PayMethod? activeMethod,
      List<PayMethod> shared = const [],
    }) => resolveTradeGuideStep(
      myOffer: offer,
      saved: saved,
      stepKey: stepKey,
      activeCardKey: activeCard,
      receiveStatus: receive,
      activeMethod: activeMethod,
      sharedMethods: shared,
    );

    test('has no step without an offer', () {
      expect(resolve(), isNull);
    });

    test('starts over for another trade or a step of the other side', () {
      final buy = offerOf(side: Side.buy);
      expect(resolve(offer: buy), TradeStep.agree);
      const otherTrade = TradeStepProgress(key: 'old', step: TradeStep.transfer, card: '');
      expect(resolve(offer: buy, saved: otherTrade), TradeStep.agree);
      const sellerStep = TradeStepProgress(key: 'k', step: TradeStep.pay, card: '');
      expect(resolve(offer: buy, saved: sellerStep), TradeStep.agree);
    });

    test('a new card moves the guide on once', () {
      final buy = offerOf(side: Side.buy);
      final sell = offerOf();
      expect(resolve(offer: buy, activeCard: 'c1'), TradeStep.transfer);
      expect(resolve(offer: sell, activeCard: 'c1'), TradeStep.account);
      const backAfterMove = TradeStepProgress(key: 'k', step: TradeStep.agree, card: 'c1');
      expect(resolve(offer: buy, saved: backAfterMove, activeCard: 'c1'), TradeStep.agree);
      expect(resolve(offer: buy, saved: backAfterMove, activeCard: 'c2'), TradeStep.transfer);
    });

    test('a buyer moved on goes back to receive when the card method is no longer shared', () {
      final buy = offerOf(side: Side.buy);
      expect(
        resolve(
          offer: buy,
          activeCard: 'c1',
          receive: TradeReceiveStatus.live,
          activeMethod: PayMethod.lightning,
          shared: const [PayMethod.onchain],
        ),
        TradeStep.receive,
      );
      expect(
        resolve(
          offer: buy,
          activeCard: 'c1',
          receive: TradeReceiveStatus.live,
          activeMethod: PayMethod.onchain,
          shared: const [PayMethod.onchain],
        ),
        TradeStep.transfer,
      );
    });

    test('a step chosen by hand, done included, is never pulled back', () {
      final buy = offerOf(side: Side.buy);
      const done = TradeStepProgress(key: 'k', step: TradeStep.done, card: 'c1');
      expect(
        resolve(
          offer: buy,
          saved: done,
          activeCard: 'c2',
          receive: TradeReceiveStatus.live,
          activeMethod: PayMethod.lightning,
          shared: const [PayMethod.onchain],
        ),
        TradeStep.done,
      );
      const manualTransfer = TradeStepProgress(key: 'k', step: TradeStep.transfer, card: 'c1');
      expect(
        resolve(
          offer: buy,
          saved: manualTransfer,
          activeCard: 'c1',
          receive: TradeReceiveStatus.live,
          activeMethod: PayMethod.lightning,
          shared: const [PayMethod.onchain],
        ),
        TradeStep.transfer,
      );
    });
  });

  test('toString never shows offer or room values', () {
    expect(offerOf().toString(), 'MyOffer(<redacted>)');
    final entries = <TradeRoomEntry>[
      TextRoomEntry(id: 't', contactId: contact, mine: true, at: made, text: 'secret words', amount: money(4321)),
      myDone('d', 4321),
      theirDone('e', 4321),
      ScamCheckRoomEntry(id: 's', contactId: contact, mine: true, at: made, gate: 'g', answer: 'private answer'),
      OfferRefRoomEntry(id: 'o', contactId: contact, mine: true, at: made, owner: OfferRefOwner.me, offerId: offerId),
      ChangedRoomEntry(id: 'c', contactId: contact, mine: true, at: made, offerId: offerId),
      PeerNewerRoomEntry(id: 'p', contactId: contact, mine: false, at: made),
    ];
    for (final entry in entries) {
      final shown = entry.toString();
      expect(shown, endsWith('(<redacted>)'));
      expect(shown, isNot(contains('secret')));
      expect(shown, isNot(contains('4321')));
      expect(shown, isNot(contains(contact.hex)));
    }
  });
}
