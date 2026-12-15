import 'package:ilchon_core/ilchon_core.dart' show Currency, OfferPosted, OfferUnit, parseOfferNotice;
import 'package:ilchon_core/src/domain/wire/wire.dart';
import 'package:test/test.dart';

const _id = '0123456789abcdef0123456789abcdef';
const _offerId = 'fedcba9876543210fedcba9876543210';
const _noticeSize = 384;
const _maxN = 9007199254740991;

OfferMsg _offer({
  OfferUnit? unit,
  Currency currency = Currency.krw,
  num n = 2,
  num amountMinor = 500000,
  num feePct = 1.5,
  MethodSet methods = const {PayMethod.lightning},
  num createdAt = 1700000000000,
}) => OfferMsg(
  unit == null
      ? WireOfferNotice(
          id: _id,
          n: n,
          side: Side.sell,
          currency: currency,
          amountMinor: amountMinor,
          feePct: feePct,
          methods: methods,
          createdAt: createdAt,
        )
      : WireOfferNotice(
          id: _id,
          n: n,
          side: Side.sell,
          currency: currency,
          amountMinor: amountMinor,
          feePct: feePct,
          methods: methods,
          createdAt: createdAt,
          unit: unit,
        ),
);

Done _done({OfferUnit? unit, Currency currency = Currency.krw, num amountMinor = 200000}) => unit == null
    ? Done(id: _id, offerId: _offerId, amountMinor: amountMinor, currency: currency)
    : Done(id: _id, offerId: _offerId, amountMinor: amountMinor, currency: currency, unit: unit);

WireOfferNotice _noticeOf(WireMessage? m) => (m! as OfferMsg).notice;

