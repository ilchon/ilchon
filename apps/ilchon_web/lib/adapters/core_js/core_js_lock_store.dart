import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'core_js_bindings.dart';
import 'core_js_secure_kv.dart';

/// [LockStore] adapter over the `core_js` meta calls: plain-text entries next to the lock record.
///
/// ```dart
/// final store = CoreJsLockStore(bindings);
/// final schema = await store.readSchema();
/// ```
final class CoreJsLockStore implements LockStore {
  const CoreJsLockStore(this._bindings);

  final CoreJsBindings _bindings;

  @override
  Future<bool> hasDomainData() async => _unwrap(await _bindings.metaHasData());

  @override
  Future<bool> isReplaced() async {
    final bytes = _unwrap(await _bindings.metaGet('replaced'));
    if (bytes == null || String.fromCharCodes(bytes).trim() == 'false') return false;
    return decodeRecord('meta:replaced', bytes) == true;
  }

  @override
  Future<void> markReplaced() async => _unwrap(await _bindings.metaMarkReplaced());

  @override
  Future<Uint8List?> readSchema() async {
    final pending = _bindings.metaGet('schema');
    return _unwrap(await pending);
  }

  @override
  Future<Uint8List?> readSnapshot() async {
    final pending = _bindings.metaGet('snapshot');
    return _unwrap(await pending);
  }

  @override
  Future<Map<String, Uint8List>> captureSnapshot(List<String> keys) async =>
      _snapshotEntries(_unwrap(await _bindings.metaCaptureSnapshot(keys)));

  @override
  Future<Map<String, Uint8List>> openSnapshot(Map<String, Uint8List> ciphertext) async =>
      _snapshotEntries(_unwrap(await _bindings.metaOpenSnapshot(_encodeSnapshotEntries(ciphertext))));

  @override
  Future<void> restoreSnapshot(
    Map<String, Uint8List> ciphertext,
    List<String> addedKeys, {
    required Uint8List schema,
  }) async => _unwrap(await _bindings.metaRestoreSnapshot(_encodeSnapshotEntries(ciphertext), addedKeys, schema));

  @override
  Future<void> writeSnapshot(Uint8List bytes) async {
    final pending = _bindings.metaPutSnapshot(bytes);
    _unwrap(await pending);
  }

  @override
  Future<void> deleteSnapshot() async {
    final pending = _bindings.metaDeleteSnapshot();
    _unwrap(await pending);
  }

  @override
  Future<void> applyMigration(List<KvOp> ops, {required Uint8List schema}) async {
    // Encode and invoke JS synchronously before awaiting so core_js queues calls in Dart call order.
    final pending = _bindings.metaMigrate(encodeKvOps(ops), schema);
    _unwrap(await pending);
  }
}

String _encodeSnapshotEntries(Map<String, Uint8List> entries) =>
    jsonEncode({for (final entry in entries.entries) entry.key: base64Url.encode(entry.value).replaceAll('=', '')});

Map<String, Uint8List> _snapshotEntries(String json) {
  try {
    final pairs = jsonDecode(json) as Map<String, Object?>;
    return {
      for (final entry in pairs.entries) entry.key: base64Url.decode(base64Url.normalize(entry.value! as String)),
    };
  } on Object {
    throw const StorageException(StorageFailure.damaged);
  }
}

T _unwrap<T>(CoreJsResult<T> result) => switch (result) {
  CoreJsOk(:final value) => value,
  CoreJsFailure(:final code) => throw StorageException(_mapFailure(code)),
};

StorageFailure _mapFailure(CoreJsErrorCode code) => switch (code) {
  CoreJsErrorCode.storageDamaged => StorageFailure.damaged,
  CoreJsErrorCode.storageQuota => StorageFailure.quota,
  CoreJsErrorCode.reloadRequired => StorageFailure.reloadRequired,
  _ => StorageFailure.unavailable,
};
