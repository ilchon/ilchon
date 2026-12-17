import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../domain/payments/payments.dart';
import '../../domain/shared/currency.dart';
import '../../domain/wire/messages.dart';
import '../../domain/wire/padding.dart';
import '../core/state.dart';
import '../ports/messaging_network.dart';
import '../ports/net_types.dart';
import '../ports/private_record_store.dart';
import '../ports/result.dart';

/// Capability constructed only after outbound has validated a room operation.
final class RoomAuthorization {
  RoomAuthorization._();
}

/// Capability constructed only for an unlocked, installed identity.
final class PublicationAuthorization {
  PublicationAuthorization._();
}

/// The sole gate for peer-visible operations. Callers run it in the profile mailbox.
final class OutboundGate {
  /// Creates the gate over the mailbox's current committed profile state.
  OutboundGate(this.state, this._tradeBasis);

  /// The current profile facts used for every authorization check.
  final CoreState state;
  final ({String id, String owner, Record offer})? Function(String peer) _tradeBasis;

  /// The transport port reached only after authorization.
  MessagingNetwork get network => activeNetwork!;

  /// The transport bound to the installed identity, if one is active.
  MessagingNetwork? activeNetwork;

  /// Candidate rooms retained until proof or scan expiry decides their binding.
  final heldRooms = <String>{};

  /// Handoffs observed in this process, used to reconcile pending keys.
  final receiptKeys = <String, ({String room, String key})>{};

  RoomOpTicket _ticket() => mintRoomOpTicketForOutbound(RoomAuthorization._());

  /// Publishes the installed identity's invite reference with a private capability.
  Future<void> publishInvite() async {
    if (state.me.isEmpty) return;
    await network.ensureMyInviteRefPublished(mintPeerPayloadTokenForOutbound(PublicationAuthorization._()));
  }

  /// Allows only fixed-size lists addressed to the dedicated list servers.
  Future<Set<String>> publishList(PrivateRecordStore store, Uint8List payload, int at, Set<String> to) async {
    const servers = {
      'wss://relay.coinos.io',
      'wss://relay.primal.net',
      'wss://purplerelay.com',
      'wss://relay.nostr.net',
    };
    if (state.me.isEmpty || payload.length != 32768 || !to.every(servers.contains)) return {};
    return store.publishRecords(payload, at, to);
  }

  /// Whether channel maintenance may treat this peer as live or deleted.
  bool known(String peer) => state.live(peer) || state.data.containsKey('rel:t:$peer');

  /// Whether a local scan still authorizes a registration invitation.
  bool scanned(String peer) {
    final scan = state.record('rel:scan:$peer');
    return scan != null && state.now - (scan['at']! as num) < 300000;
  }

  /// Authorizes a scanned QR invitation or a budgeted known-peer repair.
  Future<Result<RoomId, NetFailure>> open(String peer, {InviteRef? onlyRef, RoomTag? tag}) async {
    if (state.me.isEmpty || (!known(peer) && !scanned(peer))) return const Err(NetFailure.inviteExpired);
    final scan = state.record('rel:scan:$peer');
    final request = state.me.compareTo(peer) > 0 && onlyRef == null && scan != null && scan['groupId'] == null;
    if (!known(peer) && !request && onlyRef?.value != scan?['kp']) return const Err(NetFailure.peerInviteRefInvalid);
    final scanRoom =
        scan?['code'] != null && onlyRef?.value == scan?['kp'] && tag?.value == codeTag(scan!['code']! as String);
    if (known(peer) && !scanRoom) {
      final ch = state.record('ch:$peer');
      final moves = (ch?['moves'] as List<Object?>? ?? []).where((v) => state.now - (v! as num) < 86400000);
      final answered = (ch?['answered'] as List<Object?>? ?? []).where((v) => state.now - (v! as num) < 86400000);
      if (moves.length >= 2 && answered.length >= 2) return const Err(NetFailure.roomBusy);
    }
    return network.openRoomWith(PeerId(peer), _ticket(), onlyRef: onlyRef, tag: tag);
  }

