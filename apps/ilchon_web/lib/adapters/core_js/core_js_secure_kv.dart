import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'core_js_bindings.dart';

/// [SecureKv] adapter backed by `core_js` storage entry points for one unlocked [table].
final class CoreJsSecureKv implements SecureKv {
  const CoreJsSecureKv(this._bindings, this._table);

  final CoreJsBindings _bindings;
  final String _table;

  @override
  Future<Uint8List?> get(String key) async {
    // Invoke the JS entry point synchronously before awaiting so core_js queues calls in Dart call order.
    final pending = _bindings.kvGet(_table, key);
    return _unwrap(await pending);
  }

  @override
  Future<List<String>> keys({String prefix = ''}) async {
    // Invoke the JS entry point synchronously before awaiting so core_js queues calls in Dart call order.
    final pending = _bindings.kvKeys(_table, prefix);
    return _unwrap(await pending);
  }

  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) async {
    final batchJson = _encodeBatch(ops, expect: expect);
    // Encode and invoke JS synchronously before awaiting so core_js queues calls in Dart call order.
    final pending = _bindings.kvWrite(_table, batchJson);
    _unwrap(await pending);
  }
}

/// The JSON array `core_js` takes as ops: the `ops` of a batch, and the initial values of a new vault.
String encodeKvOps(List<KvOp> ops) => jsonEncode(_opsJson(ops));

List<Map<String, Object?>> _opsJson(List<KvOp> ops) => [
  for (final op in ops)
    switch (op) {
      Put(:final key, :final value) => <String, Object?>{'op': 'put', 'key': key, 'value': _base64UrlNoPad(value)},
      Del(:final key) => <String, Object?>{'op': 'del', 'key': key},
      DelPrefix(:final prefix) => <String, Object?>{'op': 'delPrefix', 'prefix': prefix},
    },
];

String _encodeBatch(List<KvOp> ops, {Uint8List? expect}) =>
    jsonEncode(<String, Object?>{'ops': _opsJson(ops), 'expect': expect == null ? null : _base64UrlNoPad(expect)});

String _base64UrlNoPad(Uint8List bytes) => base64Url.encode(bytes).replaceAll('=', '');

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
