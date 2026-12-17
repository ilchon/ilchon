import '../../domain/shared/currency.dart';
import '../../domain/shared/money.dart';
import '../../domain/shared/web_text.dart';
import '../../domain/wire/messages.dart';
import '../outbound/mint.dart';
import '../ports/messaging_network.dart';
import '../ports/net_types.dart';
import '../ports/result.dart';
import 'offers.dart';
import 'state.dart';

/// Local trade selection, atomic completion and user-driven text retries.
final class CoreTrades {
  /// Coordinates local trade history, selection and delivery.
  CoreTrades(this.s, this.gate, this.offers);

  /// Committed profile workspace used by this coordinator.
  final CoreState s;

  /// The gate that revalidates every peer-visible effect.
  final OutboundGate gate;

  /// Offer-ledger reactions included in relationship and trade transactions.
  final CoreOffers offers;

  /// Transport receipts still associated with this instance's handed room records.
  final receipts = <String, ({String peer, String id, String room, String key})>{};

  /// Earliest retry time in milliseconds, retained only for this running instance.
  final retryAt = <String, int>{};

  /// Consecutive failure counts used for capped exponential backoff.
  final tries = <String, int>{};
  final _batches = <String, ({int last, int number})>{};
  final _places = <String, ({int batch, int claimed})>{};

  /// Drops transport and catch-up state when the profile is erased.
  void clearRuntime() {
    receipts.clear();
    retryAt.clear();
    tries.clear();
    _batches.clear();
    _places.clear();
  }

  /// Finds the newest still-valid explicit local trade reference.
  ({String id, String owner, Record offer})? basis(String peer) {
    for (final entry in s.history(peer).reversed) {
      if (entry['kind'] != 'offerRef') continue;
      final id = entry['offerId']! as String;
      if (entry['owner'] == 'me') {
        final mine = s.record('of:mine');
        if (mine != null &&
            mine['id'] == id &&
            s.now - (mine['postedAt']! as num) < 604800000 &&
            s.record('of:aud:$id:$peer')?['state'] == 'active') {
          return (id: id, owner: 'me', offer: mine);
        }
      } else {
        final received = s.record('of:in:$peer');
        final notice = (received?['notice'] ?? received?['lastNotice']) as Record?;
        if (notice?['id'] == id) return (id: id, owner: 'peer', offer: notice!);
      }
    }
    return null;
  }

  /// Stages an explicit offer reference without sending any peer message.
  bool select(Map<String, Object?> next, String peer, String? offerId) {
    final Record? chosen;
    final String owner;
    if (offerId == null) {
      chosen = s.record('of:mine');
      owner = 'me';
      if (chosen == null || s.record('of:aud:${chosen['id']}:$peer')?['state'] != 'active') return false;
    } else {
      final incoming = s.record('of:in:$peer');
      owner = 'peer';
      chosen = incoming?['notice'] as Record?;
      if (incoming?['state'] != 'shown' || chosen?['id'] != offerId) return false;
    }
    final history = (next['tr:room:$peer'] as List<Object?>? ?? []).toList();
    final refs = history.cast<Record>().where((v) => v['kind'] == 'offerRef').toList();
    if (refs.isEmpty || refs.last['offerId'] != chosen!['id'] || refs.last['owner'] != owner) {
      history.add({...s.line(peer, 'offerRef'), 'owner': owner, 'offerId': chosen!['id']});
      next['tr:room:$peer'] = history;
    }
    return true;
  }

  /// Stages one user-authored text record with a stable retry identifier.
  Record text(Map<String, Object?> next, String peer, String value) {
    final line = {...s.line(peer, 'text'), 'text': value, 'status': gate.chatRouteOpen(peer) ? 'sending' : 'failed'};
    next['tr:room:$peer'] = [...?next['tr:room:$peer'] as List<Object?>?, line];
    return line;
  }

