/// The stored format check at start and the move of old data to the current format.
///
/// The check is a pure judgement ([decideFormat]). The move ([FormatMigrator]) runs right after unlock and
/// before the first write of the session, because the keys it reads and writes are in the encrypted store.
///
/// ```dart
/// final state = await readSchemaState(lock);
/// final decision = decideFormat(
///   lockRecordPresent: true,
///   domainKeysPresent: true,
///   schema: state,
///   config: const BootConfig(formatFrozen: true, build: BuildKind.deploy),
///   migrationsFrom: migrations.keys.toSet(),
/// );
/// // After unlock: a copy left by a stopped move is finished first, whatever the judgement said.
/// final result = await FormatMigrator(kv: kv, lock: lock).run(
///   from: decision is FormatMigrateAfterUnlock ? decision.from : null,
/// );
/// ```
library;

import 'dart:typed_data';

import '../ports/profile_vault.dart';
import '../ports/secure_kv.dart';
import 'lock_store.dart';
import 'records.dart';
import 'stored_key.dart';

/// The stored format this code reads and writes.
const int domainSchema = 1;

/// The kind of build, as named when the app is built.
enum BuildKind {
  /// A build for development: the only one that may wipe a frozen format.
  dev,

  /// A build for tests.
  test,

  /// The build that reaches people.
  deploy,
}

/// What the format check needs to know about the build.
final class BootConfig {
  /// A configuration of [build], frozen by default from the first public format.
  const BootConfig({this.formatFrozen = true, required this.build});

  /// Whether the stored format is frozen. Before the freeze no one holds data worth keeping, so a different
  /// format is simply wiped; after it, only a development build may wipe.
  final bool formatFrozen;

  /// The kind of build.
  final BuildKind build;
}

/// What `meta:schema` holds.
sealed class SchemaState {
  const SchemaState();
}

/// There is no `meta:schema`.
final class SchemaAbsent extends SchemaState {
  /// No format number.
  const SchemaAbsent();
}

/// `meta:schema` cannot be read as a format number.
final class SchemaDamaged extends SchemaState {
  /// A damaged format number.
  const SchemaDamaged();
}

/// `meta:schema` holds [number].
final class SchemaFound extends SchemaState {
  /// A format number [number].
  const SchemaFound(this.number);

  /// The stored format number.
  final int number;
}

/// Reads `meta:schema` from [lock] as a [SchemaState].
Future<SchemaState> readSchemaState(LockStore lock) async {
  try {
    final bytes = await lock.readSchema();
    if (bytes == null) return const SchemaAbsent();
    return SchemaFound(decodeRecord('meta:schema', bytes)! as int);
  } on StorageException catch (e) {
    if (e.failure != StorageFailure.damaged) rethrow;
    return const SchemaDamaged();
  }
}

/// Why the start stops with an error instead of going on.
enum StorageStop {
  /// The data is in a format this build neither reads nor may wipe.
  format('storage-format'),

  /// A stored value that must be intact cannot be read.
  damaged('storage-damaged'),

  /// The browser refused to store more.
  quota('storage-quota');

  const StorageStop(this.code);

  /// The code shown and written to the support log.
  final String code;
}

/// What the start does about the stored format.
sealed class FormatDecision {
  const FormatDecision();
}

/// Nothing is stored yet: set up a new profile.
final class FormatSetup extends FormatDecision {
  /// Set up a new profile.
  const FormatSetup();
}

/// The stored data is of another format and may be wiped: wipe it, then set up.
final class FormatWipeThenSetup extends FormatDecision {
  /// Wipe, then set up.
  const FormatWipeThenSetup();
}

/// The stored data is in the current format.
final class FormatReady extends FormatDecision {
  /// Go on.
  const FormatReady();
}

/// The stored data is in format [from] and a chain of moves reaches the current one: unlock, then move.
final class FormatMigrateAfterUnlock extends FormatDecision {
  /// Move from [from] after unlocking.
  const FormatMigrateAfterUnlock(this.from);

  /// The stored format number.
  final int from;
}

/// The start stops for [stop].
final class FormatError extends FormatDecision {
  /// Stop for [stop].
  const FormatError(this.stop);

  /// Why.
  final StorageStop stop;
}

