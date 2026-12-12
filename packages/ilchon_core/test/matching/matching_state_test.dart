@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/matching/matching.dart';
import 'package:ilchon_core/src/domain/shared/currency.dart';
import 'package:ilchon_core/src/domain/shared/ids.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:ilchon_core/src/domain/shared/money.dart';
import 'package:ilchon_core/src/domain/wire/messages.dart';
import 'package:test/test.dart';

const String offerId = '0123456789abcdef0123456789abcdef';
const String otherId = 'fedcba9876543210fedcba9876543210';
const PeerId peer = PeerId('${offerId}fedcba9876543210fedcba9876543210');
const RoomId room = RoomId('room:1');
const Instant made = Instant(1700000000000);

Money money(int minor) => Money.fromMinor(minor)!;

({MyOffer? offer, OfferValidationProblem? problem}) attempt({
  String id = offerId,
  Side side = Side.sell,
  Currency currency = Currency.krw,
  int amount = 100000,
  double premium = 1.5,
  MethodSet methods = const {PayMethod.lightning},
  int version = 1,
}) => MyOffer.create(
  id: id,
  side: side,
  currency: currency,
  amount: money(amount),
  premium: premium,
  methods: methods,
  createdAt: made,
  version: version,
  postedAt: made,
);

MyOffer offerOf({
  Side side = Side.sell,
  Currency currency = Currency.krw,
  int amount = 100000,
  double premium = 1.5,
  MethodSet methods = const {PayMethod.lightning},
  int version = 1,
}) => attempt(
  side: side,
  currency: currency,
  amount: amount,
  premium: premium,
  methods: methods,
  version: version,
).offer!;