  /// Stages completion and any local offer deduction in the same transaction.
  bool done(Map<String, Object?> next, String peer, Money amount, {OfferUnit? unit}) {
    final b = basis(peer);
    if (b == null || amount.minor <= 0) return false;
    final parsedOffer = parseStoredUnitCurrency(b.offer['currency'], b.offer['quoteCurrency']);
    if (parsedOffer == null || (unit != null && unit != parsedOffer.unit)) return false;
    final history = s.history(peer);
    final start = history.lastIndexWhere(
      (e) => e['kind'] == 'offerRef' && e['offerId'] == b.id && e['owner'] == b.owner,
    );
    // Either side can mark first. Consume each confirmation once, even for equal partial amounts.
    final pendingMine = <int>[];
    int? pendingPeer;
    for (final e in history.skip(start + 1)) {
      if (e['kind'] != 'done' ||
          e['offerId'] != b.id ||
          e['currency'] != b.offer['currency'] ||
          (e['quoteCurrency'] as String?) != (b.offer['quoteCurrency'] as String?)) {
        continue;
      }
      final completed = (e['amountMinor']! as num).toInt();
      if (e['mine'] == true) {
        if (pendingPeer != completed) pendingMine.add(completed);
        pendingPeer = null;
      } else if (e['basisOfferId'] == b.id) {
        if (pendingMine.isEmpty) {
          pendingPeer = completed;
        } else {
          pendingMine.remove(completed);
        }
      }
    }
    if (pendingMine.isNotEmpty) return false;
    var bound = (b.offer['amountMinor']! as num).toInt();
    if (b.owner == 'peer' && pendingPeer != null && pendingPeer > bound) bound = pendingPeer;
    if (amount.minor > bound) return false;
    final line = {
      ...s.line(peer, 'done'),
      'offerId': b.id,
      'currency': b.offer['currency'],
      if (b.offer['quoteCurrency'] != null) 'quoteCurrency': b.offer['quoteCurrency'],
      'amountMinor': amount.minor,
      'status': 'sending',
    };
    next['tr:room:$peer'] = [...?next['tr:room:$peer'] as List<Object?>?, line];
    if (b.owner == 'me') {
      final mine = next['of:mine']! as Record;
      final left = (mine['amountMinor']! as num).toInt() - amount.minor;
      if (left == 0) {
        offers.withdraw(next);
      } else {
        mine['amountMinor'] = left;
        mine['version'] = (mine['version']! as num).toInt() + 1;
      }
    }
    return true;
  }

  /// Revalidates a stored text or completion immediately before handoff.
  Future<void> hand(String peer, String id) async {
    final entries = s.history(peer).where((v) => v['id'] == id);
    if (entries.isEmpty || !s.live(peer)) return;
    final entry = entries.single;
    final room = s.room(peer);
    final message = _message(id, entry);
    if (room == null ||
        !gate.usable(peer) ||
        (message is Chat && !gate.chatRouteOpen(peer)) ||
        !gate.allowed(peer, room, message)) {
      await status(peer, id, 'failed');
      if (entry['kind'] == 'done') _failed(id);
      return;
    }
    final saved = _savedHandoff(peer, id);
    final key = saved?.key ?? OutboxKey('tr:$peer:$id:${s.id()}');
    var savedRoom = room;
    if (saved != null && saved.room != room && (await gate.network.pendingOutbox(RoomId(saved.room))).contains(key)) {
      savedRoom = saved.room;
    }
    final next = s.copy();
    final sending = (next['tr:room:$peer']! as List<Object?>).cast<Record>().firstWhere((v) => v['id'] == id);
    sending['status'] = 'sending';
    sending['sendKey'] = key.value;
    if (saved?.room != savedRoom) {
      if (saved != null) (next['ob:pending:${saved.room}']! as List<Object?>).remove(key.value);
      next['ob:pending:$savedRoom'] = [...?next['ob:pending:$savedRoom'] as List<Object?>?, key.value];
    }
    await s.commit(next);
    if (!await _handoff(peer, id, room, savedRoom, message, key)) {
      final failed = s.copy();
      if (saved == null) (failed['ob:pending:$savedRoom']! as List<Object?>).remove(key.value);
      (failed['tr:room:$peer']! as List<Object?>).cast<Record>().firstWhere((v) => v['id'] == id)['status'] = 'failed';
      await s.commit(failed);
      if (entry['kind'] == 'done') _failed(id);
    }
  }

  ({String room, OutboxKey key})? _savedHandoff(String peer, String id) {
    final prefix = 'tr:$peer:$id:';
    for (final entry in s.data.entries.where((e) => e.key.startsWith('ob:pending:'))) {
      for (final key in (entry.value! as List<Object?>).cast<String>()) {
        if (key.startsWith(prefix)) return (room: entry.key.substring(11), key: OutboxKey(key));
      }
    }
    return null;
  }

  /// Keeps the original key available until a terminal update identifies its receipt.
  bool tracks(String key) {
    if (!key.startsWith('tr:')) return false;
    final fields = key.split(':');
    if (fields.length != 4) return false;
    return s.history(fields[1]).any((entry) => entry['mine'] == true && entry['id'] == fields[2]);
  }

