// Bounded exhaustive exploration of the offer delivery ledger.
//
// The world runs the real CoreOffers, OutboundGate and CoreState for one sender (A) and two
// contacts (B, C). Only the command glue of RealCore (postOffer, withdrawOffer, include, exclude,
// deleteContact, _sendUpdate, _inbound, _reconcileOutbox) is restated here, line for line.
// Every world is a canonical JSON value, so a breadth-first search can revisit nothing.
//
// A world holds A's profile and every copy A has handed to the relay. Arrivals at B and C are not
// steps of the search: A never reads their state, so P2 plays every arrival order per receiver
// from each world instead, which covers every interleaving with far fewer worlds.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/src/application/core/offers.dart';
import 'package:ilchon_core/src/application/core/state.dart';
import 'package:ilchon_core/src/application/outbound/mint.dart';
import 'package:ilchon_core/src/domain/wire/codec.dart';
import 'package:ilchon_core/src/domain/wire/messages.dart';

/// The sender's public key.
final senderKey = 'aa' * 32;

/// The receivers by their short names.
final contactKeys = {'B': 'bb' * 32, 'C': 'cc' * 32};

/// The offers the user can post: two of the same shape (an edit) and one of the other side (a replacement).
const offerInputs = {
  'sell 100': (side: Side.sell, amount: 100),
  'sell 200': (side: Side.sell, amount: 200),
  'buy 100': (side: Side.buy, amount: 100),
};

/// How many times each kind of event may happen on one path; `contacts` is how many of B and C exist.
typedef Budget = Map<String, int>;

final class _Clock implements Clock {
  int ms = 0;
  @override
  Instant now() => Instant(ms);
  @override
  Cancelable after(Duration delay, void Function() callback) => _Never();
}

final class _Never implements Cancelable {
  @override
  void cancel() {}
}

final class _Entropy implements Entropy {
  int n = 0;
  @override
  Uint8List bytes(int len) {
    n++;
    final out = Uint8List(len);
    var v = n;
    for (var i = len - 1; i >= 0 && v > 0; i--) {
      out[i] = v & 0xff;
      v >>= 8;
    }
    return out;
  }
}

final class _Kv implements SecureKv {
  @override
  Future<Uint8List?> get(String key) async => null;
  @override
  Future<List<String>> keys({String prefix = ''}) async => const [];
  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) async {}
}

/// Thrown by the network to stop the process between a committed handoff record and the send.
final class _Crash implements Exception {}

/// The relay as seen by the sender: handed messages await publication, then delivery.
final class _Net implements MessagingNetwork {
  _Net(this.w);
  final Live w;

  @override
  NetworkStatus get status => NetworkStatus(myOpen: w.j['online'] == true ? 1 : 0, roomOpen: const {});

  @override
  RoomHealth health(RoomId r) => RoomHealth.ok;

  @override
  Future<Result<SendReceipt, NetFailure>> send(
    RoomId room,
    PeerPayload content,
    OutboxKey key, {
    required int kind,
    required List<List<String>> tags,
    required int createdAtS,
  }) async {
    if (w.j['crash'] == true) {
      w.j['crash'] = false;
      throw _Crash();
    }
    final body = utf8.decode(content.bytes);
    w.checkHandoff(room.value, decodeWire(body)!);
    if (w.j['reject'] == true) {
      w.j['reject'] = false;
      return const Err(NetFailure.offline);
    }
    final r = 'r${w.j['receipts']}';
    w.j['receipts'] = (w.j['receipts']! as int) + 1;
    w.msgs.add({'r': r, 'key': key.value, 'room': room.value, 'body': body, 'st': 'handed', 'told': false});
    return Ok(SendReceipt(r));
  }

  @override
  Future<Set<OutboxKey>> pendingOutbox(RoomId room) async => {
    for (final m in w.msgs)
      if (m['room'] == room.value && m['st'] == 'handed') OutboxKey(m['key']! as String),
  };

