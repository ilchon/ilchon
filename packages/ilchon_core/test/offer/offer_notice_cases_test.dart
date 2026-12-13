@Tags(['web'])
library;

import 'dart:convert';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

const _rest =
    '"id":"0123456789abcdef0123456789abcdef","n":2,"amountMinor":150000,"feePct":1.5,'
    '"methods":["lightning"],"createdAt":1700000000000';

ReceivedNotice? _parse(String json) => parseOfferNotice(jsonDecode(json) as Map<String, Object?>);

const _id = '0123456789abcdef0123456789abcdef';
const _otherId = 'fedcba9876543210fedcba9876543210';

OfferNotice _notice({
  String id = _id,
  int n = 2,
  Side side = Side.buy,
  Currency currency = Currency.krw,
  double feePct = 1.5,
  Set<PayMethod> methods = const {PayMethod.lightning},
}) => OfferNotice(
  id: id,
  n: n,
  side: side,
  currency: currency,
  amount: Money.fromMinor(150000)!,
  feePct: feePct,
  methods: methods,
  createdAt: const Instant(1700000000000),
);

ArrivedNotice _arrived(ReceivedNotice notice, {String room = 'r1', int at = 10}) =>
    ArrivedNotice(room: room, receivedAt: Instant(at), notice: notice);

void main() {
  test('a well-formed offer parses', () {
    expect(_parse('{"t":"offer","side":"buy","currency":"KRW",$_rest}'), isA<OfferPosted>());
  });

  test('a number where a name belongs drops the message on every platform', () {
    expect(_parse('{"t":1}'), isNull);
    expect(_parse('{"t":"offer","side":1,"currency":"KRW",$_rest}'), isNull);
    expect(_parse('{"t":"offer","side":"buy","currency":1,$_rest}'), isNull);
  });

  group('OfferNotice', () {
    test('commonMethodsWith lists shared methods in declared order', () {
      final mine = _notice(methods: {PayMethod.onchain, PayMethod.lightning});
      expect(mine.commonMethodsWith(_notice(methods: {PayMethod.onchain})), [PayMethod.onchain]);
      expect(mine.commonMethodsWith(mine), [PayMethod.lightning, PayMethod.onchain]);
      expect(_notice().commonMethodsWith(_notice(methods: {PayMethod.onchain})), isEmpty);
    });

    test('matchesCounterparty needs the other side, the same currency and a shared method', () {
      final buy = _notice();
      expect(buy.matchesCounterparty(_notice(side: Side.sell)), isTrue);
      expect(buy.matchesCounterparty(_notice()), isFalse);
      expect(buy.matchesCounterparty(_notice(side: Side.sell, currency: Currency.usd)), isFalse);
      expect(buy.matchesCounterparty(_notice(side: Side.sell, methods: {PayMethod.onchain})), isFalse);
    });

    test('equal fields are equal, whatever the method order or the sign of a zero premium', () {
      final a = _notice(feePct: 0.0, methods: {PayMethod.lightning, PayMethod.onchain});
      final b = _notice(feePct: -0.0, methods: {PayMethod.onchain, PayMethod.lightning});
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(_notice(), isNot(_notice(n: 3)));
      expect(_notice(), isNot(_notice(feePct: 2)));
      expect(const OfferWithdrawn(id: _id, n: 3), const OfferWithdrawn(id: _id, n: 3));
      expect(OfferPosted(_notice()), OfferPosted(_notice()));
      expect(const NoticeNumbered(4), const NoticeNumbered(4));
      expect(const NoticeOverflow(), const NoticeOverflow());
    });
  });

  group('ContactOffer.apply', () {
    test('a posted offer is shown, and a lower or equal number is ignored', () {
      final shown = const NoOffer(room: 'r1').apply(_arrived(OfferPosted(_notice(n: 5))));
      expect(shown, ShownOffer(room: 'r1', seenN: 5, notice: _notice(n: 5), receivedAt: const Instant(10)));
      expect(shown.apply(_arrived(OfferPosted(_notice(n: 5, feePct: 3)))), same(shown));
      expect(shown.apply(_arrived(const OfferWithdrawn(id: _id, n: 4))), same(shown));
    });

    test('a notice from another room is dropped', () {
      const start = NoOffer(room: 'r1');
      expect(start.apply(_arrived(OfferPosted(_notice()), room: 'r2')), same(start));
    });

    test('a withdrawal keeps the shown offer only when its id matches', () {
      final shown = const NoOffer(room: 'r1').apply(_arrived(OfferPosted(_notice())));
      expect(
        shown.apply(_arrived(const OfferWithdrawn(id: _id, n: 3))),
        GoneOffer(room: 'r1', seenN: 3, id: _id, lastNotice: _notice()),
      );
      expect(
        shown.apply(_arrived(const OfferWithdrawn(id: _otherId, n: 3))),
        const GoneOffer(room: 'r1', seenN: 3, id: _otherId),
      );
    });

    test('applyAll folds in order and matches applyNotices', () {
      final events = [
        _arrived(OfferPosted(_notice()), at: 1),
        _arrived(OfferPosted(_notice(n: 1)), at: 2),
        _arrived(const OfferWithdrawn(id: _id, n: 7), at: 3),
        _arrived(OfferPosted(_notice(n: 8)), at: 4),
      ];
      const start = NoOffer(room: 'r1');
      final end = start.applyAll(events);
      expect(end, ShownOffer(room: 'r1', seenN: 8, notice: _notice(n: 8), receivedAt: const Instant(4)));
      expect(applyNotices(start, events), end);
      expect(end.hashCode, applyNotices(start, events).hashCode);
    });
  });

  test('ListedOffer and the sort values compare by value', () {
    final a = ListedOffer('pk', const Instant(1), _notice());
    expect(a, ListedOffer('pk', const Instant(1), _notice()));
    expect(a.hashCode, ListedOffer('pk', const Instant(1), _notice()).hashCode);
    expect(a, isNot(ListedOffer('pk', const Instant(2), _notice())));
    expect(const SortByRecent(), const SortByRecent());
    expect(const SortByPremium(), isNot(const SortByRecent()));
    expect(
      SortByAmountCloseness(Currency.krw, Money.fromMinor(5)!),
      SortByAmountCloseness(Currency.krw, Money.fromMinor(5)!),
    );
    expect(const OfferFilter(side: Side.buy), const OfferFilter(side: Side.buy));
    expect(const OfferFilter(side: Side.buy), isNot(const OfferFilter(side: Side.sell)));
  });
}
