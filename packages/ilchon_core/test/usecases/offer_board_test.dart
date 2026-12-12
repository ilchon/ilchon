@Tags(['web'])
library;

import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _start = 1700000000000;
const _id = '0123456789abcdef0123456789abcdef';
const _otherId = 'fedcba9876543210fedcba9876543210';
const _maxSafeInt = 9007199254740991;
final _alice = 'a' * 64;
final _bob = 'b' * 64;
final _carol = 'c' * 64;

Map<String, Object?> _offer({
  String id = _id,
  int n = 1,
  String side = 'sell',
  String currency = 'KRW',
  int amountMinor = 150000,
  double feePct = 1.5,
}) => {
  't': 'offer',
  'id': id,
  'n': n,
  'side': side,
  'currency': currency,
  'amountMinor': amountMinor,
  'feePct': feePct,
  'methods': ['onchain', 'lightning'],
  'createdAt': _start,
};

Map<String, Object?> _withdraw({String id = _id, required int n}) => {'t': 'withdraw', 'id': id, 'n': n};

OfferNotice _noticeOf(Map<String, Object?> message) => (parseOfferNotice(message)! as OfferPosted).offer;

void main() {
  late MemorySecureKv kv;
  late VirtualClock clock;
  late List<(String, DamagePolicy)> damaged;
  late TypedStore store;
  late OfferBoardUseCase board;

  setUp(() {
    kv = MemorySecureKv();
    clock = VirtualClock(const Instant(_start));
    damaged = [];
    store = TypedStore(kv, onDamaged: (key, policy) => damaged.add((key, policy)));
    board = OfferBoardUseCase(store: store, clock: clock);
  });

  group('receiveNotice', () {
    test('a posted offer is shown and stored as it is read back', () async {
      final next = await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(n: 4));
      final notice = _noticeOf(_offer(n: 4));
      final expected = ShownOffer(room: 'r1', seenN: 4, notice: notice, receivedAt: const Instant(_start));
      expect(next, expected);
      expect(await store.readContactOffer(_alice), expected);
      expect(kv.writeLog, [
        ['of:in:$_alice'],
      ]);
    });

    test('a withdrawal of the shown offer keeps it as the last notice', () async {
      await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(n: 4));
      final gone = await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _withdraw(n: 5));
      final expected = GoneOffer(room: 'r1', seenN: 5, id: _id, lastNotice: _noticeOf(_offer(n: 4)));
      expect(gone, expected);
      expect(await store.readContactOffer(_alice), expected);
    });

    test('a withdrawal of another offer keeps no last notice', () async {
      await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(n: 4));
      final gone = await board.receiveNotice(
        pubkey: _alice,
        room: 'r1',
        wireMessage: _withdraw(id: _otherId, n: 5),
      );
      const expected = GoneOffer(room: 'r1', seenN: 5, id: _otherId);
      expect(gone, expected);
      expect(await store.readContactOffer(_alice), expected);
    });

    test('a notice numbered no higher than the last accepted one changes nothing', () async {
      await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(n: 5));
      final after = await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(n: 3, feePct: 9));
      expect(after, isA<ShownOffer>().having((s) => s.notice.n, 'n', 5));
      expect((await store.readContactOffer(_alice))! as ShownOffer, after);
    });

    test('a notice from a new room starts over from nothing in that room', () async {
      await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(n: 9));
      final next = await board.receiveNotice(pubkey: _alice, room: 'r2', wireMessage: _offer(n: 2));
      expect(next, isA<ShownOffer>().having((s) => s.room, 'room', 'r2').having((s) => s.seenN, 'seenN', 2));
    });

    test('a message that is no valid notice is dropped without a write', () async {
      expect(
        await board.receiveNotice(
          pubkey: _alice,
          room: 'r1',
          wireMessage: _offer(side: 'up'),
        ),
        isNull,
      );
      expect(await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: {'t': 'chat'}), isNull);
      expect(kv.writeLog, isEmpty);
    });

    test('the write token must match the one stored at wtokenKey', () async {
      final token = Uint8List.fromList([1]);
      await kv.write([Put(wtokenKey, token)]);

      await expectLater(
        board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(), expect: Uint8List.fromList([2])),
        throwsA(isA<StorageException>().having((e) => e.failure, 'failure', StorageFailure.reloadRequired)),
      );
      expect(await store.readContactOffer(_alice), isNull);

      await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(), expect: token);
      expect(await store.readContactOffer(_alice), isA<ShownOffer>());
    });
  });

  group('listOffers', () {
    setUp(() async {
      await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(feePct: 2));
      await clock.advance(const Duration(seconds: 1));
      await board.receiveNotice(
        pubkey: _bob,
        room: 'r1',
        wireMessage: _offer(side: 'buy', feePct: 3),
      );
      await clock.advance(const Duration(seconds: 1));
      await board.receiveNotice(
        pubkey: _carol,
        room: 'r1',
        wireMessage: _offer(currency: 'USD', feePct: -1),
      );
      await clock.advance(const Duration(seconds: 1));
      await board.receiveNotice(pubkey: 'd' * 64, room: 'r1', wireMessage: _offer(n: 1));
      await board.receiveNotice(pubkey: 'd' * 64, room: 'r1', wireMessage: _withdraw(n: 2));
    });

    test('only shown offers are listed, latest first by default', () async {
      final listed = await board.listOffers();
      expect(listed.map((o) => o.pubkey), [_carol, _bob, _alice]);
      final carolNotice = _noticeOf(_offer(currency: 'USD', feePct: -1));
      expect(listed.first, ListedOffer(_carol, const Instant(_start + 2000), carolNotice));
    });

    test('the sort and the filter apply', () async {
      final bySell = await board.listOffers(sort: const SortByPremium());
      expect(bySell.map((o) => o.pubkey), [_carol, _alice, _bob]);
      final krwSells = await board.listOffers(
        filter: const OfferFilter(currency: Currency.krw, side: Side.sell),
      );
      expect(krwSells.map((o) => o.pubkey), [_alice]);
    });
  });

  group('allocateNoticeNumber', () {
    test('numbers rise past both the last one and the clock, and are stored', () async {
      expect(await board.allocateNoticeNumber(), const NoticeNumbered(_start));
      expect(await board.allocateNoticeNumber(), const NoticeNumbered(_start + 1));
      clock.setWallClock(const Instant(_start - 60000));
      expect(await board.allocateNoticeNumber(), const NoticeNumbered(_start + 2));
      expect(await store.readOfferSeq(), _start + 2);
    });

    test('with no number left nothing is stored', () async {
      await store.write([store.putOfferSeqOp(_maxSafeInt)]);
      final writes = kv.writeLog.length;
      expect(await board.allocateNoticeNumber(), const NoticeOverflow());
      expect(kv.writeLog, hasLength(writes));
      expect(await store.readOfferSeq(), _maxSafeInt);
    });

    test('nothing stored reads as 0', () async {
      expect(await store.readOfferSeq(), 0);
    });
  });

  group('damaged values', () {
    test('a damaged contact offer reads as absent and is reported once per read', () async {
      await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer());
      await board.receiveNotice(pubkey: _bob, room: 'r1', wireMessage: _offer());
      kv.damage('of:in:$_alice');

      expect(await store.readContactOffer(_alice), isNull);
      expect(damaged, [('of:in:$_alice', DamagePolicy.defaultValue)]);
      expect((await board.listOffers()).map((o) => o.pubkey), [_bob]);

      final next = await board.receiveNotice(pubkey: _alice, room: 'r1', wireMessage: _offer(n: 1));
      expect(next, isA<ShownOffer>().having((s) => s.seenN, 'seenN', 1));
      expect(await store.readContactOffer(_alice), next);
    });

    test('a stored offer with a value out of range is damaged too', () async {
      final key = 'of:in:$_alice';
      final record = {
        'state': 'shown',
        'notice': {..._offer()..remove('t'), 'side': 'up'},
        'receivedAt': _start,
        'seenN': 1,
        'room': 'r1',
      };
      await kv.write([Put(key, encodeRecord(key, record))]);
      expect(await store.readContactOffer(_alice), isNull);
      expect(damaged, [(key, DamagePolicy.defaultValue)]);
    });

    test('a damaged notice number throws and is never read as 0', () async {
      await store.write([store.putOfferSeqOp(_start)]);
      kv.damage('of:seq');
      final isDamaged = throwsA(isA<StorageException>().having((e) => e.failure, 'failure', StorageFailure.damaged));
      await expectLater(store.readOfferSeq(), isDamaged);
      await expectLater(board.allocateNoticeNumber(), isDamaged);
      expect(damaged, [('of:seq', DamagePolicy.safeSide), ('of:seq', DamagePolicy.safeSide)]);
    });
  });
}