  @override
  Future<Set<OutboxKey>> recall(RoomId room, Set<OutboxKey> keys, {bool allNonHello = false}) async {
    final removed = <OutboxKey>{};
    w.msgs.removeWhere((m) {
      final hit =
          m['room'] == room.value &&
          m['st'] == 'handed' &&
          (allNonHello || keys.contains(OutboxKey(m['key']! as String)));
      if (hit) removed.add(OutboxKey(m['key']! as String));
      return hit;
    });
    return removed;
  }

  @override
  Future<List<RoomEntry>> rooms() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('$invocation');
}

/// One world rebuilt from its JSON value around the real ledger objects.
final class Live {
  Live(String snapshot) : j = jsonDecode(snapshot) as Map<String, dynamic> {
    clock.ms = j['clock']! as int;
    entropy.n = j['ent']! as int;
    sender = CoreState(clock, entropy)
      ..kv = _Kv()
      ..data = (j['a']! as Map<String, dynamic>).cast<String, Object?>();
    _boot();
    offers.retryAt.addAll((j['retryAt']! as Map<String, dynamic>).cast<String, int>());
    offers.tries.addAll((j['tries']! as Map<String, dynamic>).cast<String, int>());
    for (final e in (j['rk'] as Map<String, dynamic>? ?? {}).entries) {
      final v = e.value as Map<String, dynamic>;
      gate.receiptKeys[e.key] = (room: v['room']! as String, key: v['key']! as String);
    }
  }

  final Map<String, dynamic> j;
  final clock = _Clock();
  final entropy = _Entropy();
  late final CoreState sender;
  late OutboundGate gate;
  late CoreOffers offers;

  List<Map<String, dynamic>> get msgs => (j['msgs']! as List<dynamic>).cast<Map<String, dynamic>>();
  Map<String, dynamic> get ghost => j['ghost']! as Map<String, dynamic>;
  Budget get budget => (j['budget']! as Map<String, dynamic>).cast<String, int>();

  /// A new process over the same committed profile: in-memory retry state is gone.
  void _boot() {
    gate = OutboundGate(sender, (_) => null)..activeNetwork = _Net(this);
    offers = CoreOffers(sender, gate);
  }

  String snapshot() {
    j['clock'] = clock.ms;
    j['ent'] = entropy.n;
    j['a'] = sender.data;
    j['retryAt'] = offers.retryAt;
    j['tries'] = offers.tries;
    j['rk'] = {
      for (final e in gate.receiptKeys.entries) e.key: {'room': e.value.room, 'key': e.value.key},
    };
    return canonical(j);
  }

  void violate(String text) => j['violation'] ??= text;

  /// P1: an offer reaches the transport only for a live contact the user has on its current offer.
  void checkHandoff(String room, WireMessage message) {
    if (message is! OfferMsg) return;
    final to = room.substring(0, 1).toUpperCase();
    final g = ghost;
    final offer = g['offer'] as Map<String, dynamic>?;
    final notice = message.notice;
    final why = offer == null
        ? 'no offer is posted'
        : notice.id != g['id']
        ? 'it is not the current offer'
        : notice.side.name != offer['side'] || notice.amountMinor != offer['amount']
        ? 'it carries old terms (${notice.side.name} ${notice.amountMinor}, current ${offer['side']} ${offer['amount']})'
        : !(g['live']! as List).contains(to)
        ? '$to is deleted'
        : !(g['aud']! as List).contains(to)
        ? '$to is not in the audience of the current offer'
        : null;
    if (why != null) violate('P1 OfferSharedOnlyWithAudience: offer ${_label(notice.id)} handed to $to, but $why');
  }

  String _label(String id) {
    final names = (j['names']! as Map<String, dynamic>);
    return names[id] as String? ?? 'O?';
  }

  // ---- Commands, in the order of RealCore ----

