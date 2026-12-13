import 'dart:typed_data';

import '../ports/secure_kv.dart';

/// The plain-text store next to the lock record, outside [SecureKv].
///
/// It holds `meta:schema` and `meta:snapshot`. It is read before unlocking, so the format of the stored data
/// can be judged while the encrypted store is still closed. Values are the bytes of the matching record (see
/// `encodeRecord`); this store does not read them, so a damaged value is found by the caller.
///
/// Failures are [StorageException]s.
abstract interface class LockStore {
  /// Whether encrypted data exists, without returning any record names or values.
  Future<bool> hasDomainData();

  /// Whether the locked profile was replaced on another device.
  Future<bool> isReplaced();

  /// Marks this profile as replaced before closing the current session.
  Future<void> markReplaced();

  /// The bytes of `meta:schema`, or null when there are none.
  Future<Uint8List?> readSchema();

  /// The bytes of `meta:snapshot`, or null when there are none.
  Future<Uint8List?> readSnapshot();

  /// Copies ciphertext indexed by sealed entry names, as it is stored on disk.
  Future<Map<String, Uint8List>> captureSnapshot(List<String> keys);

  /// Authenticates and opens ciphertext in the snapshot with the unlocked session.
  Future<Map<String, Uint8List>> openSnapshot(Map<String, Uint8List> ciphertext);

  /// Restores the old ciphertext and format and removes keys added by the move, in one transaction.
  Future<void> restoreSnapshot(Map<String, Uint8List> ciphertext, List<String> addedKeys, {required Uint8List schema});

  /// Stores [bytes] as `meta:snapshot`, all or nothing. Throws [StorageFailure.quota] when there is no room,
  /// leaving the old snapshot, if any, in place.
  Future<void> writeSnapshot(Uint8List bytes);

  /// Removes `meta:snapshot`.
  Future<void> deleteSnapshot();

  /// Applies [ops] to the encrypted store and sets `meta:schema` to [schema], as one transaction across both
  /// stores: either both change or neither does. Without this, a stop between the two writes would leave new
  /// values under the old format number.
  Future<void> applyMigration(List<KvOp> ops, {required Uint8List schema});
}