  /// Accepts only a trusted lower-key invitation within channel constraints.
  Future<Result<RoomId, NetFailure>> accept(RoomInvite invite, {int? tagAt}) async {
    final peer = invite.inviter.hex;
    if ((!known(peer) && !scanned(peer)) || peer.compareTo(state.me) >= 0) {
      return const Err(NetFailure.inviteExpired);
    }
    final ch = state.record('ch:$peer');
    if ((ch?['pinnedUntil'] as num? ?? 0) > state.now) {
      final tag = await network.peekInviteTag(invite.id);
      final matched =
          tag != null &&
          (state.data['rel:codes'] as List<Object?>? ?? []).cast<Record>().any(
            (c) =>
                (tagAt ?? state.now) - (c['createdAt']! as num) <= 780000 && codeTag(c['code']! as String) == tag.value,
          );
      if (!matched) return const Err(NetFailure.roomBusy);
    }
    return network.accept(invite.id, _ticket());
  }

  /// Discards a received invitation without creating a relationship.
  Future<void> ignore(InviteId invite) => network.ignore(invite, _ticket());

  /// Forgets a transport room only when no channel or pending send uses it.
  Future<void> forget(RoomId room, {PeerId? peer}) async {
    if (peer != null && state.data.containsKey('rel:t:${peer.hex}') && !state.live(peer.hex)) {
      await _recall([room]);
    }
    if (heldRooms.contains(room.value)) return;
    if (peer != null && !known(peer.hex) && scanned(peer.hex)) {
      final scan = state.record('rel:scan:${peer.hex}');
      if (scan?['acceptInvite'] != null &&
          state.now - (scan!['at']! as num) < (scan['replied'] == true ? 604800000 : 120000)) {
        return;
      }
    }
    if (state.data.entries.any((e) => e.key.startsWith('ch:') && (e.value as Record)['room'] == room.value)) return;
    for (final e in state.data.entries.where((e) => e.key.startsWith('rel:scan:'))) {
      final scan = e.value! as Record;
      final peer = e.key.substring(9);
      if (scan['groupId'] == room.value &&
          (!state.live(peer) ||
              scan['holder'] == true && scan['acked'] != true && state.now - (scan['at']! as num) < 660000)) {
        return;
      }
    }
    if (state.data.entries.any(
      (e) => e.key.startsWith('rel:confirm:') && (e.value! as Record)['groupId'] == room.value,
    )) {
      return;
    }
    if (await network.pendingOutbox(room).then((v) => v.isNotEmpty)) return;
    await network.forget(room, _ticket());
  }

  /// Recalls every pending non-hello handoff after a committed local or merged deletion.
  Future<void> recallDeleted(String peer) async {
    if (state.live(peer)) return;
    await _recallFor({peer});
  }

  /// Committed deletions that must be applied before the port resumes publishing.
  Set<String> get savedDeletions => {
    for (final key in state.data.keys)
      if (key.startsWith('rel:t:') && !state.live(key.substring(6))) key.substring(6),
  };

  /// Retries recalls for committed deletions while the network is running.
  Future<void> recallSavedDeletions() => _recallFor(savedDeletions);

  Future<void> _recallFor(Set<String> peers) async {
    if (peers.isEmpty) return;
    final rooms = {
      for (final peer in peers)
        if (state.room(peer) case final room?) RoomId(room),
      for (final room in await network.rooms())
        if (peers.contains(room.peer?.hex)) room.id,
    };
    await _recall(rooms);
  }

  Future<void> _recall(Iterable<RoomId> rooms) async {
    Map<String, Object?>? next;
    for (final room in rooms) {
      final record = 'ob:pending:${room.value}';
      final saved = state.data[record] as List<Object?>?;
      final keys = saved?.cast<String>().map(OutboxKey.new).toSet() ?? <OutboxKey>{};
      var allNonHello = false;
      if (saved == null) {
        try {
          keys.addAll(await pendingNonHello(room));
        } catch (_) {
          allNonHello = true;
        }
      }
      final removed = keys.isEmpty && !allNonHello
          ? const <OutboxKey>{}
          : await network.recall(room, keys, allNonHello: allNonHello);
      if (saved != null && removed.isEmpty) continue;
      // If the pending read failed, the port has recalled every eligible key. Keep the
      // local ledger unknown so a later successful read can recover already-attempted keys.
      if (allNonHello) continue;
      next ??= state.copy();
      next[record] = keys.difference(removed).map((key) => key.value).toList();
    }
    if (next != null) await state.commit(next);
  }