  Future<void> postOffer(String name) async {
    final spec = offerInputs[name]!;
    final input = OfferInput(
      side: spec.side,
      currency: Currency.krw,
      amount: Money.fromMinor(spec.amount)!,
      feePct: 1,
      methods: const {PayMethod.lightning},
    );
    offers.resetRetry();
    final next = sender.copy();
    offers.post(next, input);
    if (!offers.canAllocate(next)) return;
    await sender.commit(next);
    _ghostPost(spec.side.name, spec.amount);
    await _maintenance();
  }

  Future<void> withdrawOffer() async {
    offers.resetRetry();
    final next = sender.copy();
    offers.withdraw(next);
    if (!offers.canAllocate(next)) return;
    await sender.commit(next);
    ghost['offer'] = null;
    ghost['id'] = null;
    ghost['aud'] = <String>[];
    await _maintenance();
  }

  Future<void> audience(String peer, bool include) async {
    final key = contactKeys[peer]!;
    if (!sender.live(key)) return;
    offers.resetRetry();
    final next = sender.copy();
    offers.audience(next, key, include);
    if (!offers.canAllocate(next)) return;
    await sender.commit(next);
    final ex = (ghost['ex']! as List).cast<String>().toSet();
    final aud = (ghost['aud']! as List).cast<String>().toSet();
    if (include) {
      ex.remove(peer);
      if (ghost['offer'] != null) aud.add(peer);
    } else {
      ex.add(peer);
      aud.remove(peer);
    }
    ghost['ex'] = ex.toList()..sort();
    ghost['aud'] = aud.toList()..sort();
    await _maintenance();
  }