void main() {
  group('a sats offer on the wire', () {
    test('writes SATS as the currency and reads the unit and the quote currency back', () {
      final message = _offer(unit: OfferUnit.sats);
      final text = encodeWire(message);
      expect(text, contains('"currency":"SATS"'));
      expect(text, isNot(contains('"currency":"KRW"')));
      expect(text, contains('"amountMinor":500000'));

      final back = _noticeOf(decodeWire(text));
      expect(back.unit, OfferUnit.sats);
      expect(back.currency, Currency.krw);
      expect(back.amountMinor, 500000);
      expect(decodeWire(text), message);
    });

    for (final currency in Currency.values) {
      test('keeps the ${currency.code} quote through a round trip', () {
        final message = _offer(unit: OfferUnit.sats, currency: currency);
        final text = encodeWire(message);
        expect(text, contains('"currency":"SATS"'));
        final back = _noticeOf(decodeWire(text));
        expect((back.unit, back.currency, back.amountMinor), (OfferUnit.sats, currency, 500000));
        expect(decodeWire(padWire(message)), message);
      });
    }

    test('reads a written SATS currency with and without a quote currency', () {
      const open = '{"t":"offer","id":"$_id","n":2,"side":"sell","currency":"SATS","amountMinor":500000,"feePct":0,';
      const close = '"methods":["lightning"],"createdAt":1700000000000}';
      final plain = _noticeOf(decodeWire('$open$close'));
      expect((plain.unit, plain.currency), (OfferUnit.sats, Currency.krw));
      final quoted = _noticeOf(decodeWire('$open"quoteCurrency":"KRW",$close'));
      expect((quoted.unit, quoted.currency), (OfferUnit.sats, Currency.krw));
    });

    test('pads to the notice size, the longest offer included', () {
      final shortest = _offer(
        unit: OfferUnit.sats,
        n: 1,
        amountMinor: 1,
        feePct: 0,
        methods: const {PayMethod.onchain},
        createdAt: 0,
      );
      final longest = _offer(
        unit: OfferUnit.sats,
        currency: Currency.usd,
        n: _maxN,
        amountMinor: 999999999999,
        feePct: -0.0000012345678901234567,
        methods: const {PayMethod.lightning, PayMethod.onchain},
        createdAt: 9999999999999,
      );
      for (final message in [_offer(unit: OfferUnit.sats), shortest, longest]) {
        expect(escapedLen(padWire(message)), _noticeSize);
        expect(decodeWire(padWire(message)), message);
      }
    });

    test('is parsed by the receiver as sats with its quote currency', () {
      final posted = parseOfferNotice({
        't': 'offer',
        'id': _id,
        'n': 2,
        'side': 'sell',
        'currency': 'SATS',
        'amountMinor': 500000,
        'feePct': 0,
        'methods': ['lightning'],
        'createdAt': 1700000000000,
      });
      final notice = (posted! as OfferPosted).offer;
      expect((notice.unit, notice.currency, notice.amount.minor), (OfferUnit.sats, Currency.krw, 500000));
    });
  });

  group('a sats completion on the wire', () {
    test('writes SATS as the currency and reads the unit back', () {
      final message = _done(unit: OfferUnit.sats);
      final text = encodeWire(message);
      expect(text, contains('"currency":"SATS"'));
      expect(text, isNot(contains('"currency":"KRW"')));
      final back = decodeWire(text)! as Done;
      expect((back.unit, back.currency, back.amountMinor), (OfferUnit.sats, Currency.krw, 200000));
      expect(back, message);
    });

    for (final currency in Currency.values) {
      test('keeps the ${currency.code} quote through a round trip', () {
        final message = _done(unit: OfferUnit.sats, currency: currency);
        final back = decodeWire(padWire(message))! as Done;
        expect((back.unit, back.currency), (OfferUnit.sats, currency));
        expect(back, message);
      });
    }

    test('pads to the notice size, the largest amount included', () {
      for (final message in [
        _done(unit: OfferUnit.sats),
        _done(unit: OfferUnit.sats, currency: Currency.usd, amountMinor: 999999999999),
        _done(unit: OfferUnit.sats, amountMinor: _maxN),
      ]) {
        expect(escapedLen(padWire(message)), _noticeSize);
        expect(decodeWire(padWire(message)), message);
      }
    });

    test('differs from the same completion in fiat', () {
      expect(_done(unit: OfferUnit.sats), isNot(_done(unit: OfferUnit.fiat)));
      expect(_offer(unit: OfferUnit.sats), isNot(_offer(unit: OfferUnit.fiat)));
    });
  });

  group('fiat on the wire stays as it was', () {
    const offerText =
        '{"t":"offer","id":"$_id","n":2,"side":"sell","currency":"KRW","amountMinor":150000,"feePct":1.5,'
        '"methods":["lightning"],"createdAt":1700000000000}';
    const doneText = '{"t":"done","id":"$_id","offerId":"$_offerId","amountMinor":150000,"currency":"KRW"}';

    for (final unit in <OfferUnit?>[null, OfferUnit.fiat]) {
      test('an offer with unit ${unit?.name ?? 'left out'} encodes to the same text as before', () {
        final message = _offer(unit: unit, amountMinor: 150000);
        expect(encodeWire(message), offerText);
        expect(encodeWire(message), isNot(contains('quoteCurrency')));
        expect(escapedLen(padWire(message)), _noticeSize);
      });

      test('a completion with unit ${unit?.name ?? 'left out'} encodes to the same text as before', () {
        final message = _done(unit: unit, amountMinor: 150000);
        expect(encodeWire(message), doneText);
        expect(encodeWire(message), isNot(contains('quoteCurrency')));
        expect(escapedLen(padWire(message)), _noticeSize);
      });
    }

    test('the old text reads as fiat', () {
      final offer = _noticeOf(decodeWire(offerText));
      expect((offer.unit, offer.currency, offer.amountMinor), (OfferUnit.fiat, Currency.krw, 150000));
      final done = decodeWire(doneText)! as Done;
      expect((done.unit, done.currency, done.amountMinor), (OfferUnit.fiat, Currency.krw, 150000));
    });

    test('every currency stays itself', () {
      for (final currency in Currency.values) {
        final text = encodeWire(_offer(unit: OfferUnit.fiat, currency: currency));
        expect(text, contains('"currency":"${currency.code}"'));
        expect(_noticeOf(decodeWire(text)).unit, OfferUnit.fiat);
      }
    });
  });
}
