import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

const _week = 604800000;
const _weekAndGrace = 608400000;
const _id = '0123456789abcdef0123456789abcdef';

OfferInput _offer(int amount) => OfferInput(
  side: Side.sell,
  currency: Currency.krw,
  amount: Money.fromMinor(amount)!,
  feePct: 2.75,
  methods: const {PayMethod.lightning},
);

MyOffer _myOffer({required Instant postedAt, OfferUnit unit = OfferUnit.fiat}) {
  final made = MyOffer.create(
    id: _id,
    side: Side.sell,
    currency: Currency.krw,
    amount: Money.fromMinor(500000)!,
    premium: 0,
    methods: const {PayMethod.lightning},
    createdAt: const Instant(1800000000000),
    version: 1,
    postedAt: postedAt,
    unit: unit,
  );
  expect(made.problem, isNull);
  return made.offer!;
}

void main() {
  group('the expiry of my offer', () {
    test('is seven days after it was posted', () {
      for (final unit in OfferUnit.values) {
        final offer = _myOffer(postedAt: const Instant(1800000123456), unit: unit);
        expect(offer.unit, unit);
        expect(offer.expiresAt.epochMs - offer.postedAt.epochMs, _week);
        expect(offer.expiresAt, const Instant(1800000123456 + _week));
      }
    });

    test('moves with the time a revision is posted, not with the time it was first made', () {
      final first = _myOffer(postedAt: const Instant(1800000000000));
      final revised = first.revise(amount: Money.fromMinor(400000)!, postedAt: const Instant(1800000500000));
      expect(revised.createdAt, first.createdAt);
      expect(revised.expiresAt.epochMs - revised.postedAt.epochMs, _week);
      expect(revised.expiresAt, const Instant(1800000500000 + _week));
    });
  });

  group('an offer that is not withdrawn', () {
    late Rig r;
    setUp(() => r = Rig());
    tearDown(() => r.close());

    test('is still on show one millisecond before its expiry', () async {
      final a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final postedAt = a.myOffer.current!.postedAt;
      expect(b.contactOffers.current, hasLength(1));

      r.clock.setWallClock(Instant(postedAt.epochMs + _week - 1));
      await a.setHidden(true);
      await a.setHidden(false);
      await r.settle();
      expect(a.myOffer.current, isNotNull);
      expect(a.myOffer.current!.postedAt, postedAt);
      expect(b.contactOffers.current, hasLength(1));
    });

    test('is withdrawn from me and from an online contact once seven days have passed', () async {
      final a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final postedAt = a.myOffer.current!.postedAt;
      final ap = a.me.current!.pubkey;
      expect(b.contactOffers.current, hasLength(1));
      await b.openTrade(ap, offerId: b.contactOffers.current.single.offer.id);
      expect(b.tradeView(ap).current!.theirOffer, isNotNull);

      r.clock.setWallClock(Instant(postedAt.epochMs + _week));
      await a.setHidden(true);
      await a.setHidden(false);
      await r.settle();
      expect(a.myOffer.current, isNull);
      expect(b.contactOffers.current, isEmpty);
      expect(b.tradeView(ap).current!.theirOffer, isNull);
    });

    test('is not shown again after a restart past its expiry', () async {
      var a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final postedAt = a.myOffer.current!.postedAt;
      await a.dispose();

      r.clock.setWallClock(Instant(postedAt.epochMs + _week));
      a = await r.make(wordsA);
      await r.settle();
      expect(a.myOffer.current, isNull);
      expect(b.contactOffers.current, isEmpty);
    });
  });

  group('an offer I received while the sender is offline', () {
    late Rig r;
    setUp(() => r = Rig());
    tearDown(() => r.close());

    test('goes away once more than seven days and one hour have passed since it arrived', () async {
      final a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final ap = a.me.current!.pubkey;
      final received = b.contactOffers.current.single;
      await b.openTrade(ap, offerId: received.offer.id);
      r.relay.endpoint(ap).setOnline(false);

      r.clock.setWallClock(Instant(received.receivedAt.epochMs + _week));
      await b.reconnect();
      expect(b.contactOffers.current, hasLength(1));
      expect(b.tradeView(ap).current!.theirOffer, isNotNull);

      r.clock.setWallClock(Instant(received.receivedAt.epochMs + _weekAndGrace));
      await b.reconnect();
      expect(b.contactOffers.current, hasLength(1));
      expect(b.tradeView(ap).current!.theirOffer, isNotNull);

      r.clock.setWallClock(Instant(received.receivedAt.epochMs + _weekAndGrace + 1));
      await b.reconnect();
      expect(b.contactOffers.current, isEmpty);
      expect(b.tradeView(ap).current!.theirOffer, isNull);
    });

    test('does not come back as an active offer after the receiver restarts', () async {
      final a = await r.make(wordsA);
      var b = await r.make(wordsB);
      await r.pair(a, b);
      expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final ap = a.me.current!.pubkey;
      final receivedAt = b.contactOffers.current.single.receivedAt;
      r.relay.endpoint(ap).setOnline(false);
      await b.dispose();

      r.clock.setWallClock(Instant(receivedAt.epochMs + _weekAndGrace + 1));
      b = await r.make(wordsB);
      await r.settle();
      expect(b.contactOffers.current, isEmpty);
      expect(b.tradeView(ap).current!.theirOffer, isNull);
    });
  });
}