  /// Returns the port-owned keys recorded in the application's pending ledger.
  Future<Set<OutboxKey>> pendingNonHello(RoomId room) async => {
    for (final key in await network.pendingOutbox(room))
      if (!key.isHello) key,
  };

  /// Whether handoff is allowed by current network and room health.
  bool usable(String peer) {
    final room = state.room(peer) ?? state.record('rel:scan:$peer')?['groupId'] as String?;
    if (room == null || network.status.myOpen == 0) return false;
    final h = network.health(RoomId(room));
    return h == RoomHealth.ok || h == RoomHealth.sending;
  }

  /// Whether a user-initiated chat can be handed off in the bound room now.
  bool chatRouteOpen(String peer) {
    final room = state.room(peer);
    return room != null && usable(peer) && (network.status.roomOpen[RoomId(room)] ?? 0) > 0;
  }

  /// Whether this text can be sent, including the selected trade's payment restrictions.
  bool allowsChat(String peer, String text, {String? entryId}) {
    final requests = splitPaymentText(text).map((part) => part.request).whereType<PaymentRequest>().toList();
    if (requests.isEmpty) return true;
    final basis = _tradeBasis(peer);
    if (basis == null || !paymentBasisAvailable(peer, basis)) return false;
    final buyerSide = basis.owner == 'me' ? Side.buy : Side.sell;
    if (basis.offer['side'] != buyerSide.name) return false;
    if (entryId != null) {
      final history = state.history(peer);
      final selection = history.lastIndexWhere((e) => e['kind'] == 'offerRef');
      final entry = history.indexWhere((e) => e['id'] == entryId);
      final lastDone = history.lastIndexWhere(
        (e) => e['kind'] == 'done' && e['mine'] == true && e['offerId'] == basis.id,
      );
      if (entry <= selection || entry <= lastDone) return false;
    }
    final methods = basis.offer['methods']! as List<Object?>;
    return requests.every((request) {
      final method = request is LightningPaymentRequest ? PayMethod.lightning : PayMethod.onchain;
      final expiresAt = request.expiresAt;
      return methods.contains(method.name) && request.mainnet && (expiresAt == null || state.now ~/ 1000 < expiresAt);
    });
  }

  /// Whether the selected offer is still open to payment requests in this room.
  bool paymentBasisAvailable(String peer, ({String id, String owner, Record offer}) basis) {
    if (!state.live(peer)) return false;
    final visible = basis.owner == 'me'
        ? !state.data.containsKey('of:ex:$peer')
        : state.record('of:in:$peer')?['state'] == 'shown';
    if (!visible) return false;
    final selection = state.history(peer).where((entry) => entry['kind'] == 'offerRef').lastOrNull;
    return selection?['offerId'] == basis.id && selection?['owner'] == basis.owner;
  }

