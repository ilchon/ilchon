import 'dart:convert';

import '../../domain/offer/offer.dart';
import '../../domain/shared/currency.dart';
import '../../domain/shared/instant.dart';
import '../../domain/shared/money.dart';
import '../../domain/wire/messages.dart';
import '../facade/ilchon_core.dart';
import '../outbound/mint.dart';
import '../ports/net_types.dart';
import '../ports/result.dart';
import 'state.dart';

/// Offer ledger transitions and handoff; publication acknowledgments never erase delivery debt.
final class CoreOffers {
  /// Coordinates local offer state and transport handoff.
  CoreOffers(this.s, this.gate);

  /// Committed profile workspace used by this coordinator.
  final CoreState s;

  /// The gate that revalidates every peer-visible effect.
  final OutboundGate gate;

  /// Earliest retry time in milliseconds, retained only for this running instance.
  final retryAt = <String, int>{};

  /// Consecutive failure counts used for capped exponential backoff.
  final tries = <String, int>{};

  /// Clears failure backoff after a user command or lifecycle resume.
  void resetRetry() {
    retryAt.clear();
    tries.clear();
  }

  /// The currently committed local offer, when present.
  Record? get mine => s.record('of:mine');

  /// Checks the release offer ranges without changing state.
  bool valid(OfferInput input) =>
      input.amount.minor > 0 &&
      (input.unit == OfferUnit.sats || input.currency != Currency.jpy) &&
      input.feePct.isFinite &&
      input.feePct >= -50 &&
      input.feePct <= 50 &&
      input.methods.isNotEmpty;

  /// Stages withdrawal debt only for peers that may have received this offer.
  void revoke(Map<String, Object?> next, String id) {
    for (final key in next.keys.where((k) => k.startsWith('of:aud:$id:')).toList()) {
      final aud = next[key]! as Record;
      if (aud['handedN'] == null) {
        next.remove(key);
      } else {
        aud['state'] = 'revoked';
      }
    }
  }

  /// Stages an edit or replacement, retaining explicit recipient exclusions.
  void post(Map<String, Object?> next, OfferInput input) {
    final old = next['of:mine'] as Record?;
    final storedCurrency = storedCurrencyCode(input.unit, input.currency);
    final storedQuote = storedQuoteCurrencyCode(input.unit, input.currency);
    final same =
        old != null &&
        old['side'] == input.side.name &&
        old['currency'] == storedCurrency &&
        (old['quoteCurrency'] as String?) == storedQuote;
    final methods = [
      for (final m in PayMethod.values)
        if (input.methods.contains(m)) m.name,
    ];
    if (same &&
        old['amountMinor'] == input.amount.minor &&
        old['premium'] == input.feePct &&
        jsonEncode(old['methods']) == jsonEncode(methods)) {
      return;
    }
    if (old != null && !same) revoke(next, old['id']! as String);
    final id = same ? old['id']! as String : s.id();
    next['of:mine'] = {
      'id': id,
      'side': input.side.name,
      'currency': storedCurrency,
      'quoteCurrency': ?storedQuote,
      'amountMinor': input.amount.minor,
      'premium': input.feePct,
      'methods': methods,
      'createdAt': same ? old['createdAt'] : s.now,
      'version': same ? (old['version']! as num).toInt() + 1 : 1,
      'postedAt': s.now,
    };
    if (!same) {
      for (final peer in s.peers) {
        if (!next.containsKey('of:ex:$peer')) {
          final key = 'of:aud:$id:$peer';
          final aud = next[key] as Record? ?? <String, Object?>{};
          aud['state'] = 'active';
          next[key] = aud;
        }
      }
    }
  }

  /// Stages removal of the local offer and revocation of its audience.
  void withdraw(Map<String, Object?> next) {
    final old = next.remove('of:mine') as Record?;
    if (old != null) revoke(next, old['id']! as String);
  }