  WireMessage _message(String id, Record entry) {
    if (entry['kind'] == 'text') return Chat(id: id, text: entry['text']! as String);
    final parsed = parseStoredUnitCurrency(entry['currency'], entry['quoteCurrency'])!;
    return Done(
      id: id,
      offerId: entry['offerId']! as String,
      amountMinor: entry['amountMinor']! as num,
      currency: parsed.currency,
      unit: parsed.unit,
    );
  }

  Future<bool> _handoff(
    String peer,
    String id,
    String room,
    String savedRoom,
    WireMessage message,
    OutboxKey key,
  ) async {
    final result = await gate.send(peer, room, message, key);
    if (result case Ok<SendReceipt, NetFailure>(:final value)) {
      receipts[value.value] = (peer: peer, id: id, room: savedRoom, key: key.value);
      return true;
    }
    return false;
  }

  /// Reads saved trade handoffs still owned by the port before it resumes publishing.
  Future<Map<String, ({String room, OutboxKey key})>> pendingHandoffs({required Set<RoomId> recalledRooms}) async {
    final handoffs = <String, ({String room, OutboxKey key})>{};
    for (final record in s.data.keys.where((k) => k.startsWith('ob:pending:'))) {
      final room = record.substring(11);
      if (recalledRooms.contains(RoomId(room))) continue;
      final keys = (s.data[record]! as List<Object?>).cast<String>().where((key) {
        final fields = key.split(':');
        return fields.length == 4 && fields.first == 'tr' && s.live(fields[1]);
      });
      if (keys.isEmpty) continue;
      final pending = await gate.network.pendingOutbox(RoomId(room));
      for (final key in keys.map(OutboxKey.new).where(pending.contains)) {
        handoffs[key.value.substring(0, key.value.lastIndexOf(':'))] = (room: room, key: key);
      }
    }
    return handoffs;
  }

  /// Reattaches receipts without replacing obligations already held by the port.
  Future<void> restoreHandoffs(Map<String, ({String room, OutboxKey key})> handoffs) async {
    final next = s.copy();
    final published = switch (gate.network) {
      PublishedOutbox(:final publishedKeys) => publishedKeys,
      _ => const <OutboxKey>{},
    };
    for (final key in next.keys.where((k) => k.startsWith('tr:room:'))) {
      final peer = key.substring(8);
      for (final entry in (next[key]! as List<Object?>).cast<Record>()) {
        if (entry['mine'] != true || (entry['status'] != 'sending' && entry['status'] != 'failed')) continue;
        final id = entry['id']! as String;
        final saved = s.live(peer) ? handoffs['tr:$peer:$id'] : null;
        final attempt = entry['sendKey'] as String? ?? _savedHandoff(peer, id)?.key.value;
        if (attempt != null && published.contains(OutboxKey(attempt))) {
          entry['sendKey'] = attempt;
          entry['status'] = 'sent';
          continue;
        }
        final receipt = saved == null ? null : await gate.network.lookupReceipt(saved.key);
        if (saved == null || receipt == null) {
          entry['status'] = 'failed';
          continue;
        }
        entry['status'] = 'sending';
        entry['sendKey'] = saved.key.value;
        receipts[receipt.value] = (peer: peer, id: id, room: saved.room, key: saved.key.value);
      }
    }
    await s.commit(next);
  }

  void _failed(String id) {
    final count = (tries[id] ?? 0) + 1;
    tries[id] = count;
    final wait = 60000 * (1 << (count > 5 ? 4 : count - 1));
    retryAt[id] = s.now + (wait > 600000 ? 600000 : wait);
  }

  /// Commits a delivery transition for an existing local record.
  Future<void> status(String peer, String id, String value) async {
    final next = s.copy();
    final entries = (next['tr:room:$peer'] as List<Object?>? ?? []).cast<Record>();
    for (final e in entries) {
      if (e['id'] == id) e['status'] = value;
    }
    await s.commit(next);
  }

