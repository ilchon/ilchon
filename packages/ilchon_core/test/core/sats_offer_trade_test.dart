import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

const _sats = OfferUnit.sats;

Money _m(int minor) => Money.fromMinor(minor)!;

OfferInput _satsOffer(int sats, {Currency quote = Currency.krw}) => OfferInput(
  side: Side.sell,
  currency: quote,
  amount: _m(sats),
  feePct: 0,
  methods: const {PayMethod.lightning},
  unit: _sats,
);

void main() {
  group('a sats offer through the core', () {
    late Rig r;
    late RealCore seller, buyer;
    late PeerId sellerPeer, buyerPeer;
    late String offerId;
    const err = Err<void, IlchonFailure>(IlchonFailure.invalidAmount);
    const ok = Ok<void, IlchonFailure>(null);

    setUp(() async {
      r = Rig();
      seller = await r.make(wordsA);
      buyer = await r.make(wordsB);
      await r.pair(seller, buyer);
      sellerPeer = seller.me.current!.pubkey;
      buyerPeer = buyer.me.current!.pubkey;
      expect(await seller.postOffer(_satsOffer(500000)), ok);
      await r.settle();
      offerId = buyer.contactOffers.current.single.offer.id;
      expect(await buyer.openTrade(sellerPeer, offerId: offerId), const Ok<void, CoreFailure>(null));
    });
    tearDown(() => r.close());

    Iterable<DoneLine> marks(RealCore core, PeerId peer) => core.tradeView(peer).current!.entries.whereType<DoneLine>();

    test('the contact receives the amount in sats, not in fiat', () {
      final mine = seller.myOffer.current!.offer;
      expect((mine.unit, mine.amount.minor, mine.currency), (_sats, 500000, Currency.krw));
      final theirs = buyer.contactOffers.current.single.offer;
      expect((theirs.unit, theirs.amount.minor, theirs.currency), (_sats, 500000, Currency.krw));
      expect(buyer.tradeView(sellerPeer).current!.theirOffer!.unit, _sats);
    });

    test('a partial trade in sats leaves the rest in sats on both sides', () async {
      expect(await seller.markDone(buyerPeer, _m(200000), unit: _sats), ok);
      await r.settle();

      final mine = seller.myOffer.current!.offer;
      expect((mine.id, mine.unit, mine.amount.minor), (offerId, _sats, 300000));
      final theirs = buyer.contactOffers.current.single.offer;
      expect((theirs.id, theirs.unit, theirs.amount.minor), (offerId, _sats, 300000));
      for (final line in [...marks(seller, buyerPeer), ...marks(buyer, sellerPeer)]) {
        expect((line.unit, line.amount.minor, line.isForCurrentTrade), (_sats, 200000, true));
      }
    });

    test('completing from both sides, or twice, takes the amount off once', () async {
      expect(await seller.markDone(buyerPeer, _m(200000), unit: _sats), ok);
      // A repeat mark before the buyer confirms is refused and deducts nothing more.
      expect(await seller.markDone(buyerPeer, _m(200000), unit: _sats), err);
      await r.settle();
      expect(await buyer.markDone(sellerPeer, _m(200000), unit: _sats), ok);
      await r.settle();
      expect(seller.myOffer.current!.offer.amount.minor, 300000);
      expect(buyer.contactOffers.current.single.offer.amount.minor, 300000);

      // Both sides confirmed, so that round is settled and the next one may start.
      // A repeat mark inside the same unconfirmed round is refused and changes nothing.
      expect(await buyer.markDone(sellerPeer, _m(100000), unit: _sats), ok);
      expect(await buyer.markDone(sellerPeer, _m(100000), unit: _sats), err);
      await r.settle();
      expect(seller.myOffer.current!.offer.amount.minor, 300000);
      expect(buyer.contactOffers.current.single.offer.amount.minor, 300000);
    });

    test('the buyer may mark first and the seller deducts once', () async {
      expect(await buyer.markDone(sellerPeer, _m(200000), unit: _sats), ok);
      await r.settle();
      expect(await seller.markDone(buyerPeer, _m(200000), unit: _sats), ok);
      await r.settle();
      expect(seller.myOffer.current!.offer.amount.minor, 300000);
      expect(buyer.contactOffers.current.single.offer.amount.minor, 300000);
    });

    test('completing the remaining 300,000 sats withdraws the offer', () async {
      expect(await seller.markDone(buyerPeer, _m(200000), unit: _sats), ok);
      await r.settle();
      expect(await buyer.markDone(sellerPeer, _m(200000), unit: _sats), ok);
      await r.settle();

      expect(await seller.markDone(buyerPeer, _m(300000), unit: _sats), ok);
      await r.settle();
      expect(seller.myOffer.current, isNull);
      expect(buyer.contactOffers.current, isEmpty);
      expect(buyer.tradeView(sellerPeer).current!.theirOffer, isNull);

      expect(await buyer.markDone(sellerPeer, _m(300000), unit: _sats), ok);
      await r.settle();
      expect(seller.myOffer.current, isNull);
    });

    test('more than the remaining sats is refused', () async {
      expect(await seller.markDone(buyerPeer, _m(200000), unit: _sats), ok);
      await r.settle();
      expect(await buyer.markDone(sellerPeer, _m(200000), unit: _sats), ok);
      await r.settle();
      expect(await seller.markDone(buyerPeer, _m(300001), unit: _sats), err);
      expect(seller.myOffer.current!.offer.amount.minor, 300000);
    });
  });

  group('asksOverBigInt', () {
    // One bitcoin costs 100,000,000 won, so 100,000 won is worth exactly 100,000 sats.
    const rate = 100000000.0;
    final bound = Money.fromMinor(100000)!;
    final beyondSafeInt = BigInt.parse('9007199254740992');

    test('flags an invoice above 2^53 - 1 sats that the JS-safe asksOver cannot represent', () {
      expect(asksOverBigInt(beyondSafeInt, bound, Currency.krw, rate, 0), isTrue);
      expect(asksOverBigInt(BigInt.parse('90071992547409920000'), bound, Currency.krw, rate, 0), isTrue);
      // asksOver stays as it is: it answers only for 0 to 2^53 - 1 and never flags an amount outside that.
      expect(asksOver(9007199254740991, bound, Currency.krw, rate, 0), isTrue);
    });

    test('is false without a usable rate', () {
      expect(asksOverBigInt(beyondSafeInt, bound, Currency.krw, null, 0), isFalse);
      expect(asksOverBigInt(beyondSafeInt, bound, Currency.krw, double.nan, 0), isFalse);
      expect(asksOverBigInt(beyondSafeInt, bound, Currency.krw, 0, 0), isFalse);
    });

    test('keeps the 3 percent tolerance of asksOver below the safe-integer limit', () {
      expect(asksOverBigInt(BigInt.from(100000), bound, Currency.krw, rate, 0), isFalse);
      expect(asksOverBigInt(BigInt.from(103000), bound, Currency.krw, rate, 0), isFalse);
      expect(asksOverBigInt(BigInt.from(103001), bound, Currency.krw, rate, 0), isTrue);
      for (final sats in [0, 1, 99999, 100000, 103000, 103001, 200000, 9007199254740991]) {
        expect(
          asksOverBigInt(BigInt.from(sats), bound, Currency.krw, rate, 0),
          asksOver(sats, bound, Currency.krw, rate, 0),
          reason: '$sats',
        );
      }
    });

    test('follows the premium like asksOver', () {
      // A 10 percent premium makes the bound worth 90,909.09 sats, so 100,000 sats is over.
      expect(asksOverBigInt(BigInt.from(100000), bound, Currency.krw, rate, 10), isTrue);
      expect(
        asksOverBigInt(BigInt.from(100000), bound, Currency.krw, rate, 10),
        asksOver(100000, bound, Currency.krw, rate, 10),
      );
    });
  });

  group('asksOverSats', () {
    final bound = Money.fromMinor(500000)!;

    test('allows up to 0.5 percent above a sats bound', () {
      expect(asksOverSats(BigInt.from(500000), bound), isFalse);
      expect(asksOverSats(BigInt.from(499999), bound), isFalse);
      expect(asksOverSats(BigInt.from(502500), bound), isFalse);
    });

    test('flags anything beyond the 0.5 percent tolerance', () {
      expect(asksOverSats(BigInt.from(502501), bound), isTrue);
      expect(asksOverSats(BigInt.from(505000), bound), isTrue);
      expect(asksOverSats(BigInt.parse('9007199254740992'), bound), isTrue);
    });

    test('is exact at the edge for a different bound', () {
      final small = Money.fromMinor(1000)!;
      expect(asksOverSats(BigInt.from(1005), small), isFalse);
      expect(asksOverSats(BigInt.from(1006), small), isTrue);
    });
  });
}
