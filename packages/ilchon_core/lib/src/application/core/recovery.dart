import 'dart:convert';

import '../../domain/identity/identity.dart';
import '../../domain/recovery/recovery.dart';
import '../../domain/shared/instant.dart';
import '../outbound/mint.dart';
import '../ports/identity_derivation.dart';
import '../ports/private_record_store.dart';
import '../ports/result.dart';
import 'state.dart';

/// Read-before-install recovery and fixed-size encrypted contact-list synchronization.
final class CoreRecovery {
  /// Coordinates temporary recovery reads and active-profile list copies.
  CoreRecovery(this.s, this.recoveryRecords, this.derivation, this.gate);

  /// Committed profile workspace used by this coordinator.
  final CoreState s;

  /// The adapter used for reads through temporary recovery handles.
  final PrivateRecordStore recoveryRecords;

  /// Public-key derivation used to verify the checked mnemonic.
  final IdentityDerivation derivation;

  /// The gate that revalidates every peer-visible effect.
  final OutboundGate gate;

  /// A checked recovery candidate retained only until installation or cancellation.
  ({String words, String peer, ContactList list})? pending;

  /// Drops synchronization and recovery state when the profile is erased.
  void clearRuntime() {
    pending = null;
  }

  /// Reads and validates a recovery candidate without installing it.
  Future<Result<({bool found}), CoreFailure>> check(String words) async {
    pending = null;
    final normalized = normalizeWords(words);
    if (!validate(words)) return const Err(CoreFailure.badWords);
    final derived = await derivation.pubkeyOf(normalized);
    if (derived is! Ok<String, IdentityFailure>) return const Err(CoreFailure.badWords);
    RecordIdentity? handle;
    try {
      handle = await recoveryRecords.deriveRecordIdentity(normalized);
      final body = await recoveryRecords.fetchRecordsFor(handle);
      if (body == null) {
        pending = (words: normalized, peer: derived.value, list: const ContactList(contacts: [], deleted: []));
        return const Ok((found: false));
      }
      final text = utf8.decode(body);
      if (_newer(text)) return const Err(CoreFailure.newerVersion);
      final list = decodeList(text, derived.value, Instant(s.now));
      if (list == null) return const Err(CoreFailure.corrupt);
      pending = (words: normalized, peer: derived.value, list: list);
      return const Ok((found: true));
    } on RecordStoreException catch (error) {
      return Err(error.failure == RecordFailure.corrupt ? CoreFailure.corrupt : CoreFailure.network);
    } on FormatException {
      return const Err(CoreFailure.corrupt);
    } catch (_) {
      return const Err(CoreFailure.network);
    } finally {
      await handle?.forget();
    }
  }

  /// Builds one initial transaction with all restored contacts excluded.
  Map<String, Object?> restored() {
    final checked = pending!;
    return {
      'id:record': {'words': checked.words, 'createdAtS': s.now ~/ 1000, 'pubkey': checked.peer},
      for (final c in checked.list.contacts)
        'rel:c:${c.pubkey}': {
          'id': c.pubkey,
          'pubkey': c.pubkey,
          'name': c.name,
          'createdAt': c.createdAt,
          'via': 'restore',
        },
      for (final c in checked.list.contacts) 'of:ex:${c.pubkey}': true,
      for (final d in checked.list.deleted) 'rel:t:${d.pubkey}': {'at': d.deletedAt},
    };
  }

  /// The current local live contacts and deletion timestamps.
  ContactList list() => ContactList(
    contacts: [
      for (final peer in s.peers)
        ListedContact(peer, s.record('rel:c:$peer')!['name']! as String, s.record('rel:c:$peer')!['createdAt']! as num),
    ],
    deleted: [
      for (final key in s.data.keys.where((k) => k.startsWith('rel:t:')))
        ListedDeletion(key.substring(6), s.record(key)!['at']! as num),
    ],
  );

