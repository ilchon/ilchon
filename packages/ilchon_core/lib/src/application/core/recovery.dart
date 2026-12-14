import 'dart:convert';
import 'dart:typed_data';

import '../../domain/identity/identity.dart';
import '../../domain/recovery/recovery.dart';
import '../../domain/shared/instant.dart';
import '../facade/ilchon_core.dart';
import '../outbound/mint.dart';
import '../ports/identity_derivation.dart';
import '../ports/private_record_store.dart';
import '../ports/result.dart';
import 'state.dart';

/// Read-before-install recovery and fixed-size encrypted contact-list synchronization.
final class CoreRecovery {
  /// Coordinates temporary recovery reads and active-profile list copies.
  CoreRecovery(this.s, this.recoveryRecords, this.derivation, this.gate, {this.onStatus});

  /// Committed profile workspace used by this coordinator.
  final CoreState s;

  /// The adapter used for reads through temporary recovery handles.
  final PrivateRecordStore recoveryRecords;

  /// Public-key derivation used to verify the checked mnemonic.
  final IdentityDerivation derivation;

  /// The gate that revalidates every peer-visible effect.
  final OutboundGate gate;

  /// Optional observer invoked whenever verified backup status changes.
  final void Function(BackupStatusView)? onStatus;

  /// Latest backup verification status derived from relay readback.
  BackupStatusView status = BackupStatusView.initial;

  Future<bool>? _inFlightSync;
  PrivateRecordStore? _inFlightRecords;

  /// A checked recovery candidate retained only until installation or cancellation.
  ({String words, String peer, ContactList list})? pending;

  void _setStatus(BackupStatusView next) {
    status = next;
    onStatus?.call(next);
  }

  /// Drops synchronization and recovery state when the profile is locked or erased.
  void clearRuntime() {
    pending = null;
    _inFlightSync = null;
    _inFlightRecords = null;
    _setStatus(BackupStatusView.initial);
  }

  /// Reads and validates a recovery candidate from backup relays without installing it.
  Future<Result<({bool found}), CoreFailure>> check(String words) =>
      _checkWith(words, (handle) => recoveryRecords.fetchRecordsFor(handle));

  /// Reads and validates a recovery candidate from an exported encrypted backup [fileText].
  Future<Result<({bool found}), CoreFailure>> checkBackupFile(String words, String fileText) {
    if (recoveryRecords case final BackupFileCodec codec) {
      return _checkWith(words, (handle) => codec.openBackupFileFor(handle, fileText));
    }
    return Future.value(const Err(CoreFailure.corrupt));
  }

