import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, offer, wordsA, wordsB, wordsC;

void main() {
  for (final sharesWithA in [true, false]) {
    test(
      sharesWithA
          ? 'a new sale shared with both peers can change the prior trade basis'
          : 'a sale shared only with C preserves the opposite role in the A trade',
      () async {
        final rig = Rig();
        addTearDown(rig.close);
        final a = await rig.make(wordsA);
        final b = await rig.make(wordsB);
        final c = await rig.make(wordsC);
        await rig.pair(a, b);
        await rig.pair(b, c);
        final aId = a.me.current!.pubkey;
        final bId = b.me.current!.pubkey;
        final cId = c.me.current!.pubkey;
        final aWithB = a.tradeView(bId);
        final bWithA = b.tradeView(aId);
        final bWithC = b.tradeView(cId);
        final cWithB = c.tradeView(bId);

        expect(await a.postOffer(offer(100000)), const Ok<void, IlchonFailure>(null));
        await rig.settle();
        final first = bWithA.current!.theirOffer!;
        expect(await b.openTrade(aId, offerId: first.id), const Ok<void, CoreFailure>(null));
        expect(bWithA.current!.basis!.offer.id, first.id);
        expect(bWithA.current!.basis!.mySide, Side.buy);
        expect(aWithB.current!.basis!.mySide, Side.sell);

        if (!sharesWithA) {
          expect(await b.exclude(aId), const Ok<void, IlchonFailure>(null));
        }
        expect(await b.postOffer(offer(200000)), const Ok<void, IlchonFailure>(null));
        await rig.settle();

        final second = cWithB.current!.theirOffer!;
        expect(second.id, isNot(first.id));
        expect(second.amount.minor, 200000);
        expect(aWithB.current!.theirOffer?.id, sharesWithA ? second.id : null);
        expect(aWithB.current!.basis!.offer.id, first.id);
        expect(aWithB.current!.basis!.mySide, Side.sell);
        expect(cWithB.current!.basis, isNull);
        final expectedOfferForA = sharesWithA ? second.id : first.id;
        final expectedSideForA = sharesWithA ? Side.sell : Side.buy;
        expect(bWithA.current!.basis!.offer.id, expectedOfferForA);
        expect(bWithA.current!.basis!.mySide, expectedSideForA);

        expect(await c.openTrade(bId, offerId: second.id), const Ok<void, CoreFailure>(null));
        expect(cWithB.current!.basis!.offer.id, second.id);
        expect(cWithB.current!.basis!.mySide, Side.buy);
        expect(bWithC.current!.basis!.offer.id, second.id);
        expect(bWithC.current!.basis!.mySide, Side.sell);
        expect(bWithA.current!.basis!.offer.id, expectedOfferForA);
        expect(bWithA.current!.basis!.mySide, expectedSideForA);
      },
    );
  }
}
