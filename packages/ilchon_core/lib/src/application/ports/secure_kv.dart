import 'dart:typed_data';

/// The key whose stored bytes [SecureKv.write] compares against `expect`.
const String wtokenKey = 'mdk/wtoken';

/// Why a storage call failed.
enum StorageFailure {
  /// A stored value cannot be read: it failed authentication or has the wrong shape.
  damaged('storage-damaged'),

  /// The store cannot be reached.
  unavailable('storage-unavailable'),

  /// The browser refused to store more.
  quota('storage-quota'),

  /// The profile is locked.
  locked('locked'),

  /// Another page changed the stored token since this one read it; nothing was written.
  reloadRequired('reloadRequired');

  const StorageFailure(this.code);

  /// The code written to the support log.
  final String code;
}

/// The exception a [SecureKv] call throws.
final class StorageException implements Exception {
  /// An exception for [failure].
  const StorageException(this.failure);

  /// What went wrong.
  final StorageFailure failure;

  @override
  String toString() => 'StorageException(${failure.code})';
}

/// One step of an atomic [SecureKv.write].
sealed class KvOp {
  const KvOp();
}

/// Stores [value] under [key].
final class Put extends KvOp {
  /// A store of [value] under [key].
  const Put(this.key, this.value);

  /// The key written.
  final String key;

  /// The bytes stored.
  final Uint8List value;
}

/// Removes [key].
final class Del extends KvOp {
  /// A removal of [key].
  const Del(this.key);

  /// The key removed.
  final String key;
}

/// Removes every key that starts with [prefix].
final class DelPrefix extends KvOp {
  /// A removal of every key starting with [prefix].
  const DelPrefix(this.prefix);

  /// The start of the keys removed.
  final String prefix;
}

/// The encrypted key-value store behind every persistent value outside the screens.
///
/// Calls take effect in the order they are made: a read made after a write began sees that write even when
/// the write has not finished, so a write counted as failed after a time-out that lands late is still
/// overtaken by the writes made after it. Failures are [StorageException]s.
abstract interface class SecureKv {
  /// The bytes stored under [key], or null. Throws [StorageFailure.damaged] when they cannot be read.
  Future<Uint8List?> get(String key);

  /// Every key that starts with [prefix], in UTF-16 code unit order.
  Future<List<String>> keys({String prefix = ''});

  /// Applies [ops] in order, all or nothing.
  ///
  /// With [expect], the stored bytes under [wtokenKey] are compared with it, byte for byte and without
  /// decrypting, in the same transaction. When they differ, or the key is absent, nothing is written and the
  /// call throws [StorageFailure.reloadRequired]; it is not retried. Without [expect] there is no comparison.
  Future<void> write(List<KvOp> ops, {Uint8List? expect});
}