  /// Applies a transport result to the committed delivery state.
  Future<void> update(SendUpdate update) async {
    final item = receipts[update.r.value] ?? _identifiedHandoff(update);
    if (item == null || update.s == SendState.stuck) return;
    final next = s.copy();
    (next['ob:pending:${item.room}'] as List<Object?>?)?.remove(item.key);
    for (final e in (next['tr:room:${item.peer}'] as List<Object?>? ?? []).cast<Record>()) {
      if (e['id'] != item.id || e['sendKey'] != item.key) continue;
      if (e['status'] == 'failed' && update.s == SendState.resendNeeded) continue;
      e['status'] = update.s == SendState.published ? 'sent' : 'failed';
      if (e['kind'] == 'done' && update.s != SendState.published) _failed(item.id);
    }
    await s.commit(next);
    if (update.s != SendState.stuck) receipts.remove(update.r.value);
  }

  ({String peer, String id, String room, String key})? _identifiedHandoff(SendUpdate update) {
    final key = update.key?.value;
    if ((update.s != SendState.resendNeeded && update.s != SendState.published) || key == null) return null;
    final fields = key.split(':');
    if (fields.length != 4 || fields.first != 'tr') return null;
    final peer = fields[1];
    final id = fields[2];
    final room = _savedHandoff(peer, id)?.room ?? s.room(peer);
    return room == null ? null : (peer: peer, id: id, room: room, key: key);
  }

  /// Retries eligible failed completions while leaving failed texts to the user.
  Future<void> flushDone({bool force = false}) async {
    final handed = {for (final item in receipts.values) item.id};
    for (final peer in s.peers.toList()) {
      for (final line
          in s
              .history(peer)
              .where(
                (e) => e['mine'] == true && e['kind'] == 'done' && e['status'] != 'sent' && !handed.contains(e['id']),
              )
              .toList()) {
        final id = line['id']! as String;
        if (force || (retryAt[id] ?? 0) <= s.now) await hand(peer, id);
      }
    }
  }

  /// Stages a deduplicated current-room chat or completion record.
  void receive(Map<String, Object?> next, String peer, WireMessage message, int claimedAtS) {
    final id = switch (message) {
      Chat(:final id) => id,
      Done(:final id) => id,
      _ => null,
    };
    if (id == null || s.history(peer).any((e) => e['id'] == id)) return;
    final at = claimedAtS * 1000 > s.now ? s.now : claimedAtS * 1000;
    final Record line;
    if (message case Chat(:final text)) {
      final clean = cutUtf16(text, 2000);
      if (clean.trim().isEmpty) return;
      line = {...s.line(peer, 'text', mine: false, at: at), 'id': id, 'text': clean};
    } else {
      final done = message as Done;
      if (done.amountMinor <= 0 ||
          done.amountMinor != done.amountMinor.truncateToDouble() ||
          done.amountMinor > maxMinor) {
        return;
      }
      final mine = s.record('of:mine');
      final incoming = s.record('of:in:$peer');
      final notice = (incoming?['notice'] ?? incoming?['lastNotice']) as Record?;
      final storedCurrency = storedCurrencyCode(done.unit, done.currency);
      final storedQuote = storedQuoteCurrencyCode(done.unit, done.currency);
      final validMine =
          mine?['id'] == done.offerId &&
          mine?['currency'] == storedCurrency &&
          (mine?['quoteCurrency'] as String?) == storedQuote &&
          s.record('of:aud:${done.offerId}:$peer')?['state'] == 'active';
      final validTheirs =
          notice?['id'] == done.offerId &&
          notice?['currency'] == storedCurrency &&
          (notice?['quoteCurrency'] as String?) == storedQuote;
      line = {
        ...s.line(peer, 'done', mine: false, at: at),
        'id': id,
        'amountMinor': done.amountMinor,
        'currency': storedCurrency,
        'quoteCurrency': ?storedQuote,
        'offerId': done.offerId,
        'basisOfferId': validMine || validTheirs ? done.offerId : null,
      };
    }
    final previous = _batches[peer];
    final batch = previous == null || s.now - previous.last >= 6000 || s.now < previous.last
        ? (previous?.number ?? 0) + 1
        : previous.number;
    _batches[peer] = (last: s.now, number: batch);
    final history = [...?next['tr:room:$peer'] as List<Object?>?].cast<Record>();
    var index = history.length;
    if (line['kind'] == 'text') {
      while (index > 0) {
        final before = history[index - 1];
        final place = _places['$peer:${before['id']}'];
        if (before['mine'] == true ||
            before['kind'] != 'text' ||
            place?.batch != batch ||
            place!.claimed <= claimedAtS) {
          break;
        }
        index--;
      }
    }
    _places['$peer:$id'] = (batch: batch, claimed: claimedAtS);
    history.insert(index, line);
    next['tr:room:$peer'] = history;
  }
}