/// Judges the stored format.
///
/// [migrationsFrom] holds the `N` of every move `N → N+1` that exists. [target] is the format this build
/// writes; it is a parameter only so that tests can stand in for a later format.
///
/// A damaged format number stops the start and wipes nothing. A format number above [target] means newer data
/// is read by an older build: it is neither moved nor wiped, whatever the build. Otherwise a format that is
/// absent or lower is different only when something else is stored. Before the freeze that is wiped; after it
/// only a development build wipes, and the others move the data when a chain of moves exists and stop when
/// not.
FormatDecision decideFormat({
  required bool lockRecordPresent,
  required bool domainKeysPresent,
  required SchemaState schema,
  required BootConfig config,
  required Set<int> migrationsFrom,
  int target = domainSchema,
}) {
  if (schema is SchemaDamaged) return const FormatError(StorageStop.damaged);
  final stored = schema is SchemaFound ? schema.number : null;
  final somethingStored = lockRecordPresent || domainKeysPresent;
  if (stored == target) return somethingStored ? const FormatReady() : const FormatSetup();
  // Checked before "nothing else stored": a newer number alone is still newer data, and a setup would write
  // over it.
  if (stored != null && stored > target) return const FormatError(StorageStop.format);
  if (!somethingStored) return const FormatSetup();
  if (!config.formatFrozen || config.build == BuildKind.dev) return const FormatWipeThenSetup();
  if (stored != null && _reaches(stored, target, migrationsFrom)) return FormatMigrateAfterUnlock(stored);
  return const FormatError(StorageStop.format);
}

bool _reaches(int from, int target, Set<int> migrationsFrom) {
  for (var n = from; n < target; n++) {
    if (!migrationsFrom.contains(n)) return false;
  }
  return true;
}

/// A move of the stored values from format `N` to `N+1`.
///
/// It is pure: the new values depend on [input] alone. [input] maps each stored key to its bytes; the result
/// maps each key it sets to its new bytes, or to null for a key it removes. A key the result leaves out keeps
/// its bytes.
typedef Migration = Map<String, Uint8List?> Function(Map<String, Uint8List?> input);

/// The moves, by the `N` they start from. Each takes format `N` to `N+1` and none skips a number: a stored
/// format further back is moved by running the moves one after another.
///
/// There is none yet, because the stored format has not changed since it was frozen.
final Map<int, Migration> migrations = {};

/// Observable stages of an in-progress format change.
enum MigrationStage {
  /// The encrypted source copy is durable.
  afterSnapshot,

  /// The destination records and the target format are durable.
  afterApply,

  /// Verification completed and the encrypted source copy can be removed.
  beforeDelete,
}

/// Applies format policy before unlocking and resumes unfinished moves before loading domain data.
final class ProfileStorageFormat {
  /// Uses the lock store to inspect and migrate the installed profile.
  ProfileStorageFormat({
    required this._lock,
    required this._config,
    this.target = domainSchema,
    Map<int, Migration>? registry,
    this.onStage,
    this.onReady,
  }) : _registry = registry ?? migrations;

  final LockStore _lock;
  final BootConfig _config;
  final Map<int, Migration> _registry;

  /// The format understood by the current build.
  final int target;

  /// Observes a durable boundary before migration continues.
  final Future<void> Function(MigrationStage)? onStage;

  /// Observes the profile after any pending migration completes.
  final Future<void> Function(SecureKv)? onReady;
  int? _migrateFrom;

  /// Checks the locked profile and records the migration to apply after unlock.
  Future<void> inspect({required bool vaultPresent, required Future<void> Function() wipe}) async {
    _migrateFrom = null;
    try {
      if (await _lock.isReplaced()) throw const VaultException(VaultFailure.replaced);
      final schema = await readSchemaState(_lock);
      final domainKeysPresent = !vaultPresent && (await _lock.hasDomainData() || await _lock.readSnapshot() != null);
      switch (decideFormat(
        lockRecordPresent: vaultPresent,
        domainKeysPresent: domainKeysPresent,
        schema: schema,
        config: _config,
        migrationsFrom: _registry.keys.toSet(),
        target: target,
      )) {
        case FormatWipeThenSetup():
          await wipe();
        case FormatError(:final stop):
          throw VaultException(_vaultStop(stop));
        case FormatMigrateAfterUnlock(:final from):
          if (!vaultPresent) throw const VaultException(VaultFailure.storageDamaged);
          _migrateFrom = from;
        case FormatReady() when !vaultPresent:
          throw const VaultException(VaultFailure.storageDamaged);
        case FormatReady() || FormatSetup():
          break;
      }
    } on StorageException catch (error) {
      throw _vaultStorage(error);
    }
  }

