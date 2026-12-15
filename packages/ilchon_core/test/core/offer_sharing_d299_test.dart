import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, pin, wordsA, wordsB, wordsC;

/// Decision 299: who receives a NEW offer is decided by `defaultAudience` (a contact is on unless excluded),
/// while `audience` is the live sharing state of the offer that is on show right now.
OfferInput _offer(
  int amount, {
  Side side = Side.sell,
  Currency currency = Currency.krw,
  OfferUnit unit = OfferUnit.fiat,
}) => OfferInput(
  side: side,
  currency: currency,
  amount: Money.fromMinor(amount)!,
  feePct: 1,
  methods: const {PayMethod.lightning},
  unit: unit,
);

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());

  final secondOffers = <String, OfferInput>{
    'the same shape': _offer(200),
    'the other side': _offer(200, side: Side.buy),
    'the other currency': _offer(20000, currency: Currency.usd),
    'the other unit': _offer(200000, unit: OfferUnit.sats),
  };

  for (final MapEntry(key: name, value: second) in secondOffers.entries) {
    test('OF-13: a contact added during offer O1 is off for O1 but on by default for O2 ($name)', () async {
      final a = await r.make(wordsA);
      final b = await r.make(wordsB);
      final bp = b.me.current!.pubkey;

      expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
      final first = a.myOffer.current!.offer.id;
      await r.settle();
      await r.pair(a, b);

      // O1 is not shared with the newcomer, yet the newcomer is not excluded.
      expect(a.audience.current[bp], isFalse);
      expect(a.defaultAudience.current[bp], isTrue);
      expect(b.contactOffers.current, isEmpty);
      expect(r.relay.sent.where((m) => m.peer == bp && m.type == 'offer'), isEmpty);

      // No include(bp) anywhere: withdrawing O1 and posting O2 reaches the newcomer by default.
      expect(await a.withdrawOffer(), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(a.audience.current[bp], isTrue);
      expect(a.defaultAudience.current[bp], isTrue);
      expect(await a.postOffer(second), const Ok<void, IlchonFailure>(null));
      await r.settle();

      final secondId = a.myOffer.current!.offer.id;
      expect(secondId, isNot(first));
      expect(b.contactOffers.current.single.offer.id, secondId);
      expect(a.audience.current[bp], isTrue);
      expect(a.defaultAudience.current[bp], isTrue);
    });
  }

  test('OF-13: viewing the audience does not change what a later offer does', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    final bp = b.me.current!.pubkey;
    expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
    await r.pair(a, b);
    expect(a.audience.current[bp], isFalse);
    expect(a.defaultAudience.current[bp], isTrue);

    // The live state of O1 stays off while O1 is on show, however often it is read.
    await r.settle();
    expect(a.audience.current[bp], isFalse);
    expect(a.defaultAudience.current[bp], isTrue);
    expect(b.contactOffers.current, isEmpty);
  });

  test('OF-NEW-20: an excluded contact stays excluded after removal and re-pairing', () async {
    final a = await r.make(wordsA);
    final d = await r.make(wordsC);
    final ap = a.me.current!.pubkey;
    final dp = d.me.current!.pubkey;
    await r.pair(a, d);
    expect(a.defaultAudience.current[dp], isTrue);

    expect(await a.exclude(dp), const Ok<void, IlchonFailure>(null));
    expect(a.defaultAudience.current[dp], isFalse);
    expect(a.audience.current[dp], isFalse);

    await a.deleteContact(dp);
    await r.settle();
    await r.clock.advance(const Duration(milliseconds: 1));
    await r.pair(a, d);
    expect(a.contacts.current.map((c) => c.peer), contains(dp));
    expect(a.defaultAudience.current[dp], isFalse);
    expect(a.audience.current[dp], isFalse);

    // O1 does not reach D.
    expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(d.contactOffers.current, isEmpty);
    expect(a.audience.current[dp], isFalse);

    // Nor does a new O2 after O1 is withdrawn.
    expect(await a.withdrawOffer(), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(await a.postOffer(_offer(200)), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(d.contactOffers.current, isEmpty);
    expect(a.defaultAudience.current[dp], isFalse);
    expect(a.audience.current[dp], isFalse);
    expect(r.relay.sent.where((m) => m.sender == ap && m.peer == dp && m.type == 'offer'), isEmpty);
  });

  test('OF-NEW-20: one excluded contact does not keep a neighbour from the next offer', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    final c = await r.make(wordsC);
    final bp = b.me.current!.pubkey;
    final cp = c.me.current!.pubkey;
    await r.pair(a, b);
    await r.pair(a, c);
    expect(await a.exclude(cp), const Ok<void, IlchonFailure>(null));

    expect(a.defaultAudience.current, {bp: true, cp: false});
    expect(await a.postOffer(_offer(100)), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(b.contactOffers.current.single.offer.amount.minor, 100);
    expect(c.contactOffers.current, isEmpty);
    expect(a.audience.current, {bp: true, cp: false});
  });

  test('OF-12: contacts restored from the 12 words start excluded and receive nothing until included', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    final c = await r.make(wordsC);
    final bp = b.me.current!.pubkey;
    final cp = c.me.current!.pubkey;
    await r.pair(a, b);
    await r.pair(a, c);
    await r.settle();
    expect(await a.openSecretView(pin: pin), isA<Ok<void, IlchonFailure>>());
    expect(a.secretWords.current!.join(' '), wordsA);
    await a.resetAll();
    await a.dispose();

    a = await r.make(wordsA, restore: true);
    await r.settle();
    expect(a.contacts.current.map((v) => v.peer).toSet(), {bp, cp});
    expect(a.defaultAudience.current, {bp: false, cp: false});
    expect(a.audience.current, {bp: false, cp: false});

    final offset = r.relay.sent.length;
    expect(await a.postOffer(_offer(43219)), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(r.relay.sent.skip(offset).where((m) => m.sender == a.me.current!.pubkey && m.type == 'offer'), isEmpty);
    expect(b.contactOffers.current, isEmpty);
    expect(c.contactOffers.current, isEmpty);
    expect(a.audience.current, {bp: false, cp: false});

    // An explicit include turns the contact on, and only that contact.
    expect(await a.include(bp), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(a.defaultAudience.current, {bp: true, cp: false});
    expect(b.contactOffers.current.single.offer.amount.minor, 43219);
    expect(c.contactOffers.current, isEmpty);
  });
}
