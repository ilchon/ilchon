import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

const _first = 'bitcoin:bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4?amount=0.001';
const _second = 'bitcoin:1BoatSLRHtKNngkdXEeobR76b53LETtpyT?amount=0.001';

OfferInput _offer(Currency currency, Side side) => OfferInput(
  side: side,
  currency: currency,
  amount: Money.fromMinor(200000)!,
  feePct: 0,
  methods: const {PayMethod.onchain},
);

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());

  test('the selected offer determines the role, currency and latest payable card', () async {
    final seller = await r.make(wordsA), buyer = await r.make(wordsB);
    await r.pair(seller, buyer);
    final sellerId = seller.me.current!.pubkey, buyerId = buyer.me.current!.pubkey;
    final sellerRoom = seller.tradeView(buyerId), buyerRoom = buyer.tradeView(sellerId);
    expect(sellerRoom.current!.basis, isNull);
    expect(sellerRoom.current!.paymentCard, isNull);

    await seller.postOffer(_offer(Currency.usd, Side.sell));
    await buyer.postOffer(_offer(Currency.krw, Side.buy));
    await r.settle();
    final offer = buyer.contactOffers.current.single.offer;
    await buyer.openTrade(sellerId, offerId: offer.id);
    expect(buyerRoom.current!.myOffer!.currency, Currency.krw);
    expect(buyerRoom.current!.basis!.offer.id, offer.id);
    expect(buyerRoom.current!.basis!.mySide, Side.buy);
    expect(sellerRoom.current!.basis!.mySide, Side.sell);

    await buyer.sendChat(sellerId, _first);
    await r.settle();
    final first = sellerRoom.current!.entries.whereType<ChatLine>().single;
    expect(sellerRoom.current!.paymentCard, (lineId: first.id, part: 0));
    expect(buyerRoom.current!.paymentCard, (lineId: first.id, part: 0));
    expect(await seller.sendChat(buyerId, _second), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));

    await seller.markDone(buyerId, Money.fromMinor(1050)!);
    await r.settle();
    final done = buyerRoom.current!.entries.whereType<DoneLine>().single;
    expect(done.currency, Currency.usd);
    expect(done.amount.minor, 1050);
    expect(sellerRoom.current!.paymentCard, isNull);

    await buyer.sendChat(sellerId, '$_first $_second');
    await r.settle();
    final latest = sellerRoom.current!.entries.whereType<ChatLine>().last;
    final part = splitPaymentText(latest.text)
        .indexWhere((token) => token.request?.id == paymentRequestOf(_second)!.id);
    expect(part, greaterThan(0));
    expect(sellerRoom.current!.paymentCard, (lineId: latest.id, part: part));

    await seller.withdrawOffer();
    await r.settle();
    expect(sellerRoom.current!.paymentCard, isNull);
    expect(buyerRoom.current!.basis!.paymentAvailable, isFalse);
  });
}