  /// Revalidates message content, live relationship and the current offer or trade grant.
  bool allowed(String peer, String room, WireMessage message) {
    final live = state.live(peer);
    if (message is Hello) {
      final scan = state.record('rel:scan:$peer');
      final codes = state.data['rel:codes'] as List<Object?>? ?? [];
      final own = codes.cast<Record>().any(
        (c) =>
            c['code'] == message.code &&
            (c['usedBy'] == null || c['usedBy'] == peer) &&
            state.now - (c['createdAt']! as num) < 780000,
      );
      final fresh =
          scan != null &&
          (scan['code'] == message.code || own) &&
          state.now - (scan['at']! as num) <
              (scan['replied'] == true
                  ? 604800000
                  : scan['holder'] == true
                  ? 660000
                  : 300000);
      return (fresh || own && known(peer)) &&
          (state.room(peer) == room || scan?['groupId'] == room || heldRooms.contains(room));
    }
    if (!live || state.room(peer) != room) return false;
    final kind = switch (message) {
      OfferMsg() => 'offer',
      Withdraw() => 'withdraw',
      Chat() => 'chat',
      Done() => 'done',
      Reads() => 'reads',
      _ => '',
    };
    final reads = state.data['rel:reads:$peer'] as List<Object?>?;
    if (kind != 'reads' && reads != null && !reads.contains(kind)) return false;
    switch (message) {
      case OfferMsg(:final notice):
        final mine = state.record('of:mine');
        final aud = state.record('of:aud:${notice.id}:$peer');
        final storedCurrency = storedCurrencyCode(notice.unit, notice.currency);
        final storedQuote = storedQuoteCurrencyCode(notice.unit, notice.currency);
        return mine != null &&
            mine['id'] == notice.id &&
            aud?['state'] == 'active' &&
            !state.data.containsKey('of:ex:$peer') &&
            mine['amountMinor'] == notice.amountMinor &&
            mine['side'] == notice.side.name &&
            mine['currency'] == storedCurrency &&
            (mine['quoteCurrency'] as String?) == storedQuote &&
            mine['premium'] == notice.feePct &&
            mine['createdAt'] == notice.createdAt &&
            jsonEncode(mine['methods']) ==
                jsonEncode([
                  for (final m in PayMethod.values)
                    if (notice.methods.contains(m)) m.name,
                ]);
      case Withdraw(:final id):
        final aud = state.record('of:aud:$id:$peer');
        return aud?['room'] == room &&
            aud?['handedN'] != null &&
            (aud?['state'] == 'revoked' || state.record('of:mine')?['id'] != id);
      case Done(:final id, :final offerId, :final currency, :final unit, :final amountMinor):
        final entries = state.history(peer);
        final matching = entries.where((e) => e['id'] == id && e['mine'] == true && e['kind'] == 'done');
        if (matching.isEmpty) return false;
        final rec = matching.first;
        final storedCurrency = storedCurrencyCode(unit, currency);
        final storedQuote = storedQuoteCurrencyCode(unit, currency);
        if (rec['offerId'] != offerId ||
            rec['currency'] != storedCurrency ||
            (rec['quoteCurrency'] as String?) != storedQuote ||
            rec['amountMinor'] != amountMinor) {
          return false;
        }
        final refs = entries.where((e) => e['kind'] == 'offerRef' && e['offerId'] == offerId).toList();
        if (refs.isEmpty) return false;
        if (refs.last['owner'] == 'me') return !state.data.containsKey('of:ex:$peer');
        final incoming = state.record('of:in:$peer');
        final notice = incoming?['notice'] ?? incoming?['lastNotice'];
        return notice is Record && notice['id'] == offerId;
      case Chat(:final id, :final text):
        if (!allowsChat(peer, text, entryId: id)) return false;
        return state.history(peer).any((e) => e['id'] == id && e['mine'] == true && e['text'] == text);
      case Reads():
        return true;
      default:
        return false;
    }
  }

  /// Pads and hands off a message only after its final authorization check.
  Future<Result<SendReceipt, NetFailure>> send(String peer, String room, WireMessage message, OutboxKey key) async {
    if (message is Chat && !chatRouteOpen(peer)) return const Err(NetFailure.offline);
    if (!allowed(peer, room, message)) return const Err(NetFailure.inviteExpired);
    final result = await network.send(
      RoomId(room),
      PeerPayload(utf8.encode(padWire(message))),
      key,
      kind: 4242,
      tags: [
        ['seq', state.now.toString()],
      ],
      createdAtS: state.now ~/ 1000,
    );
    if (result case Ok<SendReceipt, NetFailure>(:final value)) {
      receiptKeys[value.value] = (room: room, key: key.value);
    }
    return result;
  }
}

/// The opaque room tag of a scanned one-use code.
String codeTag(String code) =>
    sha256.convert(utf8.encode(code)).bytes.take(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