  Future<void> deleteContact(String peer) async {
    final key = contactKeys[peer]!;
    if (!sender.live(key)) return;
    final next = sender.copy();
    next['rel:t:$key'] = {'at': sender.now};
    next.remove('rel:c:$key');
    next.remove('rel:scan:$key');
    next.remove('rel:confirm:$key');
    for (final k in next.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':$key')).toList()) {
      next.remove(k);
    }
    next.remove('of:in:$key');
    next.remove('of:out:$key');
    await sender.commit(next);
    ghost['live'] = (ghost['live']! as List).where((p) => p != peer).toList();
    ghost['aud'] = (ghost['aud']! as List).where((p) => p != peer).toList();
    await gate.recallDeleted(key);
  }

  void _ghostPost(String side, int amount) {
    final g = ghost;
    final old = g['offer'] as Map<String, dynamic>?;
    if (old != null && old['side'] == side) {
      g['offer'] = {'side': side, 'amount': amount};
      return;
    }
    final id = sender.record('of:mine')!['id']! as String;
    final names = j['names']! as Map<String, dynamic>;
    names[id] = 'O${names.length + 1}';
    g['offer'] = {'side': side, 'amount': amount};
    g['id'] = id;
    final ex = (g['ex']! as List).toSet();
    g['aud'] = (g['live']! as List).where((p) => !ex.contains(p)).toList();
  }

  /// RealCore._maintenance, reduced to the offer ledger: no expiry is reachable within the bounds.
  Future<void> _maintenance() => offers.flush();

  // ---- Transport events ----

  /// The relay accepts a handed message; the receipt reaches the sender later.
  void publish(int i) => msgs[i]['st'] = 'published';

  /// RealCore._sendUpdate for a published receipt.
  Future<void> tell(int i) async {
    final m = msgs[i];
    m['told'] = true;
    await _sendUpdate(m['r']! as String, SendState.published);
  }

  /// The relay gives up on a handed message. With [zombie], a copy still arrives later anyway.
  Future<void> fail(int i, SendState state, {required bool zombie}) async {
    final m = msgs[i];
    if (zombie) {
      m['st'] = 'zombie';
      m['told'] = true;
    } else {
      msgs.removeAt(i);
    }
    await _sendUpdate(m['r']! as String, state);
  }

  /// RealCore._sendUpdate. The relay copy of a resendNeeded message is already gone (see [fail]),
  /// and there are no trades, so `dropResend` and the trade fallback have nothing to do.
  Future<void> _sendUpdate(String receipt, SendState state) async {
    await offers.update(SendUpdate(r: SendReceipt(receipt), s: state));
    if (state != SendState.stuck) {
      final item = gate.receiptKeys.remove(receipt);
      if (item != null) {
        final next = sender.copy();
        (next['ob:pending:${item.room}'] as List<Object?>?)?.remove(item.key);
        await sender.commit(next);
      }
      for (final key in sender.data.keys.where((k) => k.startsWith('ob:pending:')).toList()) {
        if ((sender.data[key]! as List<Object?>).isEmpty) continue;
        final pending = await gate.network.pendingOutbox(RoomId(key.substring(11)));
        final next = sender.copy();
        (next[key]! as List<Object?>).cast<String>().removeWhere((k) => !pending.contains(OutboxKey(k)));
        await sender.commit(next);
      }
    }
    await _maintenance();
  }

  /// A restart: RealCore.start reconciles handed keys with the transport, then runs maintenance.
  Future<void> restart() async {
    _boot();
    for (final m in msgs) {
      m['told'] = true;
    }
    for (final key in sender.peers.toList()) {
      final room = sender.room(key);
      if (room == null) continue;
      final pending = await gate.network.pendingOutbox(RoomId(room));
      final next = sender.copy();
      final saved = (sender.data['ob:pending:$room'] as List<Object?>? ?? []).cast<String>().toSet();
      next['ob:pending:$room'] = saved.where((k) => pending.contains(OutboxKey(k))).toList();
      for (final k in next.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':$key'))) {
        final last = (next[k]! as Record)['last'] as Record?;
        if (last != null && last['published'] != true && !pending.contains(OutboxKey(last['key']! as String))) {
          last['lost'] = true;
        }
      }
      await sender.commit(next);
    }
    await _maintenance();
  }

  /// Both ends move the channel of [peer] to a fresh room at once.
  Future<void> rebind(String peer) async {
    final key = contactKeys[peer]!;
    if (!sender.live(key)) return;
    final old = sender.room(key)!;
    final room = '${peer.toLowerCase()}${int.parse(old.substring(1)) + 1}';
    final next = sender.copy();
    (next['ch:$key']! as Record)['room'] = room;
    offers.bind(next, key, room);
    await sender.commit(next);
    final rooms = j['rooms']! as Map<String, dynamic>;
    rooms[peer] = [...rooms[peer]! as List, room];
    await _maintenance();
  }

  Future<void> goOnline() async {
    j['online'] = true;
    offers.resetRetry();
    await _maintenance();
  }

  Future<void> timePasses() async {
    clock.ms += 600001;
    await _maintenance();
  }

  /// Runs [action], turning a crash inside it into a restart over the committed profile.
  Future<void> guarded(Future<void> Function() action) async {
    try {
      await action();
    } on _Crash {
      await restart();
    }
  }

  /// The notes of the last [settleAndCheck]: how the network settled and the arrivals that broke P2.
  final settleNotes = <String>[];

  /// P2: once the network is healthy and quiet, every live contact sees exactly the current offer
  /// if it is in its audience, and no offer otherwise, whatever order its copies arrived in.
  Future<String?> settleAndCheck() async {
    j['online'] = true;
    j['reject'] = false;
    j['crash'] = false;
    offers.resetRetry();
    await _maintenance();
    bool untold(Map<String, dynamic> m) => m['st'] == 'published' && m['told'] == false;
    for (var round = 0; round < 40; round++) {
      var moved = false;
      for (var i = 0; i < msgs.length; i++) {
        if (msgs[i]['st'] == 'handed') {
          publish(i);
          moved = true;
        }
      }
      for (var i = msgs.indexWhere(untold); i >= 0; i = msgs.indexWhere(untold)) {
        await tell(i);
        moved = true;
      }
      if (!moved) break;
    }
    if (msgs.any((m) => m['st'] == 'handed' || untold(m))) return 'P2 OfferViewsConverge: the network never went quiet';
    settleNotes.add('(then the relay publishes every handed copy and A learns of each)');
    for (final peer in (ghost['live']! as List).cast<String>()) {
      final failure = await _everyArrivalOrder(peer);
      if (failure != null) return failure;
    }
    return null;
  }

  /// Plays every order in which [peer] can have received the copies sent to it: in each earlier room any
  /// subset in any order (a copy that comes after the move to a new room is dropped), in the current room
  /// all of them. A never reads B's or C's state, so when these arrivals happen between A's steps does not
  /// change what A does; only their order per receiver matters.
  Future<String?> _everyArrivalOrder(String peer) async {
    final rooms = ((j['rooms']! as Map<String, dynamic>)[peer]! as List).cast<String>();
    var reached = <String, List<String>>{canonical((j['recv']! as Map<String, dynamic>)[peer]): <String>[]};
    for (final (epoch, room) in rooms.indexed) {
      if (epoch > 0) {
        final moved = <String, List<String>>{};
        for (final e in reached.entries) {
          final r = _receiver(e.key);
          final next = r.state.copy();
          (next['ch:$senderKey']! as Record)['room'] = room;
          r.offers.bind(next, senderKey, room);
          await r.state.commit(next);
          moved.putIfAbsent(canonical(r.state.data), () => [...e.value, '$peer moves to room $room']);
        }
        reached = moved;
      }
      final copies = [
        for (final m in msgs)
          if (m['room'] == room && m['st'] != 'handed') m,
      ];
      final everything = (1 << copies.length) - 1;
      final last = epoch == rooms.length - 1;
      final seen = <String>{};
      final ends = <String, List<String>>{};
      var layer = [for (final e in reached.entries) (state: e.key, used: 0, path: e.value)];
      while (layer.isNotEmpty) {
        final nextLayer = <({String state, int used, List<String> path})>[];
        for (final node in layer) {
          if (!seen.add('${node.used}|${node.state}')) continue;
          if (!last || node.used == everything) ends.putIfAbsent(node.state, () => node.path);
          for (var i = 0; i < copies.length; i++) {
            if (node.used & (1 << i) != 0) continue;
            final r = _receiver(node.state);
            final next = r.state.copy();
            final msg = decodeWire(copies[i]['body']! as String)!;
            if (msg is OfferMsg || msg is Withdraw) r.offers.receive(next, senderKey, room, msg);
            await r.state.commit(next);
            nextLayer.add((
              state: canonical(r.state.data),
              used: node.used | (1 << i),
              path: [...node.path, '$peer receives ${_describe(this, copies[i])}'],
            ));
          }
        }
        layer = nextLayer;
      }
      reached = ends;
    }
    final g = ghost;
    final offer = g['offer'] as Map<String, dynamic>?;
    final expected = offer != null && (g['aud']! as List).contains(peer);
    for (final e in reached.entries) {
      final shown = (jsonDecode(e.key) as Map<String, dynamic>)['of:in:$senderKey'] as Map<String, dynamic>?;
      final notice = shown?['state'] == 'shown' ? shown!['notice'] as Map<String, dynamic> : null;
      String? why;
      if (expected && notice == null) {
        why =
            '$peer is in the audience of ${_label(g['id']! as String)} (${offer['side']} ${offer['amount']}) '
            'but sees no offer from A';
      } else if (expected &&
          (notice!['id'] != g['id'] || notice['side'] != offer['side'] || notice['amountMinor'] != offer['amount'])) {
        why =
            '$peer sees ${_label(notice['id']! as String)} (${notice['side']} ${notice['amountMinor']}) '
            'instead of ${_label(g['id']! as String)} (${offer['side']} ${offer['amount']})';
      } else if (!expected && notice != null) {
        why =
            '$peer still sees ${_label(notice['id']! as String)} (${notice['side']} ${notice['amountMinor']}) '
            'although ${offer == null ? 'A has no offer' : '$peer is not in the audience'}';
      }
      if (why != null) {
        settleNotes.addAll(e.value);
        return 'P2 OfferViewsConverge: $why';
      }
    }
    return null;
  }

  ({CoreState state, CoreOffers offers}) _receiver(String data) {
    final state = CoreState(clock, entropy)
      ..kv = _Kv()
      ..data = (jsonDecode(data) as Map<String, dynamic>).cast<String, Object?>();
    return (state: state, offers: CoreOffers(state, OutboundGate(state, (_) => null)));
  }
}

