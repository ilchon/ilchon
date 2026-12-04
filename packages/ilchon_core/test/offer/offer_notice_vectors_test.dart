@Tags(['web', 'zone-pending-vec-offer_notice'])
library;

import 'package:ilchon_core/src/domain/offer/offer.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:ilchon_core/src/domain/wire/wire.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/vector_runner.dart';
import '../vectors/offer_notice.g.dart';

void main() {
  final file = VectorFile.parse(offerNoticeVectors);
  // Args has no reader for a list of objects or for an object as it is, so those are taken from the cases
  // themselves. A port is called once for every case of its function, in file order.
  final parseInputs = file.functions['parseOfferNotice']!.cases.map((c) => c.input).iterator;
  final applyInputs = file.functions['applyNotices']!.cases.map((c) => c.input).iterator;
  final sortInputs = file.functions['sortContactOffers']!.cases.map((c) => c.input).iterator;
  final ports = {
    'parseOfferNotice': Port((_) {
      parseInputs.moveNext();
      return _notice(parseOfferNotice(parseInputs.current['message']! as Map<String, Object?>));
    }),
    'nextNoticeNumber': Port(
      // `number`, not `whole`: the overflow cases pass 2^53.
      (a) => switch (nextNoticeNumber(a.number('last').toInt(), Instant(a.number('nowMs').toInt()))) {
        NoticeNumbered(:final n) => n,
        NoticeOverflow() => {'code': 'notice_overflow'},
      },
    ),
    'contactOfferForRoom': Port((a) {
      final stored = a.has('stored') ? _contactOffer(a.object('stored')) : null;
      return _saved(contactOfferForRoom(stored, a.text('room')));
    }),
    'applyNotices': Port((a) {
      final events = _items(applyInputs, 'events');
      return _state(applyNotices(_contactOffer(a.object('start')), events.map(_arrived)));
    }),
    'sortContactOffers': Port((a) {
      final lines = _items(sortInputs, 'list');
      final sort = a.object('sort');
      final filter = a.object('filter');
      return sortContactOffers(
        [
          for (final line in lines)
            ListedOffer(line.text('pubkey'), Instant(line.whole('receivedAt')), _offer(line.object('offer'))),
        ],
        sort: switch (sort.text('by')) {
          'recent' => const SortByRecent(),
          'amountCloseness' => SortByAmountCloseness(sort.currency('currency'), sort.money('target')),
          'premium' => const SortByPremium(),
          final other => throw NotExpressible('$other is not a sort'),
        },
        filter: OfferFilter(
          currency: filter.optionalCurrency('currency'),
          side: filter.has('side') ? _side(filter) : null,
        ),
      );
    }),
  };

  tearDownAll(() {
    final excused = ports.values.fold(0, (sum, port) => sum + port.excused);
    // ignore: avoid_print
    print('checked ${file.caseCount} cases, excused $excused');
  });

  checkVectors(offerNoticeVectors, ports, pending: true);
}

/// The objects of a list argument of the next case.
List<Args> _items(Iterator<Map<String, Object?>> inputs, String name) {
  inputs.moveNext();
  return [for (final item in inputs.current[name]! as List<Object?>) Args(item! as Map<String, Object?>)];
}

Side _side(Args a) => Side.values.asNameMap()[a.text('side')] ?? (throw NotExpressible('unknown side'));

MethodSet _methods(Args a) => {
  for (final name in a.texts('methods'))
    PayMethod.values.asNameMap()[name] ?? (throw NotExpressible('$name is not a method')),
};

OfferNotice _offer(Args a) => OfferNotice(
  id: a.text('id'),
  n: a.whole('n'),
  side: _side(a),
  currency: a.currency('currency'),
  amount: a.money('amountMinor'),
  feePct: a.number('feePct'),
  methods: _methods(a),
  createdAt: Instant(a.whole('createdAt')),
);

ArrivedNotice _arrived(Args a) {
  final message = a.object('message');
  return ArrivedNotice(
    room: a.text('room'),
    receivedAt: Instant(a.whole('receivedAt')),
    notice: switch (message.text('t')) {
      'offer' => OfferPosted(_offer(message)),
      'withdraw' => OfferWithdrawn(id: message.text('id'), n: message.whole('n')),
      final other => throw NotExpressible('$other is not a notice'),
    },
  );
}

/// A state as the cases write one, with its room.
ContactOffer _contactOffer(Args a) {
  final room = a.text('room');
  final seenN = a.whole('seenN');
  return switch (a.text('state')) {
    'none' => NoOffer(room: room, seenN: seenN),
    'shown' => ShownOffer(
      room: room,
      seenN: seenN,
      notice: _offer(a.object('notice')),
      receivedAt: Instant(a.whole('receivedAt')),
    ),
    'gone' => GoneOffer(
      room: room,
      seenN: seenN,
      id: a.text('id'),
      lastNotice: a.has('lastNotice') ? _offer(a.object('lastNotice')) : null,
    ),
    final other => throw NotExpressible('$other is not a state'),
  };
}

Map<String, Object?> _fields(OfferNotice o) => {
  'id': o.id,
  'n': o.n,
  'side': o.side.name,
  'currency': o.currency.code,
  'amountMinor': o.amount.minor,
  'feePct': o.feePct,
  'methods': [
    for (final method in PayMethod.values)
      if (o.methods.contains(method)) method.name,
  ],
  'createdAt': o.createdAt.epochMs,
};

Map<String, Object?>? _notice(ReceivedNotice? notice) => switch (notice) {
  OfferPosted(:final offer) => {'t': 'offer', ..._fields(offer)},
  OfferWithdrawn(:final id, :final n) => {'t': 'withdraw', 'id': id, 'n': n},
  null => null,
};

Map<String, Object?> _state(ContactOffer state) => switch (state) {
  NoOffer(:final seenN) => {'status': 'none', 'seenN': seenN},
  ShownOffer(:final seenN, :final notice, :final receivedAt) => {
    'status': 'shown',
    'seenN': seenN,
    'notice': _fields(notice),
    'receivedAt': receivedAt.epochMs,
  },
  GoneOffer(:final seenN, :final id, :final lastNotice) => {
    'status': 'gone',
    'seenN': seenN,
    'id': id,
    'lastNotice': lastNotice == null ? null : _fields(lastNotice),
  },
};

/// A state in the shape [_contactOffer] reads.
Map<String, Object?> _saved(ContactOffer offer) {
  final fields = _state(offer);
  final status = fields.remove('status');
  return {'state': status, 'room': offer.room, ...fields};
}
