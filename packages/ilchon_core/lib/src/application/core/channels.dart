import 'dart:async';

import '../../domain/relationship/relationship.dart'
    hide ConnectDone, ConnectFailed, ConnectIdle, ConnectLinking, ConnectShowing;
import '../../domain/shared/instant.dart';
import '../../domain/wire/messages.dart';
import '../facade/ilchon_core.dart';
import '../outbound/mint.dart';
import '../ports/clock.dart';
import '../ports/messaging_network.dart';
import '../ports/net_types.dart';
import '../ports/result.dart';
import 'offers.dart';
import 'state.dart';

/// Mutual scan proof, room binding and lower-key channel repair.
final class CoreChannels {
  /// Coordinates registration proofs and channel maintenance in one mailbox.
  CoreChannels(this.s, this.gate, this.offers, this.view, this._enqueue, this._afterRepair);

  /// Committed profile workspace used by this coordinator.
  final CoreState s;

  /// The gate that revalidates every peer-visible effect.
  final OutboundGate gate;

  /// Offer-ledger reactions included in relationship and trade transactions.
  final CoreOffers offers;

  /// The connection-screen snapshot updated after committed proofs.
  final CoreView<ConnectView> view;
  final void Function(Future<void> Function()) _enqueue;
  final Future<void> Function() _afterRepair;
  final _repairs = <String, Completer<void>>{};
  final _accepting = <String, Completer<void>>{};
  final _proofTimers = <String, Cancelable>{};
  final _requestTimers = <String, List<Cancelable>>{};

  /// Unaccepted invitations waiting for a recent reciprocal scan.
  final buffered = <InviteId, RoomInvite>{};

  /// Whether the QR screen currently requests rotating codes.
  bool showing = false;

  /// Next QR replacement time in milliseconds.
  int rotateAt = 0;
  final _nextHello = <String, int>{};
  final _candidates = <String, List<({String room, int at})>>{};
  final _prove = <String>{};
  final _echo = <String, ({String room, String code})>{};
  final _echoCounts = <String, ({int at, int count})>{};

  /// Whether holder deadlines are suspended by page visibility.
  bool hidden = false;

  /// End of the bounded current transport catch-up window.
  int resumeUntil = 0;

  /// First signal of the current return, used for late deadline judgment.
  int backAt = 0;

  /// Oldest event time admitted during the current return window.
  int trustFrom = 0;
  int _tickAt = 0;

  /// Gives pending transport events time to arrive without sliding the first return signal.
  void resume({bool fresh = false}) {
    if (fresh) {
      _tickAt = s.now;
      for (final key in s.data.keys.where((k) => k.startsWith('rel:scan:'))) {
        _armRequests(key.substring(9));
      }
    }
    if (fresh || s.now > resumeUntil) {
      trustFrom = fresh ? 0 : resumeUntil;
      backAt = s.now;
    }
    final end = s.now + 15000;
    final cap = backAt + 60000;
    final until = end < cap ? end : cap;
    if (fresh || until > resumeUntil) resumeUntil = until;
  }

  int _eventAt(int seconds) => s.now < resumeUntil ? (seconds * 1000).clamp(trustFrom, s.now) : s.now;

  bool _holder(Record? scan, {int? at}) => scan?['holder'] == true && (at ?? s.now) - (scan!['at']! as num) <= 660000;

  bool _tagMatches(RoomTag? tag, int at) =>
      tag != null &&
      (s.data['rel:codes'] as List<Object?>? ?? []).cast<Record>().any(
        (c) => at - (c['createdAt']! as num) <= 780000 && codeTag(c['code']! as String) == tag.value,
      );

  void _countProof(Map<String, Object?> next, String peer, String room, int at) {
    final scan = next['rel:scan:$peer'] as Record?;
    if (!_holder(scan, at: at)) return;
    if ((at - (scan!['at']! as num)).abs() > 300000 && scan['boundIn'] != room) return;
    scan['proofSeenAt'] = at;
    final ch = next['ch:$peer'] as Record?;
    if (ch?['room'] == room &&
        (scan['boundIn'] == room || ch?['boundBy'] != null && s.now - (ch?['roomAt']! as num) <= 604800000)) {
      ch!['pinnedUntil'] = s.now + channelPinMs;
    }
  }

