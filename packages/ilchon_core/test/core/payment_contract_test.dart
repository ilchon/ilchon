import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

const request = 'bitcoin:bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4?amount=0.0012';
void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());
  for (final mine in [true, false]) {
    test(
      'TR-NEW-8 payment retry revalidates ${mine ? 'excluded own offer' : 'withdrawn peer offer'} before sending',
      () async {
        final a = await r.make(wordsA), b = await r.make(wordsB);
        await r.pair(a, b);
        final ap = a.me.current!.pubkey, bp = b.me.current!.pubkey;
        await a.postOffer(
          OfferInput(
            side: mine ? Side.buy : Side.sell,
            currency: Currency.krw,
            amount: Money.fromMinor(100)!,
            feePct: 0,
            methods: const {PayMethod.onchain},
          ),
        );
        await r.settle();
        final sender = mine ? a : b;
        final peer = mine ? bp : ap;
        if (!mine) await b.openTrade(ap, offerId: b.contactOffers.current.single.offer.id);
        final net = r.relay.endpoint(sender.me.current!.pubkey);
        net.setOnline(false);
        await sender.sendChat(peer, request);
        final line = sender.tradeView(peer).current!.entries.whereType<ChatLine>().single;
        expect(line.delivery, Delivery.failed);
        if (mine) {
          await a.exclude(bp);
        } else {
          await a.withdrawOffer();
        }
        net.setOnline(true);
        await r.settle();
        final before = net.handed.length;
        expect(await sender.retryChat(peer, line.id), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));
        await r.settle();
        expect(net.handed.length, before);
        expect(sender.tradeView(peer).current!.entries.whereType<ChatLine>().single.delivery, Delivery.failed);
      },
    );
  }

  test(
    'a pasted payment must use the selected method and a failed payment cannot move to a replacement offer',
    () async {
      final a = await r.make(wordsA), b = await r.make(wordsB);
      await r.pair(a, b);
      final ap = a.me.current!.pubkey, bp = b.me.current!.pubkey;
      OfferInput buy(Currency currency, PayMethod method) =>
          OfferInput(side: Side.buy, currency: currency, amount: Money.fromMinor(100)!, feePct: 0, methods: {method});

      await a.postOffer(buy(Currency.krw, PayMethod.lightning));
      await r.settle();
      expect(await a.sendChat(bp, request), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));
      expect(a.tradeView(bp).current!.entries, isEmpty);

      await a.postOffer(buy(Currency.krw, PayMethod.onchain));
      await r.settle();
      final port = r.relay.endpoint(ap);
      port.failNextSend = NetFailure.offline;
      expect(await a.sendChat(bp, request), const Ok<void, IlchonFailure>(null));
      final failed = a.tradeView(bp).current!.entries.whereType<ChatLine>().single;
      expect(failed.delivery, Delivery.failed);

      await a.postOffer(buy(Currency.usd, PayMethod.onchain));
      await r.settle();
      expect(await a.retryChat(bp, failed.id), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));
      expect(await a.sendChat(bp, request), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(b.tradeView(ap).current!.entries.whereType<ChatLine>().single.id, isNot(failed.id));
    },
  );
}