/// The starting world: A is a live contact of B and C, each pair over its first room, everyone online.
String initialWorld({required Budget budget}) {
  const t0 = 1800000000000;
  final contacts = Map.fromEntries(contactKeys.entries.take(budget['contacts'] ?? contactKeys.length));
  Map<String, Object?> profile(String me, Map<String, String> contacts) => {
    'id:record': {'words': 'x', 'createdAtS': t0 ~/ 1000, 'pubkey': me},
    for (final e in contacts.entries) ...{
      'rel:c:${e.value}': {'id': 'c-${e.key}', 'pubkey': e.value, 'name': e.key, 'createdAt': t0},
      'ch:${e.value}': {'room': '${e.key.toLowerCase()}1'},
    },
  };
  return canonical({
    'clock': t0,
    'ent': 0,
    'receipts': 0,
    'online': true,
    'reject': false,
    'crash': false,
    'a': profile(senderKey, contacts),
    'recv': {
      for (final e in contacts.entries) e.key: profile(e.value, {e.key: senderKey}),
    },
    'rooms': {
      for (final e in contacts.entries) e.key: ['${e.key.toLowerCase()}1'],
    },
    'msgs': <Object?>[],
    'retryAt': <String, int>{},
    'tries': <String, int>{},
    'ghost': {'offer': null, 'id': null, 'aud': <String>[], 'ex': <String>[], 'live': contacts.keys.toList()},
    'names': <String, String>{},
    'budget': budget,
    'violation': null,
  });
}