  /// Decides an unmatched holder deadline once, after any current return grace.
  Future<void> holderDeadline(String peer, {bool requested = false}) async {
    final scan = s.record('rel:scan:$peer');
    if (!_holder(scan) || scan!['fired'] == true || scan['proofSeenAt'] != null) return;
    if (!requested && (hidden || s.now < resumeUntil || s.now < (scan['at']! as num) + 300000)) return;
    final next = s.copy();
    (next['rel:scan:$peer']! as Record)['fired'] = true;
    await s.commit(next);
    final deadline = (scan['at']! as num) + 300000;
    final from = backAt > deadline ? backAt.clamp(0, s.now) : s.now;
    if (!requested && from - deadline > 60000 || scan['inviter'] != true) return;
    final code = scan['code']! as String;
    final result = await gate.open(peer, onlyRef: InviteRef(scan['kp']! as String), tag: RoomTag(codeTag(code)));
    if (result case Ok<RoomId, NetFailure>(:final value)) {
      final bound = s.copy();
      (bound['rel:scan:$peer']! as Record)['boundIn'] = value.value;
      (bound['rel:scan:$peer']! as Record)['groupId'] = value.value;
      await s.commit(bound);
      await bind(peer, value.value);
      await hello(peer, value.value, code);
      final proved = s.copy();
      (proved['rel:scan:$peer']! as Record)['provedIn'] = value.value;
      (proved['rel:scan:$peer']! as Record).remove('acked');
      await s.commit(proved);
      _armProof(peer, value.value, 0);
    }
  }

  void _armRequests(String peer) {
    for (final timer in _requestTimers.remove(peer) ?? <Cancelable>[]) {
      timer.cancel();
    }
    final scan = s.record('rel:scan:$peer');
    if (scan == null ||
        scan['holder'] == true ||
        scan['inviter'] == true ||
        scan['replied'] == true ||
        scan['groupId'] != null ||
        s.live(peer)) {
      return;
    }
    final waits = <int>[];
    var missed = false;
    for (final point in [10000, 40000]) {
      final remaining = (scan['at']! as num).toInt() + point - s.now;
      if (remaining > 0) {
        waits.add(remaining);
      } else {
        missed = true;
      }
    }
    if (missed) waits.add(0);
    _requestTimers[peer] = [
      for (final wait in waits)
        s.clock.after(Duration(milliseconds: wait), () {
          _enqueue(() async {
            final current = s.record('rel:scan:$peer');
            if (current == null ||
                current['at'] != scan['at'] ||
                current['holder'] == true ||
                current['groupId'] != null ||
                current['replied'] == true ||
                s.now - (current['at']! as num) >= 120000 ||
                s.live(peer)) {
              return;
            }
            final result = await gate.open(peer);
            if (result case Ok<RoomId, NetFailure>(:final value)) await gate.forget(value);
          });
        }),
    ];
  }

  void _armProof(String peer, String room, int index) {
    _proofTimers.remove(peer)?.cancel();
    const waits = [6000, 10000, 15000, 30000];
    if (index >= waits.length) return;
    _proofTimers[peer] = s.clock.after(Duration(milliseconds: waits[index]), () {
      _proofTimers.remove(peer);
      _enqueue(() async {
        final scan = s.record('rel:scan:$peer');
        if (!_holder(scan) || scan!['provedIn'] != room || scan['acked'] == true) return;
        await hello(peer, room, scan['code']! as String);
        _armProof(peer, room, index + 1);
      });
    });
  }

  /// Discards unbound rooms when their local scan is replaced or deleted.
  Future<void> dropCandidates(String peer) async {
    _finishAccept(peer);
    _proofTimers.remove(peer)?.cancel();
    for (final timer in _requestTimers.remove(peer) ?? <Cancelable>[]) {
      timer.cancel();
    }
    for (final candidate in _candidates.remove(peer) ?? <({String room, int at})>[]) {
      gate.heldRooms.remove(candidate.room);
      await gate.forget(RoomId(candidate.room));
    }
  }

  /// Drops ephemeral work when the profile closes; stored scans remain available on unlock.
  void clearRuntime() {
    for (final accept in _accepting.values) {
      accept.complete();
    }
    _accepting.clear();
    for (final repair in _repairs.values) {
      repair.complete();
    }
    _repairs.clear();
    for (final timer in _proofTimers.values) {
      timer.cancel();
    }
    _proofTimers.clear();
    for (final timers in _requestTimers.values) {
      for (final timer in timers) {
        timer.cancel();
      }
    }
    _requestTimers.clear();
    _candidates.clear();
    buffered.clear();
    _nextHello.clear();
    gate.heldRooms.clear();
    _echo.clear();
    _echoCounts.clear();
    _prove.clear();
    showing = false;
  }

