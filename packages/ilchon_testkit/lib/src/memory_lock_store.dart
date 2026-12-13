import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'memory_secure_kv.dart';

/// A call of a [LockStore], for naming the one to fail.
enum LockStep {
  /// [LockStore.readSchema].
  readSchema,

  /// [LockStore.readSnapshot].
  readSnapshot,

  /// [LockStore.writeSnapshot].
  writeSnapshot,

  /// [LockStore.deleteSnapshot].
  deleteSnapshot,

  /// [LockStore.applyMigration].
  applyMigration,
}

/// One write that reached a [MemoryLockStore].
final class LockWrite {
  /// A write of [step] that came after [kvWritesBefore] writes to the encrypted store.
  const LockWrite(this.step, this.kvWritesBefore);

  /// Which call it was.
  final LockStep step;

  /// How many writes the encrypted store had taken when this one began. A migration step that writes before
  /// the copy shows as a nonzero count on the copy's own entry.
  final int kvWritesBefore;

  @override
  String toString() => '${step.name}@$kvWritesBefore';
}

/// A [LockStore] in memory over a [MemorySecureKv], with the faults tests need to inject.
///
/// ```dart
/// final kv = MemorySecureKv();
/// final lock = MemoryLockStore(kv)..failNext(LockStep.applyMigration);
/// ```
///
/// A failed call changes nothing, as a failed transaction would.
final class MemoryLockStore implements LockStore {
  /// A lock store whose [applyMigration] writes to [kv].
  MemoryLockStore(this.kv);

  /// The encrypted store [applyMigration] writes to.
  final MemorySecureKv kv;

  Uint8List? _schema;
  Uint8List? _snapshot;
  final Map<LockStep, ({int skip, StorageFailure failure})> _failNext = {};

  /// Every write that took effect, in order.
  final List<LockWrite> writeLog = [];

  /// Whether [writeSnapshot] throws [StorageFailure.quota] for lack of room.
  bool snapshotQuotaFull = false;

  /// The stored `meta:schema` bytes, or null.
  Uint8List? get schema => _schema == null ? null : Uint8List.fromList(_schema!);

  /// The stored `meta:snapshot` bytes, or null.
  Uint8List? get snapshot => _snapshot == null ? null : Uint8List.fromList(_snapshot!);

  /// Puts [bytes] under `meta:schema` without a log entry, or removes it when null.
  void seedSchema(Uint8List? bytes) => _schema = bytes == null ? null : Uint8List.fromList(bytes);

  /// Puts [bytes] under `meta:snapshot` without a log entry, or removes it when null.
  void seedSnapshot(Uint8List? bytes) => _snapshot = bytes == null ? null : Uint8List.fromList(bytes);

  /// Makes the next call of [step] (after skipping [skip] calls) fail with [failure] and change nothing.
  void failNext(LockStep step, {int skip = 0, StorageFailure failure = StorageFailure.unavailable}) {
    RangeError.checkNotNegative(skip, 'skip');
    _failNext[step] = (skip: skip, failure: failure);
  }

  /// Changes one byte of the stored snapshot so it no longer reads as the record that was written.
  void damageSnapshot() {
    final bytes = _snapshot;
    if (bytes == null || bytes.isEmpty) throw StateError('no snapshot to damage');
    bytes[0] = bytes[0] ^ 0xff;
  }

  void _enter(LockStep step) {
    final armed = _failNext[step];
    if (armed == null) return;
    if (armed.skip > 0) {
      _failNext[step] = (skip: armed.skip - 1, failure: armed.failure);
      return;
    }
    _failNext.remove(step);
    throw StorageException(armed.failure);
  }

  @override
  Future<bool> hasDomainData() async => (await kv.keys()).any((key) => !key.startsWith('meta:'));

  @override
  Future<bool> isReplaced() async {
    final bytes = await kv.get('meta:replaced');
    return bytes != null && decodeRecord('meta:replaced', bytes) == true;
  }

  @override
  Future<void> markReplaced() => kv.write([Put('meta:replaced', encodeRecord('meta:replaced', true))]);

  @override
  Future<Uint8List?> readSchema() async {
    _enter(LockStep.readSchema);
    return schema;
  }

  @override
  Future<Uint8List?> readSnapshot() async {
    _enter(LockStep.readSnapshot);
    return snapshot;
  }

  @override
  Future<Map<String, Uint8List>> captureSnapshot(List<String> keys) async => {
    for (final key in keys) key: (await kv.get(key))!,
  };

  @override
  Future<Map<String, Uint8List>> openSnapshot(Map<String, Uint8List> ciphertext) async => ciphertext;

  @override
  Future<void> restoreSnapshot(
    Map<String, Uint8List> ciphertext,
    List<String> addedKeys, {
    required Uint8List schema,
  }) => applyMigration([
    for (final entry in ciphertext.entries) Put(entry.key, entry.value),
    ...addedKeys.map(Del.new),
  ], schema: schema);

  @override
  Future<void> writeSnapshot(Uint8List bytes) async {
    _enter(LockStep.writeSnapshot);
    if (snapshotQuotaFull) throw const StorageException(StorageFailure.quota);
    writeLog.add(LockWrite(LockStep.writeSnapshot, kv.writeLog.length));
    _snapshot = Uint8List.fromList(bytes);
  }

  @override
  Future<void> deleteSnapshot() async {
    _enter(LockStep.deleteSnapshot);
    writeLog.add(LockWrite(LockStep.deleteSnapshot, kv.writeLog.length));
    _snapshot = null;
  }

  @override
  Future<void> applyMigration(List<KvOp> ops, {required Uint8List schema}) async {
    _enter(LockStep.applyMigration);
    final before = kv.writeLog.length;
    // The encrypted store applies its ops all or nothing, and the format number is set only after it did, so a
    // failure in either leaves both as they were.
    await kv.write(ops);
    _schema = Uint8List.fromList(schema);
    writeLog.add(LockWrite(LockStep.applyMigration, before));
  }
}