/// One labelled transition from a world.
typedef Step = ({String label, Future<void> Function(Live w) run});

/// Every enabled step of [snapshot] within its remaining budget.
List<Step> steps(String snapshot) {
  final w = Live(snapshot);
  final b = w.budget;
  final out = <Step>[];
  void add(String label, String? cost, Future<void> Function(Live w) run) {
    if (cost != null && (b[cost] ?? 0) <= 0) return;
    out.add((
      label: label,
      run: (w) async {
        if (cost != null) (w.j['budget']! as Map<String, dynamic>)[cost] = b[cost]! - 1;
        await w.guarded(() => run(w));
      },
    ));
  }

  for (final name in offerInputs.keys) {
    add('A postOffer($name)', 'command', (w) => w.postOffer(name));
  }
  if (w.sender.record('of:mine') != null) add('A withdrawOffer()', 'command', (w) => w.withdrawOffer());
  for (final peer in contactKeys.keys) {
    if (!w.sender.live(contactKeys[peer]!)) continue;
    add('A exclude($peer)', 'command', (w) => w.audience(peer, false));
    add('A include($peer)', 'command', (w) => w.audience(peer, true));
    add('A deleteContact($peer)', 'command', (w) => w.deleteContact(peer));
    add('channel A-$peer moves to a new room', 'rebind', (w) => w.rebind(peer));
  }
  for (var i = 0; i < w.msgs.length; i++) {
    final m = w.msgs[i];
    final what = _describe(w, m);
    switch (m['st']) {
      case 'handed':
        add('relay publishes $what', null, (w) async => w.publish(i));
        add('relay fails $what (failed)', 'fail', (w) => w.fail(i, SendState.failed, zombie: false));
        add(
          'relay asks to resend $what (resendNeeded)',
          'fail',
          (w) => w.fail(i, SendState.resendNeeded, zombie: false),
        );
        add(
          'relay reports $what failed, but a copy is still delivered later',
          'zombie',
          (w) => w.fail(i, SendState.failed, zombie: true),
        );
      case 'published':
        if (m['told'] == false) add('A learns $what was published', null, (w) => w.tell(i));
    }
  }
  add('the next send is rejected', 'reject', (w) async => w.j['reject'] = true);
  add('the app stops right after recording its next handoff', 'crash', (w) async => w.j['crash'] = true);
  add('A restarts', 'restart', (w) => w.restart());
  if (w.j['online'] == true) {
    add('A goes offline', 'offline', (w) async => w.j['online'] = false);
  } else {
    add('A comes back online', null, (w) => w.goOnline());
  }
  add('10 minutes pass and maintenance runs', 'time', (w) => w.timePasses());
  return out;
}