  /// Exchanges relay data outside the mailbox and applies it only to the same active profile.
  Future<bool> sync(
    PrivateRecordStore records, {
    required bool Function() active,
    required Future<T?> Function<T>(Future<T> Function()) commit,
  }) async {
    final copies = await records.fetchRecords();
    final answered = copies.where((c) => c.answered).map((c) => c.url).toSet();
    if (answered.isEmpty) return false;
    final publication = await commit(() => _merge(copies, answered));
    if (publication == null || !active()) return true;
    final (:at, :list) = publication;
    final successes = await gate.publishList(records, utf8.encode(encodeList(list)), at, answered);
    await commit(() async {
      final after = s.copy();
      after['rc:listAt'] = at;
      after['rc:listSync'] = {
        'merged': <String, Object?>{},
        'pending': answered.difference(successes).toList()..sort(),
      };
      await s.commit(after);
    });
    return successes.length == answered.length;
  }

  Future<({int at, ContactList list})?> _merge(List<RecordCopy> copies, Set<String> answered) async {
    var merged = list();
    var latest = 0;
    var newer = false;
    for (final copy in copies) {
      if (!copy.answered || copy.body == null) continue;
      latest = (copy.createdAtS ?? 0) > latest ? copy.createdAtS! : latest;
      final text = utf8.decode(copy.body!);
      if (_newer(text)) {
        newer = true;
        continue;
      }
      final incoming = decodeList(text, s.me, Instant(s.now));
      if (incoming != null) merged = applyPlanTo(merged, mergeInto(merged, incoming));
    }
    if (newer) {
      if (s.data['rc:listNewer'] != true) {
        final next = s.copy();
        next['rc:listNewer'] = true;
        await s.commit(next);
      }
      return null;
    }
    final next = s.copy();
    next.remove('rc:listNewer');
    final existing = s.peers.toSet();
    for (final contact in merged.contacts) {
      if (!existing.contains(contact.pubkey)) {
        next['rel:c:${contact.pubkey}'] = {
          'id': contact.pubkey,
          'pubkey': contact.pubkey,
          'name': contact.name,
          'createdAt': contact.createdAt,
          'via': 'restore',
        };
        next['of:ex:${contact.pubkey}'] = true;
      }
      next.remove('rel:t:${contact.pubkey}');
    }
    for (final tomb in merged.deleted) {
      final peer = tomb.pubkey;
      next.remove('rel:c:$peer');
      if (existing.contains(peer)) {
        next.remove('rel:scan:$peer');
        next.remove('rel:confirm:$peer');
      }
      next['rel:t:$peer'] = {'at': tomb.deletedAt};
      for (final key in next.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':$peer')).toList()) {
        next.remove(key);
      }
      next.remove('of:in:$peer');
      next.remove('of:out:$peer');
    }
    await s.commit(next);
    await gate.recallSavedDeletions();
    final stamp = digest(merged.contacts, merged.deleted);
    if (stamp == emptyDigest) return null;
    final pending = s.record('rc:listSync')?['pending'] as List<Object?>? ?? [];
    final matching = copies
        .where((c) => c.answered && c.body != null)
        .where((c) {
          final decoded = decodeList(utf8.decode(c.body!), s.me, Instant(s.now));
          return decoded != null && digest(decoded.contacts, decoded.deleted) == stamp;
        })
        .map((c) => c.url)
        .toSet();
    if (matching.length >= 2 && matching.containsAll(answered) && pending.isEmpty) return null;
    final at = (s.now ~/ 1000) > latest ? s.now ~/ 1000 : latest + 1;
    if (at > s.now ~/ 1000 + 86400) return null;
    final before = s.copy();
    before['rc:listSync'] = {'merged': <String, Object?>{}, 'pending': answered.toList()..sort()};
    await s.commit(before);
    return (at: at, list: merged);
  }
}

bool _newer(String text) {
  try {
    final raw = jsonDecode(text);
    return raw is Map<String, Object?> && raw['v'] is num && (raw['v']! as num) > 1;
  } on FormatException {
    return false;
  }
}