  /// Finishes the pending migration before the application reads domain data.
  Future<void> migrate(SecureKv kv) async {
    try {
      final result = await FormatMigrator(
        kv: kv,
        lock: _lock,
        target: target,
        registry: _registry,
        onStage: onStage,
      ).run(from: _migrateFrom);
      if (result case MigrationStopped(:final reason)) throw VaultException(_vaultStop(reason));
      _migrateFrom = null;
      await onReady?.call(kv);
    } on StorageException catch (error) {
      throw _vaultStorage(error);
    }
  }

  /// Persists that the profile was superseded by another device.
  Future<void> markReplaced() => _lock.markReplaced();
}

VaultFailure _vaultStop(StorageStop stop) => switch (stop) {
  StorageStop.format => VaultFailure.storageFormat,
  StorageStop.damaged => VaultFailure.storageDamaged,
  StorageStop.quota => VaultFailure.storageQuota,
};

VaultException _vaultStorage(StorageException error) => VaultException(switch (error.failure) {
  StorageFailure.damaged => VaultFailure.storageDamaged,
  StorageFailure.quota => VaultFailure.storageQuota,
  _ => VaultFailure.storageUnavailable,
});

/// The move that changes nothing.
///
/// It stands in for a real move when the stored format is already the current one and a stopped move left a
/// copy behind, so the path through the copy is the one a real move takes.
Map<String, Uint8List?> migrate1To1(Map<String, Uint8List?> input) => {...input};

/// How a [FormatMigrator] run ended.
sealed class MigrationResult {
  const MigrationResult();
}

/// The stored data is in the current format and no copy is left.
final class MigrationDone extends MigrationResult {
  /// The run is finished.
  const MigrationDone();
}

/// The run stopped with [reason] and the start ends in that error.
final class MigrationStopped extends MigrationResult {
  /// A stop for [reason].
  const MigrationStopped(this.reason);

  /// Why it stopped.
  final StorageStop reason;
}

/// Moves the stored values to the current format, so that a stop at any point can be finished later.
///
/// The order is what makes that safe: the old bytes are copied into `meta:snapshot` before any key changes,
/// the new values and the new format number are written in one step, the result is read back, and only then is
/// the copy removed. A run that finds a copy begins again from it. Nothing here removes a key of its own: a key
/// goes only when a move says so, in the same step that writes the rest.
final class FormatMigrator {
  /// A migrator over [kv] and [lock].
  ///
  /// [registry] and [target] default to the real moves and format; tests pass others to stand in for a later
  /// format.
  FormatMigrator({
    required this._kv,
    required this._lock,
    Map<int, Migration>? registry,
    this.target = domainSchema,
    this.onStage,
  }) : _registry = registry ?? migrations;

  final SecureKv _kv;
  final LockStore _lock;
  final Map<int, Migration> _registry;

  /// The format the data is moved to.
  final int target;

  /// Observes a durable boundary before migration continues.
  final Future<void> Function(MigrationStage)? onStage;

  /// Finishes a move left by an earlier run, or begins one from format [from] when none is left.
  ///
  /// Without a copy and without [from] there is nothing to do. A copy always wins over [from]: its bytes are
  /// the data as it was before the first change.
  Future<MigrationResult> run({int? from}) async {
    try {
      return await _run(from);
    } on StorageException catch (e) {
      if (e.failure == StorageFailure.quota) return const MigrationStopped(StorageStop.quota);
      if (e.failure == StorageFailure.damaged) return const MigrationStopped(StorageStop.damaged);
      rethrow;
    }
  }