void main() {
  group('MyOffer.create', () {
    test('accepts won and dollars and refuses yen', () {
      expect(attempt(currency: Currency.krw).offer, isNotNull);
      expect(attempt(currency: Currency.usd).offer, isNotNull);
      final yen = attempt(currency: Currency.jpy);
      expect(yen.offer, isNull);
      expect(yen.problem, OfferValidationProblem.unsupportedCurrency);
    });

    test('keeps the premium within -50 to 50 percent and finite', () {
      expect(attempt(premium: -50).offer, isNotNull);
      expect(attempt(premium: 50).offer, isNotNull);
      expect(attempt(premium: -50.01).problem, OfferValidationProblem.feeOutOfRange);
      expect(attempt(premium: 50.01).problem, OfferValidationProblem.feeOutOfRange);
      expect(attempt(premium: double.nan).problem, OfferValidationProblem.feeOutOfRange);
      expect(attempt(premium: double.infinity).problem, OfferValidationProblem.feeOutOfRange);
    });

    test('refuses a bad id, no methods and a version below 1', () {
      expect(attempt(id: 'ABCDEF0123456789abcdef0123456789').problem, OfferValidationProblem.invalidId);
      expect(attempt(id: 'abc').problem, OfferValidationProblem.invalidId);
      expect(attempt(methods: const {}).problem, OfferValidationProblem.emptyMethods);
      expect(attempt(version: 0).problem, OfferValidationProblem.invalidVersion);
    });

    test('turns a -0.0 premium into 0.0', () {
      final offer = offerOf(premium: -0.0);
      expect(offer.premium.isNegative, isFalse);
      expect(offer, offerOf(premium: 0.0));
      expect(offer.hashCode, offerOf(premium: 0.0).hashCode);
    });

    test('orders methods as PayMethod.values and keeps them unmodifiable', () {
      final offer = offerOf(methods: {PayMethod.onchain, PayMethod.lightning});
      expect(offer.methods.toList(), [PayMethod.lightning, PayMethod.onchain]);
      expect(() => offer.methods.add(PayMethod.onchain), throwsUnsupportedError);
    });
  });

  group('MyOffer.deduct', () {
    test('reduces the open amount and raises the version', () {
      final result = offerOf(amount: 100000).deduct(money(30000));
      expect(result, isA<OfferReduced>());
      final updated = (result as OfferReduced).updated;
      expect(updated.amount, money(70000));
      expect(updated.version, 2);
      expect(updated.id, offerId);
    });

    test('ends the offer when the whole amount is traded', () {
      expect(offerOf(amount: 100000).deduct(money(100000)), const OfferExhausted());
    });

    test('refuses more than is open', () {
      expect(offerOf(amount: 100000).deduct(money(100001)), const DeductionExceedsOpen());
    });
  });

  group('MyOffer.revise', () {
    test('changes the values and raises the version', () {
      final revised = offerOf().revise(amount: money(5000), methods: {PayMethod.onchain});
      expect(revised.amount, money(5000));
      expect(revised.methods, {PayMethod.onchain});
      expect(revised.version, 2);
      expect(revised.createdAt, made);
    });

    test('refuses values create refuses', () {
      expect(() => offerOf().revise(currency: Currency.jpy), throwsArgumentError);
      expect(() => offerOf().revise(premium: 60), throwsArgumentError);
      expect(() => offerOf().revise(methods: const {}), throwsArgumentError);
    });
  });

  group('classifyOfferEdit', () {
    final base = offerOf();

    test('sees no change', () {
      expect(classifyOfferEdit(base, offerOf()), OfferEditImpact.noChange);
    });

    test('keeps matches when only the amount or the premium changes', () {
      expect(classifyOfferEdit(base, offerOf(amount: 1)), OfferEditImpact.termsOnly);
      expect(classifyOfferEdit(base, offerOf(premium: 2)), OfferEditImpact.termsOnly);
    });

    test('resets matches when the side, the currency or the methods change', () {
      expect(classifyOfferEdit(base, offerOf(side: Side.buy)), OfferEditImpact.identityChanged);
      expect(classifyOfferEdit(base, offerOf(currency: Currency.usd)), OfferEditImpact.identityChanged);
      expect(
        classifyOfferEdit(base, offerOf(methods: {PayMethod.lightning, PayMethod.onchain})),
        OfferEditImpact.identityChanged,
      );
    });
  });

  group('planOfferDelivery', () {
    final offer = offerOf();
    final shown = OfferAudienceEntry(
      offerId: offerId,
      peer: peer,
      state: AudienceState.active,
      room: room,
      last: const AudienceDispatch(
        kind: AudienceDispatchKind.offer,
        noticeNumber: 1,
        version: 1,
        outboxKey: 'k1',
        lost: false,
        published: true,
      ),
    );

    OfferDeliveryPlan plan({
      MyOffer? myOffer,
      AudiencePeerStatus status = AudiencePeerStatus.active,
      bool excluded = false,
      RoomId? usableRoom = room,
      OfferAudienceEntry? entry,
    }) => planOfferDelivery(
      myOffer: myOffer,
      peer: peer,
      peerStatus: status,
      isExcluded: excluded,
      usableRoom: usableRoom,
      currentEntry: entry,
    );

    test('never tells a deleted contact or a stranger anything', () {
      const silent = SkipOfferDelivery(SkipDeliveryReason.notActiveContact);
      for (final status in [AudiencePeerStatus.deleted, AudiencePeerStatus.stranger]) {
        expect(plan(myOffer: offer, status: status), silent);
        expect(plan(myOffer: offer, status: status, entry: shown), silent);
        expect(
          plan(
            myOffer: offer.revise(amount: money(10)),
            status: status,
            entry: shown,
          ),
          silent,
        );
        expect(plan(myOffer: null, status: status, entry: shown), silent);
        expect(plan(myOffer: offer, status: status, excluded: true, entry: shown), silent);
      }
    });

    test('sends nothing without a room', () {
      expect(plan(myOffer: offer, usableRoom: null), const SkipOfferDelivery(SkipDeliveryReason.noUsableRoom));
    });

    test('withdraws once from an excluded contact that was shown the offer, then stays silent', () {
      expect(
        plan(myOffer: offer, excluded: true, entry: shown),
        const SendWithdrawNotice(offerId: offerId, peer: peer, room: room),
      );
      const withdrawn = OfferAudienceEntry(offerId: offerId, peer: peer, state: AudienceState.withdrawn, room: room);
      expect(
        plan(myOffer: offer, excluded: true, entry: withdrawn),
        const SkipOfferDelivery(SkipDeliveryReason.excludedAndNotShown),
      );
      expect(plan(myOffer: offer, excluded: true), const SkipOfferDelivery(SkipDeliveryReason.excludedAndNotShown));
    });

    test('withdraws from a shown contact once I have no offer', () {
      expect(plan(entry: shown), const SendWithdrawNotice(offerId: offerId, peer: peer, room: room));
      expect(plan(), const SkipOfferDelivery(SkipDeliveryReason.excludedAndNotShown));
    });

    test('sends a new or changed offer and skips one already delivered', () {
      expect(plan(myOffer: offer), const SendOfferNotice(offerId: offerId, peer: peer, room: room));
      expect(plan(myOffer: offer, entry: shown), const SkipOfferDelivery(SkipDeliveryReason.alreadyDelivered));
      expect(
        plan(
          myOffer: offer.revise(amount: money(10)),
          entry: shown,
        ),
        const SendOfferNotice(offerId: offerId, peer: peer, room: room),
      );
      expect(
        plan(myOffer: offer, entry: shown, usableRoom: const RoomId('room:2')),
        const SendOfferNotice(offerId: offerId, peer: peer, room: RoomId('room:2')),
      );
    });
  });

  group('evaluateCounterpartyCompatibility', () {
    CounterpartyOfferSummary theirs({
      Side side = Side.buy,
      Currency currency = Currency.krw,
      int amount = 50000,
      MethodSet methods = const {PayMethod.lightning, PayMethod.onchain},
    }) => CounterpartyOfferSummary(
      id: otherId,
      side: side,
      currency: currency,
      amount: money(amount),
      feePct: 1,
      methods: methods,
      createdAt: made,
    );

    test('matches opposite sides in one currency with a shared method', () {
      final result = evaluateCounterpartyCompatibility(offerOf(amount: 100000), theirs());
      expect(result.compatible, isTrue);
      expect(result.sharedMethods, [PayMethod.lightning]);
      expect(result.tradableAmount, money(50000));
      expect(evaluateCounterpartyCompatibility(offerOf(amount: 20000), theirs()).tradableAmount, money(20000));
    });

    test('refuses a missing offer, the same side, another currency or no shared method', () {
      final mine = offerOf();
      for (final result in [
        evaluateCounterpartyCompatibility(null, theirs()),
        evaluateCounterpartyCompatibility(mine, null),
        evaluateCounterpartyCompatibility(mine, theirs(side: Side.sell)),
        evaluateCounterpartyCompatibility(mine, theirs(currency: Currency.usd)),
        evaluateCounterpartyCompatibility(mine, theirs(methods: {PayMethod.onchain})),
      ]) {
        expect(result.compatible, isFalse);
        expect(result.sharedMethods, isEmpty);
        expect(result.tradableAmount, isNull);
      }
    });

    test('treats a -0.0 fee as 0.0', () {
      final a = CounterpartyOfferSummary(
        id: otherId,
        side: Side.buy,
        currency: Currency.krw,
        amount: money(1),
        feePct: -0.0,
        methods: const {PayMethod.lightning},
        createdAt: made,
      );
      final b = CounterpartyOfferSummary(
        id: otherId,
        side: Side.buy,
        currency: Currency.krw,
        amount: money(1),
        feePct: 0.0,
        methods: const {PayMethod.lightning},
        createdAt: made,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  test('toString never shows offer values', () {
    expect(offerOf().toString(), 'MyOffer(<redacted>)');
    final summary = CounterpartyOfferSummary(
      id: otherId,
      side: Side.buy,
      currency: Currency.krw,
      amount: money(123456),
      feePct: 1,
      methods: const {PayMethod.lightning},
      createdAt: made,
    );
    expect(summary.toString(), 'CounterpartyOfferSummary(<redacted>)');
    const entry = OfferAudienceEntry(offerId: offerId, peer: peer, state: AudienceState.active);
    expect(entry.toString(), isNot(contains(peer.hex)));
  });
}