  /// Stages a persistent inclusion or exclusion and the resulting notice debt.
  void audience(Map<String, Object?> next, String peer, bool include) {
    if (include) {
      next.remove('of:ex:$peer');
    } else {
      next['of:ex:$peer'] = true;
    }
    final current = next['of:mine'] as Record?;
    if (current == null) return;
    final key = 'of:aud:${current['id']}:$peer';
    final aud = next[key] as Record? ?? <String, Object?>{};
    if (include) {
      aud['state'] = 'active';
      next[key] = aud;
    } else if (aud['handedN'] != null) {
      aud['state'] = 'revoked';
      next[key] = aud;
    } else {
      next.remove(key);
    }
  }

  /// Selects the single newest eligible ledger entry for a peer.
  ({String key, String id, Record aud, String kind})? debtFor(String peer, {Map<String, Object?>? profile}) {
    final data = profile ?? s.data;
    final current = data['of:mine'] as Record?;
    final keys = data.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':$peer')).toList();
    String? chosen;
    if (current != null &&
        !data.containsKey('of:ex:$peer') &&
        (data['of:aud:${current['id']}:$peer'] as Record?)?['state'] == 'active') {
      chosen = 'of:aud:${current['id']}:$peer';
    } else {
      for (final key in keys) {
        final aud = data[key]! as Record;
        if (aud['handedN'] != null && (aud['state'] == 'revoked' || key != 'of:aud:${current?['id']}:$peer')) {
          chosen = key;
        }
      }
    }
    if (chosen == null) return null;
    final aud = data[chosen]! as Record;
    final id = chosen.split(':')[2];
    final kind = current?['id'] == id && aud['state'] == 'active' ? 'offer' : 'withdraw';
    return (key: chosen, id: id, aud: aud, kind: kind);
  }

  /// Whether the current desired notice differs from its last transport handoff.
  bool owes(({String key, String id, Record aud, String kind}) item, {Map<String, Object?>? profile}) {
    final data = profile ?? s.data;
    final room = (data['ch:${item.key.split(':').last}'] as Record?)?['room'];
    final current = data['of:mine'] as Record?;
    final last = item.aud['last'] as Record?;
    return item.aud['room'] != room ||
        last == null ||
        last['lost'] == true ||
        last['kind'] != item.kind ||
        (item.kind == 'offer' && last['version'] != current?['version']);
  }

  /// Rooms with notice debt or a latest notice still awaiting publication.
  int get pendingRooms {
    var count = 0;
    for (final peer in s.peers) {
      final item = debtFor(peer);
      if (item == null) continue;
      if (owes(item) || (item.aud['last'] as Record?)?['published'] != true) count++;
    }
    return count;
  }

  /// Preflights every notice created by a staged transaction before any of it is stored.
  bool canAllocate(Map<String, Object?> profile) {
    var last = (s.data['of:seq'] as num? ?? 0).toInt();
    for (final key in profile.keys.where((k) => k.startsWith('rel:c:'))) {
      final debt = debtFor(key.substring(6), profile: profile);
      if (debt == null || !owes(debt, profile: profile)) continue;
      if (debt.kind == 'withdraw' && debt.aud['handedN'] == null) continue;
      final numbered = nextNoticeNumber(last, Instant(s.now));
      if (numbered is! NoticeNumbered) return false;
      last = numbered.n;
    }
    return true;
  }

  /// Persists notice numbers and pending keys before handing current debt to transport.
  Future<void> flush() async {
    for (final peer in s.peers.toList()) {
      final item = debtFor(peer);
      if (item == null || !owes(item) || !gate.usable(peer) || (retryAt[peer] ?? 0) > s.now) continue;
      final room = s.room(peer)!;
      if (item.kind == 'withdraw' && (item.aud['room'] != room || item.aud['handedN'] == null)) continue;
      final numbered = nextNoticeNumber((s.data['of:seq'] as num? ?? 0).toInt(), Instant(s.now));
      if (numbered is! NoticeNumbered) continue;
      final n = numbered.n;
      final key = OutboxKey(s.id());
      final current = mine;
      final WireMessage message;
      if (item.kind == 'offer') {
        final parsed = parseStoredUnitCurrency(current!['currency'], current['quoteCurrency'])!;
        message = OfferMsg(
          WireOfferNotice(
            id: item.id,
            n: n,
            side: Side.values.byName(current['side']! as String),
            currency: parsed.currency,
            amountMinor: current['amountMinor']! as num,
            feePct: current['premium']! as num,
            methods: (current['methods']! as List<Object?>).map((m) => PayMethod.values.byName(m! as String)).toSet(),
            createdAt: current['createdAt']! as num,
            unit: parsed.unit,
          ),
        );
      } else {
        message = Withdraw(id: item.id, n: n);
      }
      if (!gate.allowed(peer, room, message)) continue;
      final next = s.copy();
      final aud = next[item.key]! as Record;
      aud['room'] = room;
      if (item.kind == 'offer') aud['handedN'] = n;
      aud['last'] = {
        'kind': item.kind,
        'n': n,
        if (item.kind == 'offer') 'version': current!['version'],
        'key': key.value,
        'lost': false,
        'published': false,
      };
      next['of:seq'] = n;
      next['of:out:$peer'] = {'room': room, 'lastN': n, 'lastId': item.id};
      for (final old
          in next.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':$peer') && k != item.key).toList()) {
        next.remove(old);
      }
      final pending = (next['ob:pending:$room'] as List<Object?>? ?? []).toList()..add(key.value);
      next['ob:pending:$room'] = pending;
      if (item.kind == 'offer') {
        final history = (next['tr:room:$peer'] as List<Object?>? ?? []).toList();
        if (!history.cast<Record>().any(
          (e) => e['kind'] == 'offerRef' && e['owner'] == 'me' && e['offerId'] == item.id,
        )) {
          history.add({...s.line(peer, 'offerRef'), 'owner': 'me', 'offerId': item.id});
          next['tr:room:$peer'] = history;
        }
      }
      await s.commit(next);
      final result = await gate.send(peer, room, message, key);
      final after = s.copy();
      final last = (after[item.key]! as Record)['last']! as Record;
      if (result case Ok<SendReceipt, NetFailure>(:final value)) {
        last['receipt'] = value.value;
      } else {
        last['lost'] = true;
        (after['ob:pending:$room']! as List<Object?>).remove(key.value);
        fail(peer);
      }
      await s.commit(after);
    }
  }

  /// Advances the capped retry schedule for a rejected notice.
  void fail(String peer) {
    final count = (tries[peer] ?? 0) + 1;
    tries[peer] = count;
    final delay = 60000 * (1 << (count > 5 ? 4 : count - 1));
    retryAt[peer] = s.now + (delay > 600000 ? 600000 : delay);
  }

  /// Applies a result to the latest ledger notice, returning whether it matched.
  Future<bool> update(SendUpdate update) async {
    for (final key in s.data.keys.where((k) => k.startsWith('of:aud:')).toList()) {
      final aud = s.record(key)!;
      final last = aud['last'] as Record?;
      if (last?['receipt'] != update.r.value) continue;
      if (update.s == SendState.stuck) return true;
      final peer = key.split(':').last;
      final next = s.copy();
      final changed = (next[key]! as Record)['last']! as Record;
      if (update.s == SendState.published) {
        changed['published'] = true;
        tries.remove(peer);
        retryAt.remove(peer);
      } else {
        changed['lost'] = true;
        if (update.s == SendState.failed) fail(peer);
      }
      final room = aud['room']! as String;
      (next['ob:pending:$room'] as List<Object?>?)?.remove(last!['key']);
      await s.commit(next);
      return true;
    }
    return false;
  }

  /// Stages a new room and discards handoff evidence belonging to an older room.
  void bind(Map<String, Object?> next, String peer, String room) {
    for (final key in next.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':$peer')).toList()) {
      final aud = next[key]! as Record;
      if (aud['state'] == 'revoked') {
        next.remove(key);
        continue;
      }
      next[key] = {'state': aud['state'], 'room': room};
    }
    next.remove('of:in:$peer');
    next.remove('of:out:$peer');
  }

  /// Accepts only strictly newer valid notices from the current room.
  void receive(Map<String, Object?> next, String peer, String room, WireMessage msg) {
    final raw = jsonDecode(encodeMessage(msg)) as Map<String, dynamic>;
    final notice = parseOfferNotice(raw);
    if (notice == null) return;
    final old = s.record('of:in:$peer');
    final seen = old?['room'] == room ? (old?['seenN'] as num? ?? 0) : 0;
    final n = switch (notice) {
      OfferPosted(:final offer) => offer.n,
      OfferWithdrawn(:final n) => n,
    };
    if (n <= seen) return;
    if (notice case OfferPosted(:final offer)) {
      next['of:in:$peer'] = {
        'state': 'shown',
        'notice': noticeRecord(offer),
        'receivedAt': s.now,
        'seenN': n,
        'room': room,
      };
    } else if (notice case OfferWithdrawn(:final id)) {
      next['of:in:$peer'] = {
        'state': 'gone',
        'id': id,
        if (old?['state'] == 'shown' && (old?['notice'] as Record?)?['id'] == id) 'lastNotice': old!['notice'],
        'seenN': n,
        'room': room,
      };
    }
  }
}