  /// Shows a rotating QR as soon as an invite reference is available.
  Future<void> show() async {
    showing = true;
    view.set(const ConnectIdle());
    await issue();
  }

  /// Updates the QR once transport makes its invite reference available.
  Future<void> inviteRefChanged() async {
    if (view.current is ConnectIdle) {
      await issue();
    } else {
      refresh();
    }
  }

  /// Stores a new one-use code before making its QR visible.
  Future<void> issue() async {
    final ref = gate.network.myInviteRef;
    if (!showing || ref == null) return;
    final code = s.id();
    final next = s.copy();
    final codes = (next['rel:codes'] as List<Object?>? ?? [])
        .cast<Record>()
        .where((c) => s.now - (c['createdAt']! as num) < 780000)
        .toList();
    codes.add({'code': code, 'createdAt': s.now, 'used': false});
    next['rel:codes'] = codes;
    await s.commit(next);
    rotateAt = s.now + 30000;
    refresh();
  }

  /// Refreshes the displayed QR when its invite reference changes.
  void refresh() {
    final current = view.current;
    if (current is! ConnectShowing && current is! ConnectIdle && current is! ConnectFailed) return;
    final qr = _currentQr(scanned: current is ConnectShowing && current.scanned);
    if (qr != null) view.set(qr);
  }

  ConnectShowing? _currentQr({required bool scanned}) {
    if (!showing) return null;
    final ref = gate.network.myInviteRef;
    final code = (s.data['rel:codes'] as List<Object?>? ?? []).cast<Record>().lastOrNull;
    if (ref == null || code == null || code['used'] == true) return null;
    final exp = (code['createdAt']! as num) + 120000;
    if (exp <= s.now) return null;
    return ConnectShowing(
      payload: encodeConnectPayload(ConnectPayload(pk: s.me, code: code['code']! as String, exp: exp, kp: ref.value)),
      expiresAt: Instant(rotateAt),
      scanned: scanned,
    );
  }

  /// Validates a QR and persists the local half of a mutual proof.
  Future<void> scan(String text) async {
    final qr = decodeConnectPayload(text);
    if (qr == null) {
      view.set(const ConnectFailed(ConnectFailure.invalid));
      return;
    }
    if (qr.pk == s.me) {
      view.set(const ConnectFailed(ConnectFailure.self));
      return;
    }
    if (qr.exp <= s.now) {
      view.set(const ConnectFailed(ConnectFailure.expired));
      return;
    }
    await dropCandidates(qr.pk);
    final next = s.copy();
    next['rel:scan:${qr.pk}'] = {
      'pk': qr.pk,
      'code': qr.code,
      'at': s.now,
      'inviter': s.me.compareTo(qr.pk) < 0,
      'kp': qr.kp,
      'via': 'camera',
      if (s.live(qr.pk)) 'holder': true,
    };
    await s.commit(next);
    if (s.live(qr.pk)) {
      final next = s.copy();
      final room = s.room(qr.pk);
      if (room != null) {
        final scan = next['rel:scan:${qr.pk}']! as Record;
        scan['provedIn'] = room;
        for (final code in (next['rel:codes'] as List<Object?>? ?? []).cast<Record>()) {
          final used = (code['holderUses'] as Record?)?[qr.pk] as Record?;
          if (used?['in'] == room && s.now - (used?['at']! as num) <= 300000) {
            _countProof(next, qr.pk, room, (used!['at']! as num).toInt());
          }
        }
      }
      await s.commit(next);
      view.set(ConnectAlready(contact(qr.pk)));
      if (room != null && gate.usable(qr.pk)) {
        await hello(qr.pk, room, qr.code);
        _armProof(qr.pk, room, 0);
      }
      return;
    }
    view.set(_currentQr(scanned: true) ?? const ConnectLinking());
    if (s.me.compareTo(qr.pk) < 0) {
      final opened = await gate.open(qr.pk, onlyRef: InviteRef(qr.kp), tag: RoomTag(codeTag(qr.code)));
      if (opened case Ok<RoomId, NetFailure>(:final value)) {
        final bound = s.copy();
        (bound['rel:scan:${qr.pk}']! as Record)['groupId'] = value.value;
        await s.commit(bound);
        await hello(qr.pk, value.value, qr.code);
      } else if (opened case Err<RoomId, NetFailure>(:final error)) {
        view.set(
          ConnectFailed(switch (error) {
            NetFailure.inviteExpired || NetFailure.peerInviteRefInvalid => ConnectFailure.expired,
            // A missing package can also mean its relay did not answer.
            _ => ConnectFailure.network,
          }),
        );
      }
    } else {
      _armRequests(qr.pk);
      for (final invite in buffered.values.where((v) => v.inviter.hex == qr.pk).toList()) {
        buffered.remove(invite.id);
        await onInvite(invite);
      }
      if (s.data.containsKey('rel:t:${qr.pk}')) await reopen(qr.pk);
    }
  }