  Future<Result<({bool found}), CoreFailure>> _checkWith(
    String words,
    Future<Uint8List?> Function(RecordIdentity handle) fetchBody,
  ) async {
    pending = null;
    final normalized = normalizeWords(words);
    if (!validate(words)) return const Err(CoreFailure.badWords);
    final derived = await derivation.pubkeyOf(normalized);
    if (derived is! Ok<String, IdentityFailure>) return const Err(CoreFailure.badWords);
    RecordIdentity? handle;
    try {
      handle = await recoveryRecords.deriveRecordIdentity(normalized);
      final body = await fetchBody(handle);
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
      return Err(switch (error.failure) {
        RecordFailure.corrupt => CoreFailure.corrupt,
        RecordFailure.notAllowed => CoreFailure.notAllowed,
        _ => CoreFailure.network,
      });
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

  /// Computes relay persistence health from [copies] relative to the current local list digest.
  BackupStatusView evaluateStatus(List<RecordCopy> copies) {
    final currentList = list();
    final stamp = digest(currentList.contacts, currentList.deleted);
    final totalRelays = copies.length;
    final contacts = currentList.contacts.length;
    if (s.data['rc:listNewer'] == true) {
      return BackupStatusView(
        health: BackupHealth.newerVersion,
        verifiedRelays: 0,
        totalRelays: totalRelays,
        checkedAtMs: s.now,
        contactCount: contacts,
      );
    }
    if (stamp == emptyDigest) {
      return BackupStatusView(
        health: BackupHealth.empty,
        verifiedRelays: 0,
        totalRelays: totalRelays,
        checkedAtMs: s.now,
        contactCount: 0,
      );
    }
    var newerFound = false;
    final verifiedUrls = <String>{};
    for (final copy in copies) {
      if (!copy.answered || copy.body == null) continue;
      final text = utf8.decode(copy.body!, allowMalformed: true);
      if (_newer(text)) {
        newerFound = true;
        continue;
      }
      final decoded = decodeList(text, s.me, Instant(s.now));
      if (decoded != null && digest(decoded.contacts, decoded.deleted) == stamp) {
        verifiedUrls.add(copy.url);
      }
    }
    if (newerFound) {
      return BackupStatusView(
        health: BackupHealth.newerVersion,
        verifiedRelays: verifiedUrls.length,
        totalRelays: totalRelays,
        checkedAtMs: s.now,
        contactCount: contacts,
      );
    }
    final verified = verifiedUrls.length;
    final health = verified >= 2
        ? BackupHealth.verified
        : verified == 1
        ? BackupHealth.partial
        : BackupHealth.unavailable;
    return BackupStatusView(
      health: health,
      verifiedRelays: verified,
      totalRelays: totalRelays,
      checkedAtMs: s.now,
      contactCount: contacts,
    );
  }

  /// Exchanges relay data outside the mailbox and verifies readable copies afterwards.
  Future<bool> sync(
    PrivateRecordStore records, {
    required bool Function() active,
    required Future<T?> Function<T>(Future<T> Function()) commit,
  }) {
    final running = _inFlightSync;
    if (running != null && identical(_inFlightRecords, records)) return running;
    late final Future<bool> task;
    task = _syncWithCleanup(records, active: active, commit: commit, matchTask: () => task);
    _inFlightRecords = records;
    _inFlightSync = task;
    return task;
  }

  Future<bool> _syncWithCleanup(
    PrivateRecordStore records, {
    required bool Function() active,
    required Future<T?> Function<T>(Future<T> Function()) commit,
    required Future<bool> Function() matchTask,
  }) async {
    try {
      return await _runSync(records, active: active, commit: commit);
    } finally {
      if (identical(_inFlightSync, matchTask())) {
        _inFlightSync = null;
        _inFlightRecords = null;
      }
    }
  }

  Future<bool> _runSync(
    PrivateRecordStore records, {
    required bool Function() active,
    required Future<T?> Function<T>(Future<T> Function()) commit,
  }) async {
    final copies = await records.fetchRecords();
    final answered = copies.where((c) => c.answered).map((c) => c.url).toSet();
    if (answered.isEmpty) {
      await commit(() async => _setStatus(evaluateStatus(copies)));
      return false;
    }
    final publication = await commit(() => _merge(copies, answered));
    if (!active()) return true;
    if (publication == null) {
      await commit(() async => _setStatus(evaluateStatus(copies)));
      return true;
    }
    final (:at, list: toPublish) = publication;
    final successes = await gate.publishList(records, utf8.encode(encodeList(toPublish)), at, answered);
    await commit(() async {
      final after = s.copy();
      after['rc:listAt'] = at;
      after['rc:listSync'] = {
        'merged': <String, Object?>{},
        'pending': answered.difference(successes).toList()..sort(),
      };
      await s.commit(after);
    });
    if (!active()) return true;
    if (successes.isEmpty) {
      await commit(() async => _setStatus(evaluateStatus(copies)));
      return false;
    }
    List<RecordCopy>? readback;
    try {
      readback = await records.fetchRecords();
    } catch (_) {
      readback = null;
    }
    if (!active()) return true;
    await commit(() async {
      if (readback == null) {
        final currentList = list();
        _setStatus(
          BackupStatusView(
            health: currentList.contacts.isEmpty && currentList.deleted.isEmpty
                ? BackupHealth.empty
                : BackupHealth.unavailable,
            verifiedRelays: 0,
            totalRelays: copies.length,
            checkedAtMs: s.now,
            contactCount: currentList.contacts.length,
          ),
        );
        return;
      }
      _setStatus(evaluateStatus(readback));
    });
    return successes.length == answered.length;
  }

  /// Seals the current contact list as an authenticated encrypted backup file string.
  Future<Result<String, CoreFailure>> exportBackupFile(PrivateRecordStore records) async {
    if (records is! BackupFileCodec) return const Err(CoreFailure.corrupt);
    final BackupFileCodec codec = records as BackupFileCodec;
    try {
      final payload = Uint8List.fromList(utf8.encode(encodeList(list())));
      final sealed = await codec.exportBackupFile(payload, s.now ~/ 1000);
      return Ok(sealed);
    } on RecordStoreException catch (error) {
      return Err(error.failure == RecordFailure.notAllowed ? CoreFailure.notAllowed : CoreFailure.corrupt);
    } catch (_) {
      return const Err(CoreFailure.corrupt);
    }
  }

  /// Opens and merges contacts from an authenticated encrypted backup file into the active profile.
  Future<Result<({int imported}), CoreFailure>> importBackupFile(
    PrivateRecordStore records,
    String fileText, {
    required bool Function() active,
    required Future<T?> Function<T>(Future<T> Function()) commit,
  }) async {
    if (records is! BackupFileCodec) return const Err(CoreFailure.corrupt);
    final BackupFileCodec codec = records as BackupFileCodec;
    final Uint8List body;
    try {
      body = await codec.openBackupFile(fileText);
    } on RecordStoreException catch (error) {
      return Err(switch (error.failure) {
        RecordFailure.notAllowed => CoreFailure.notAllowed,
        RecordFailure.network => CoreFailure.network,
        _ => CoreFailure.corrupt,
      });
    } catch (_) {
      return const Err(CoreFailure.corrupt);
    }
    final String text;
    try {
      text = utf8.decode(body);
    } on FormatException {
      return const Err(CoreFailure.corrupt);
    }
    if (_newer(text)) return const Err(CoreFailure.newerVersion);
    final incoming = decodeList(text, s.me, Instant(s.now));
    if (incoming == null) return const Err(CoreFailure.corrupt);
    if (!active()) return const Err(CoreFailure.notReady);
    final imported = await commit(() async {
      final beforePeers = s.peers.toSet();
      final merged = applyPlanTo(list(), mergeInto(list(), incoming));
      await _applyListToState(merged);
      return s.peers.where((peer) => !beforePeers.contains(peer)).length;
    });
    if (imported == null) return const Err(CoreFailure.notReady);
    return Ok((imported: imported));
  }

  Future<void> _applyListToState(ContactList merged) async {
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
    await _applyListToState(merged);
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