  Future<MigrationResult> _run(int? from) async {
    const damaged = StorageException(StorageFailure.damaged);
    const format = MigrationStopped(StorageStop.format);

    final saved = await _lock.readSnapshot();
    final int start;
    final Map<String, Uint8List> copy;
    if (saved != null) {
      // A count or digest that does not match the body is reported by the decoder as damage.
      final snapshot = decodeRecord('meta:snapshot', saved)! as Map<String, Object?>;
      final number = snapshot['from'];
      if (number is! int || number < 0) throw damaged;
      start = number;
      copy = {for (final e in (snapshot['keys']! as Map<String, Object?>).entries) e.key: e.value! as Uint8List};
    } else if (from == null) {
      return const MigrationDone();
    } else {
      start = from;
      // Refused before the copy is written: a move that cannot run must leave no copy to resume from.
      if (_stepsFrom(start) == null) return format;
      copy = await _lock.captureSnapshot((await _kv.keys()).where(_migratable).toList());
      await _lock.writeSnapshot(
        encodeRecord('meta:snapshot', {
          'from': start,
          'count': copy.length,
          'sha256': snapshotDigest(copy),
          'keys': copy,
        }),
      );
      await onStage?.call(MigrationStage.afterSnapshot);
    }

    final steps = _stepsFrom(start);
    if (steps == null) return format;
    final old = await _lock.openSnapshot(copy);
    if (old.length != copy.length || old.keys.any((key) => !_migratable(key))) throw damaged;
    final Map<String, Uint8List> next;
    try {
      next = _chain(steps, old);
    } on Object {
      return format;
    }
    // Before anything is written: a value the codec cannot read must not replace the old one, because the old
    // keys are what the stop leaves in place.
    if (!_shaped(old, next)) return format;

    final keys = next.keys.toList()..sort();
    final gone = old.keys.where((key) => !next.containsKey(key)).toList()..sort();
    await _lock.applyMigration([
      for (final key in keys) Put(key, next[key]!),
      for (final key in gone) Del(key),
    ], schema: encodeRecord('meta:schema', target));
    await onStage?.call(MigrationStage.afterApply);

    var verified = false;
    try {
      verified = await _holds(next, gone);
    } on StorageException catch (error) {
      // Losing the unlocked session interrupts the move. The next unlock can use
      // the durable copy. Other verification failures must attempt to restore it now.
      if (error.failure == StorageFailure.locked) rethrow;
    }
    if (!verified) {
      await _lock.restoreSnapshot(
        copy,
        keys.where((key) => !old.containsKey(key)).toList(),
        schema: encodeRecord('meta:schema', start),
      );
      return format;
    }
    await onStage?.call(MigrationStage.beforeDelete);
    await _lock.deleteSnapshot();
    return const MigrationDone();
  }

  /// The moves from [start] to [target] in order, or null when one is missing or [start] is past [target].
  List<Migration>? _stepsFrom(int start) {
    if (start > target) return null;
    if (start == target) return const [migrate1To1];
    final steps = <Migration>[];
    for (var n = start; n < target; n++) {
      final step = _registry[n];
      if (step == null) return null;
      steps.add(step);
    }
    return steps;
  }

  /// Whether every value a move changed or added is a record of a stored key.
  bool _shaped(Map<String, Uint8List> old, Map<String, Uint8List> next) {
    for (final entry in next.entries) {
      final before = old[entry.key];
      if (before != null && _same(before, entry.value)) continue;
      if (StoredKey.of(entry.key) == null) return false;
      try {
        decodeRecord(entry.key, entry.value);
      } on Object {
        return false;
      }
    }
    return true;
  }

  /// Reads the stored values back: the format number is the target, and every value written reads as its
  /// record and is the bytes meant.
  Future<bool> _holds(Map<String, Uint8List> next, List<String> gone) async {
    final schema = await _lock.readSchema();
    if (schema == null || decodeRecord('meta:schema', schema) != target) return false;
    for (final entry in next.entries) {
      final bytes = await _kv.get(entry.key);
      if (bytes == null || !_same(bytes, entry.value)) return false;
      if (StoredKey.of(entry.key) != null) decodeRecord(entry.key, bytes);
    }
    final present = (await _kv.keys()).toSet();
    return !gone.any(present.contains);
  }
}

/// Whether [key] is one the moves see: the `meta:` keys are in the lock store and the write token belongs to
/// the store itself.
bool _migratable(String key) => key != wtokenKey && !key.startsWith('meta:');

/// Runs [steps] one after another, each on what the one before left.
Map<String, Uint8List> _chain(List<Migration> steps, Map<String, Uint8List> old) {
  final state = <String, Uint8List>{for (final e in old.entries) e.key: Uint8List.fromList(e.value)};
  for (final step in steps) {
    final out = step({for (final e in state.entries) e.key: Uint8List.fromList(e.value)});
    for (final e in out.entries) {
      final value = e.value;
      if (value == null) {
        state.remove(e.key);
      } else if (_migratable(e.key)) {
        state[e.key] = Uint8List.fromList(value);
      } else {
        throw ArgumentError.value(e.key, 'key', 'a move may not set this key');
      }
    }
  }
  return state;
}

bool _same(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