  /// Hands a validated proof to transport and remembers its retry count.
  Future<void> hello(String peer, String room, String code) async {
    final result = await gate.send(peer, room, Hello(code), OutboxKey('hello:${s.id()}'));
    if (result is Ok<SendReceipt, NetFailure>) {
      final next = s.copy();
      final scan = next['rel:scan:$peer'] as Record?;
      if (scan != null) {
        scan['sentAt'] = s.now;
        scan['resends'] = (scan['resends'] as num? ?? 0) + 1;
      }
      await s.commit(next);
      final count = s.record('rel:scan:$peer')?['resends'] as num? ?? 1;
      const waits = [6000, 10000, 15000, 30000];
      _nextHello[peer] = s.now + waits[(count.toInt() - 1).clamp(0, 3)];
    }
  }

  /// Accepts a trusted lower-key invite or handles a higher-key repair request.
  Future<void> onInvite(RoomInvite invite) async {
    final peer = invite.inviter.hex;
    if (peer.compareTo(s.me) > 0) {
      if (gate.known(peer)) {
        final ch = s.record('ch:$peer');
        final peerSent = (ch?['peerSentAtS'] as num?)?.toInt();
        final cutoff = peerSent ?? ((ch?['roomAt'] as num? ?? 0).toInt() ~/ 1000) - 600;
        if (invite.receivedAt.epochMs ~/ 1000 >= cutoff && (ch?['pinnedUntil'] as num? ?? 0) <= s.now) {
          if (_holder(s.record('rel:scan:$peer'))) {
            await holderDeadline(peer, requested: true);
          } else {
            await reopen(peer, answer: true);
          }
        }
      }
      await gate.ignore(invite.id);
      return;
    }
    if (!gate.known(peer) && !gate.scanned(peer)) {
      final codes = s.data['rel:codes'] as List<Object?>? ?? [];
      if (codes.cast<Record>().any((c) => s.now - (c['createdAt']! as num) < 600000) && buffered.length < 20) {
        buffered[invite.id] = invite;
      } else {
        await gate.ignore(invite.id);
      }
      return;
    }
    final tag = await gate.network.peekInviteTag(invite.id);
    final eventAt = _eventAt(invite.receivedAt.epochMs ~/ 1000);
    final matched = _tagMatches(tag, eventAt);
    final holder = s.room(peer) != null && _holder(s.record('rel:scan:$peer'), at: eventAt);
    if (gate.known(peer) && !matched && (holder || (s.record('ch:$peer')?['pinnedUntil'] as num? ?? 0) > s.now)) {
      await gate.ignore(invite.id);
      return;
    }
    if (gate.known(peer) && !matched && s.room(peer) != null && !(!s.live(peer) && gate.scanned(peer))) {
      final ch = s.record('ch:$peer');
      final moves = (ch?['moves'] as List<Object?>? ?? []).where((v) => s.now - (v! as num) < 86400000);
      if (invite.receivedAt.epochMs ~/ 1000 < (ch?['roomSentAtS'] as num? ?? 0) || moves.length >= 2) {
        await gate.ignore(invite.id);
        return;
      }
    }
    if (!gate.known(peer)) {
      final next = s.copy();
      (next['rel:scan:$peer']! as Record)['acceptInvite'] = invite.id.value;
      await s.commit(next);
      await _recoverAccept(peer);
      return;
    }
    final accepted = await gate.accept(invite, tagAt: eventAt);
    if (accepted case Ok<RoomId, NetFailure>(:final value)) {
      if (holder && matched) {
        _candidates.putIfAbsent(peer, () => []).add((room: value.value, at: invite.receivedAt.epochMs));
        gate.heldRooms.add(value.value);
        return;
      }
      final next = s.copy();
      final scan = next['rel:scan:$peer'] as Record?;
      if (scan != null && gate.scanned(peer)) scan['groupId'] = value.value;
      await s.commit(next);
      await bind(peer, value.value, remote: true, tagged: matched);
      if (scan?['holder'] == true && gate.scanned(peer)) await hello(peer, value.value, scan!['code']! as String);
    } else {
      await gate.ignore(invite.id);
    }
  }