/// Builds a decoded-notice input for the domain validator.
String encodeMessage(WireMessage msg) {
  if (msg case OfferMsg(:final notice)) {
    final quote = storedQuoteCurrencyCode(notice.unit, notice.currency);
    return jsonEncode({
      't': 'offer',
      'id': notice.id,
      'n': notice.n,
      'side': notice.side.name,
      'currency': storedCurrencyCode(notice.unit, notice.currency),
      'quoteCurrency': ?quote,
      'amountMinor': notice.amountMinor,
      'feePct': notice.feePct,
      'methods': [
        for (final m in PayMethod.values)
          if (notice.methods.contains(m)) m.name,
      ],
      'createdAt': notice.createdAt,
    });
  }
  final w = msg as Withdraw;
  return jsonEncode({'t': 'withdraw', 'id': w.id, 'n': w.n});
}

/// The frozen storage representation of a checked offer notice.
Record noticeRecord(OfferNotice n) {
  final quote = storedQuoteCurrencyCode(n.unit, n.currency);
  return {
    'id': n.id,
    'n': n.n,
    'side': n.side.name,
    'currency': storedCurrencyCode(n.unit, n.currency),
    'quoteCurrency': ?quote,
    'amountMinor': n.amount.minor,
    'feePct': n.feePct,
    'methods': [
      for (final m in PayMethod.values)
        if (n.methods.contains(m)) m.name,
    ],
    'createdAt': n.createdAt.epochMs,
  };
}

/// Projects a frozen checked notice record into an immutable value.
OfferNotice noticeFrom(Record r) {
  final parsed = parseStoredUnitCurrency(r['currency'], r['quoteCurrency'])!;
  return OfferNotice(
    id: r['id']! as String,
    n: (r['n']! as num).toInt(),
    side: Side.values.byName(r['side']! as String),
    currency: parsed.currency,
    amount: Money.fromMinor((r['amountMinor']! as num).toInt())!,
    feePct: (r['feePct']! as num).toDouble(),
    methods: Set.unmodifiable((r['methods']! as List<Object?>).map((m) => PayMethod.values.byName(m! as String))),
    createdAt: instant(r['createdAt']),
    unit: parsed.unit,
  );
}