String _describe(Live w, Map<String, dynamic> m) {
  final msg = decodeWire(m['body']! as String)!;
  final names = w.j['names']! as Map<String, dynamic>;
  return switch (msg) {
    OfferMsg(:final notice) =>
      'offer ${names[notice.id] ?? '?'} (${notice.side.name} ${notice.amountMinor}, n=${notice.n}) in room ${m['room']}',
    Withdraw(:final id, :final n) => 'withdraw ${names[id] ?? '?'} (n=$n) in room ${m['room']}',
    _ => '${msg.runtimeType}',
  };
}

/// Sorts object keys so equal worlds have equal text.
String canonical(Object? value) => jsonEncode(_sorted(value));

Object? _sorted(Object? v) => switch (v) {
  Map() => {for (final k in (v.keys.cast<String>().toList()..sort())) k: _sorted(v[k])},
  List() => [for (final e in v) _sorted(e)],
  _ => v,
};

/// What the search found.
final class Outcome {
  Outcome(this.states, this.trace, this.failure);
  final int states;
  final List<String> trace;
  final String? failure;
}

/// Breadth-first search over every world reachable within the budget; the first violation has a shortest path.
Future<Outcome> explore({required Budget budget, int maxStates = 2000000}) async {
  final start = initialWorld(budget: budget);
  String digest(String s) => sha1.convert(utf8.encode(s)).toString();
  final parent = <String, (String, String)?>{digest(start): null};
  var frontier = [start];
  List<String> path(String hash, String last) {
    final labels = <String>[last];
    var h = hash;
    for (var link = parent[h]; link != null; link = parent[h]) {
      labels.add(link.$2);
      h = link.$1;
    }
    return labels.reversed.toList();
  }

  while (frontier.isNotEmpty) {
    final next = <String>[];
    for (final world in frontier) {
      final hash = digest(world);
      for (final step in steps(world)) {
        final w = Live(world);
        await step.run(w);
        final after = w.snapshot();
        final h = digest(after);
        if (parent.containsKey(h)) continue;
        parent[h] = (hash, step.label);
        final violation = w.j['violation'] as String?;
        if (violation != null) return Outcome(parent.length, path(hash, step.label), violation);
        final settled = Live(after);
        final failure = await settled.settleAndCheck() ?? settled.j['violation'] as String?;
        if (failure != null) {
          return Outcome(parent.length, [...path(hash, step.label), ...settled.settleNotes], failure);
        }
        if (parent.length >= maxStates) {
          return Outcome(parent.length, const [], 'state limit $maxStates reached; the run is incomplete');
        }
        next.add(after);
      }
    }
    frontier = next;
  }
  return Outcome(parent.length, const [], null);
}