  /// Completes saved acceptance before unbound rooms are discarded.
  Future<void> recoverAccepts() async {
    for (final peer in _accepting.keys.toList()) {
      if (s.record('rel:scan:$peer')?['acceptInvite'] == null) _finishAccept(peer);
    }
    for (final key in s.data.keys.where((key) => key.startsWith('rel:scan:')).toList()) {
      await _recoverAccept(key.substring(9));
    }
  }

  Future<void> _recoverAccept(String peer) async {
    final scan = s.record('rel:scan:$peer');
    final id = scan?['acceptInvite'] as String?;
    if (id == null || gate.known(peer) || !gate.scanned(peer)) {
      _finishAccept(peer);
      return;
    }
    final age = s.now - (scan!['at']! as num);
    if (age >= (scan['replied'] == true ? 604800000 : 120000)) {
      _finishAccept(peer);
      return;
    }
    _accepting.putIfAbsent(peer, Completer<void>.new);
    final invite = RoomInvite(id: InviteId(id), inviter: PeerId(peer), receivedAt: Instant(s.now));
    final accepted = await gate.accept(invite);
    if (accepted case Ok<RoomId, NetFailure>(:final value)) {
      final next = s.copy();
      final current = next['rel:scan:$peer']! as Record;
      current['groupId'] = value.value;
      current.remove('acceptInvite');
      final joined = (next['rel:joined'] as List<Object?>? ?? []).toList();
      if (!joined.contains(id)) joined.add(id);
      next['rel:joined'] = joined;
      await s.commit(next);
      _finishAccept(peer);
    } else if (accepted case Err<RoomId, NetFailure>(:final error)
        when error != NetFailure.offline &&
            error != NetFailure.storageFull &&
            error != NetFailure.storageUnavailable &&
            error != NetFailure.reloadRequired) {
      final next = s.copy();
      (next['rel:scan:$peer']! as Record).remove('acceptInvite');
      await s.commit(next);
      _finishAccept(peer);
      await gate.ignore(invite.id);
    }
  }

  void _finishAccept(String peer) {
    final pending = _accepting.remove(peer);
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  /// Stages the relationship changes caused by a received proof.
  Future<void> onHello(InboundMessage inbound, Hello msg, Map<String, Object?> next) async {
    final peer = inbound.sender.hex;
    final scan = s.record('rel:scan:$peer');
    final cand = _candidates[peer]?.where((c) => c.room == inbound.room.value).firstOrNull;
    if (gate.known(peer) &&
        (s.live(peer) || scan == null || scan['holder'] == true) &&
        (s.room(peer) == inbound.room.value || cand != null)) {
      final changed = next['rel:scan:$peer'] as Record?;
      if (_holder(changed) && msg.code == changed!['code'] && changed['provedIn'] == inbound.room.value) {
        changed['acked'] = true;
        return;
      }
      final at = _eventAt(inbound.claimedAtS);
      final codes = (next['rel:codes'] as List<Object?>? ?? []).cast<Record>();
      final mine = codes.where((c) => c['code'] == msg.code && at - (c['createdAt']! as num) <= 780000).firstOrNull;
      if (mine != null) {
        final echoKey = '$peer:${msg.code}';
        final prior = _echoCounts[echoKey];
        if (prior == null || s.now - prior.at >= 60000 || prior.count < 4) {
          _echo[peer] = (room: inbound.room.value, code: msg.code);
        }
        if (mine['usedBy'] != peer) {
          final uses = mine['holderUses'] as Record? ?? {};
          uses[peer] = {'in': inbound.room.value, 'at': at};
          mine['holderUses'] = uses;
          if (cand != null && changed != null) {
            changed['boundIn'] = cand.room;
            changed['groupId'] = cand.room;
            changed['provedIn'] = cand.room;
            changed.remove('acked');
            _prove.add(peer);
            final channel = next['ch:$peer']! as Record;
            channel['room'] = cand.room;
            channel['roomAt'] = s.now;
            channel['roomSentAtS'] = cand.at ~/ 1000;
            channel.remove('pinnedUntil');
            offers.bind(next, peer, cand.room);
          }
          _countProof(next, peer, inbound.room.value, at);
        }
      }
      return;
    }
    if (scan == null) return;
    if (!s.live(peer) && scan['groupId'] != inbound.room.value) return;
    if (s.live(peer) && scan['groupId'] != inbound.room.value && s.room(peer) != inbound.room.value) return;
    final codes = (next['rel:codes'] as List<Object?>? ?? []).cast<Record>();
    Record? code;
    for (final c in codes) {
      if (c['code'] == msg.code &&
          (c['usedBy'] == null || c['usedBy'] == peer) &&
          s.now - (c['createdAt']! as num) < 120000) {
        code = c;
      }
    }
    final low = s.me.compareTo(peer) < 0;
    if (s.live(peer)) {
      if (code != null && scan['holder'] == true && scan['acked'] != true) {
        (next['rel:scan:$peer']! as Record)['acked'] = true;
      }
      return;
    }
    if (low) {
      if (code == null) return;
      code['used'] = true;
      code['usedBy'] = peer;
      complete(next, peer, inbound.room.value);
      next['rel:confirm:$peer'] = {'groupId': inbound.room.value, 'code': msg.code, 'at': s.now};
    } else if (scan['replied'] == true && msg.code == scan['code']) {
      complete(next, peer, inbound.room.value);
    } else if (code != null && s.now - (scan['at']! as num) < 300000) {
      code['used'] = true;
      code['usedBy'] = peer;
      final changed = next['rel:scan:$peer']! as Record;
      changed['replied'] = true;
      changed['proofSeenAt'] = s.now;
    }
  }

  /// Stages contact creation, channel binding and current-offer eligibility atomically.
  void complete(Map<String, Object?> next, String peer, String room) {
    next.remove('rel:t:$peer');
    next['rel:c:$peer'] = {'id': peer, 'pubkey': peer, 'name': '', 'createdAt': s.now, 'via': 'camera'};
    next['ch:$peer'] = {'room': room, 'roomAt': s.now, 'roomSentAtS': s.now ~/ 1000};
  }

  /// Runs proof responses only after the received proof has been committed.
  Future<void> afterHello(String peer, Hello msg, {bool linked = false}) async {
    final echo = _echo.remove(peer);
    if (echo != null) {
      final key = '$peer:${echo.code}';
      final prior = _echoCounts[key];
      _echoCounts[key] = (at: s.now, count: prior == null || s.now - prior.at >= 60000 ? 1 : prior.count + 1);
      await gate.send(peer, echo.room, Hello(echo.code), OutboxKey('hello:${s.id()}'));
    }
    final scan = s.record('rel:scan:$peer');
    if (_holder(scan)) {
      if (scan!['acked'] == true) _proofTimers.remove(peer)?.cancel();
      if (_prove.remove(peer)) {
        await hello(peer, s.room(peer)!, scan['code']! as String);
        _armProof(peer, s.room(peer)!, 0);
      }
      if (scan['boundIn'] == s.room(peer)) {
        for (final c in _candidates.remove(peer) ?? <({String room, int at})>[]) {
          gate.heldRooms.remove(c.room);
          if (c.room != s.room(peer)) await gate.forget(RoomId(c.room));
        }
      }
      return;
    }
    if (scan == null) return;
    final room = scan['groupId'] as String? ?? s.room(peer);
    if (room == null) return;
    final low = s.me.compareTo(peer) < 0;
    if (s.live(peer)) {
      if (linked && (view.current is ConnectLinking || view.current is ConnectShowing)) {
        view.set(ConnectDone(contact(peer)));
      }
      if (low && s.record('rel:confirm:$peer')?['code'] == msg.code) {
        await hello(peer, room, msg.code);
        final next = s.copy();
        next.remove('rel:confirm:$peer');
        await s.commit(next);
      }
      if (scan['holder'] == true && msg.code != scan['code']) await hello(peer, room, msg.code);
    } else if (scan['replied'] == true && !low) {
      view.set(const ConnectLinking(waitingPeer: true));
      await hello(peer, room, scan['code']! as String);
    }
  }

  /// Projects the local contact and current channel health into an immutable view.
  ContactView contact(String peer) {
    final rec = s.record('rel:c:$peer')!;
    final room = s.room(peer);
    final health = room == null ? RoomHealth.missing : gate.network.health(RoomId(room));
    return ContactView(
      peer: PeerId(peer),
      name: rec['name']! as String,
      since: instant(rec['createdAt']),
      restored: rec['via'] == 'restore',
      channel: _channelNeedsReopening(health) ? ChannelView.reopening : ChannelView.open,
    );
  }

  /// Commits a replacement channel and clears room-specific offer state.
  Future<void> bind(String peer, String room, {bool remote = false, bool tagged = false}) async {
    final next = s.copy();
    final ch = next['ch:$peer'] as Record? ?? <String, Object?>{};
    ch['room'] = room;
    ch['roomAt'] = s.now;
    ch['roomSentAtS'] = s.now ~/ 1000;
    ch.remove('peerSentAtS');
    if (remote) {
      ch.remove('pending');
      ch.remove('tries');
      ch.remove('triedAt');
    } else {
      ch['pending'] = true;
    }
    ch.remove('moving');
    if (remote) {
      ch['boundBy'] = tagged ? 'tag' : 'remote';
      final field = tagged ? 'answered' : 'moves';
      final recent = (ch[field] as List<Object?>? ?? []).where((v) => s.now - (v! as num) < 86400000).toList();
      ch[field] = [...recent, s.now].reversed.take(2).toList().reversed.toList();
    }
    next['ch:$peer'] = ch;
    offers.bind(next, peer, room);
    await s.commit(next);
  }

  /// Repairs a known peer channel within the per-day movement budget.
  Future<void> reopen(String peer, {bool answer = false}) async {
    if (_repairs.containsKey(peer)) return;
    final ch = s.record('ch:$peer');
    final field = answer ? 'answered' : 'moves';
    final moves = (ch?[field] as List<Object?>? ?? []).where((v) => s.now - (v! as num) < 86400000).toList();
    if (moves.length >= 2 || moves.isNotEmpty && s.now - (moves.last! as num) < 60000) return;
    const waits = [60000, 600000, 3600000, 21600000, 21600000, 21600000, 86400000];
    final base = ch?['answerFrom'] as Record?;
    final run = !answer && base != null ? base : ch;
    final count = (answer && base == null ? 0 : run?['tries'] as num? ?? 0).toInt();
    final tried = (run?['triedAt'] as num?)?.toInt();
    if (count > 0 && tried != null && s.now < tried + waits[(count - 1).clamp(0, waits.length - 1)]) return;
    final next = s.copy();
    final channel = next['ch:$peer'] as Record? ?? <String, Object?>{};
    if (answer) {
      channel['answerFrom'] =
          base ??
          {if (ch?['tries'] != null) 'tries': ch!['tries'], if (ch?['triedAt'] != null) 'triedAt': ch!['triedAt']};
    } else {
      channel.remove('answerFrom');
    }
    channel['tries'] = count + 1;
    final startedAt = s.now;
    final room = s.room(peer);
    final live = s.live(peer);
    final deletedAt = s.record('rel:t:$peer')?['at'];
    final opensRoom = s.me.compareTo(peer) < 0;
    channel['triedAt'] = startedAt;
    if (opensRoom) channel['moving'] = startedAt;
    next['ch:$peer'] = channel;
    await s.commit(next);
    final repair = _repairs[peer] = Completer<void>();
    unawaited(() async {
      Result<RoomId, NetFailure>? result;
      try {
        result = await gate.open(peer);
      } catch (_) {
        // The persisted attempt time controls the next repair after a transport failure.
      }
      _enqueue(() async {
        if (!identical(_repairs[peer], repair)) return;
        try {
          if (result case Ok<RoomId, NetFailure>(:final value)) {
            if (!opensRoom ||
                s.room(peer) != room ||
                s.live(peer) != live ||
                s.record('rel:t:$peer')?['at'] != deletedAt ||
                s.record('ch:$peer')?['triedAt'] != startedAt) {
              await gate.forget(value, peer: PeerId(peer));
              return;
            }
            final moved = s.copy();
            final updated = moved['ch:$peer']! as Record;
            updated[field] = [...moves, s.now];
            if (answer) {
              final prior = updated.remove('answerFrom')! as Record;
              updated.remove('tries');
              updated.remove('triedAt');
              updated.addAll(prior);
            }
            await s.commit(moved);
            await bind(peer, value.value);
            final scan = s.record('rel:scan:$peer');
            if (scan?['holder'] == true && gate.scanned(peer)) await hello(peer, value.value, scan!['code']! as String);
          }
        } finally {
          _repairs.remove(peer);
          if (!repair.isCompleted) repair.complete();
        }
        await _afterRepair();
      });
    }());
  }

  /// Holds unbound rooms and inbound messages until acceptance or repair commits its room.
  Future<void>? pendingRepair(PeerId? peer, RoomId room) {
    if (peer == null) return null;
    return _accepting[peer.hex]?.future ?? (s.room(peer.hex) == room.value ? null : _repairs[peer.hex]?.future);
  }

  static bool _channelNeedsReopening(RoomHealth health) =>
      health == RoomHealth.missing ||
      health == RoomHealth.unreadable ||
      health == RoomHealth.removed ||
      health == RoomHealth.stuck;

  /// Checks known live and deleted peers for channels that need repair.
  Future<void> ensure() async {
    for (final peer in {...s.peers, ...s.data.keys.where((k) => k.startsWith('rel:t:')).map((k) => k.substring(6))}) {
      final room = s.room(peer);
      final health = room == null ? RoomHealth.missing : gate.network.health(RoomId(room));
      final ch = s.record('ch:$peer');
      // A closed route may recover in place. _strandTick accounts for prolonged outages.
      final broken =
          _channelNeedsReopening(health) &&
          (health != RoomHealth.stuck || (gate.network.status.roomOpen[RoomId(room!)] ?? 0) > 0);
      if (broken || ch?['moving'] != null) {
        await reopen(peer, answer: !broken && ch?['answerFrom'] != null);
      } else if (ch?['pending'] == true && room != null) {
        if (gate.network.peerJoined(RoomId(room))) {
          final next = s.copy();
          final confirmed = next['ch:$peer']! as Record;
          confirmed.remove('pending');
          confirmed.remove('tries');
          confirmed.remove('triedAt');
          await s.commit(next);
        } else {
          final wait = (ch?['tries'] as num? ?? 0) <= 1 ? 86400000 : 604800000;
          if (s.now - (ch?['roomAt'] as num? ?? s.now) >= wait) await reopen(peer);
        }
      }
    }
  }

  /// Rotates codes, expires attempts and retries pending channel work.
  Future<void> tick() async {
    if (_tickAt != 0 && s.now - _tickAt > 7000) resume();
    _tickAt = s.now;
    if (showing && rotateAt <= s.now && !(s.now < resumeUntil)) await issue();
    for (final invite in buffered.values.toList()) {
      if (s.now - invite.receivedAt.epochMs >= 300000) {
        buffered.remove(invite.id);
        await gate.ignore(invite.id);
      }
    }
    for (final key in s.data.keys.where((k) => k.startsWith('rel:scan:')).toList()) {
      final peer = key.substring(9);
      final scan = s.record(key)!;
      if (scan['holder'] == true) {
        await holderDeadline(peer);
        if (s.now >= resumeUntil && s.now - (scan['at']! as num) > 660000) {
          final candidates = _candidates.remove(peer) ?? <({String room, int at})>[];
          candidates.sort((a, b) => b.at.compareTo(a.at));
          for (final c in candidates) {
            gate.heldRooms.remove(c.room);
          }
          if (candidates.isNotEmpty && (s.record('ch:$peer')?['pinnedUntil'] as num? ?? 0) <= s.now) {
            await bind(peer, candidates.first.room, remote: true, tagged: true);
          }
          final expired = s.copy()..remove(key);
          await s.commit(expired);
          for (final c in candidates) {
            await gate.forget(RoomId(c.room));
          }
        }
        continue;
      }
      if (s.live(peer)) continue;
      final age = s.now - (scan['at']! as num);
      if (age >= (scan['replied'] == true ? 604800000 : 120000)) {
        final next = s.copy();
        final room = scan['groupId'] as String?;
        next.remove(key);
        await s.commit(next);
        if (room != null) await gate.forget(RoomId(room));
        view.set(const ConnectFailed(ConnectFailure.timeout));
        continue;
      }
      final room = scan['groupId'] as String?;
      if (room != null && (scan['resends'] as num? ?? 0) < 10 && (_nextHello[peer] ?? 0) <= s.now) {
        if (scan['inviter'] == true || scan['replied'] == true) await hello(peer, room, scan['code']! as String);
      }
    }
    await ensure();
  }
}
