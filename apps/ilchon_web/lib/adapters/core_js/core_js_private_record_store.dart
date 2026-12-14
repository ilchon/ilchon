import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'core_js_bindings.dart';

/// The list-only store; account keys, encryption and signatures stay in `core_js`.
final class CoreJsPrivateRecordStore implements PrivateRecordStore, BackupFileCodec {
  const CoreJsPrivateRecordStore(this._bindings);

  final CoreJsBindings _bindings;

  @override
  Future<RecordIdentity> deriveRecordIdentity(String words) async {
    final identity = _unwrap(await _bindings.deriveIdentity(words));
    return _RecordIdentity(this, identity.handle);
  }

  @override
  Future<List<RecordCopy>> fetchRecords() async {
    final json = _unwrap(await _bindings.fetchRecords());
    return _decode(() {
      final entries = jsonDecode(json) as List<Object?>;
      return [for (final entry in entries) _copy(entry as Map<String, Object?>)];
    });
  }

  @override
  Future<Uint8List?> fetchRecordsFor(RecordIdentity handle) async {
    if (handle is! _RecordIdentity || !identical(handle.owner, this) || handle.forgotten) {
      throw const RecordStoreException(RecordFailure.notAllowed);
    }
    final json = _unwrap(await _bindings.fetchRecordsFor(handle.handle));
    return _decode(() {
      final map = jsonDecode(json) as Map<String, Object?>;
      if (!map.containsKey('body')) throw const FormatException();
      return _body(map['body']);
    });
  }

  @override
  Future<Set<String>> publishRecords(Uint8List payload, int createdAtS, Set<String> to) async =>
      _unwrap(await _bindings.publishRecords(payload, createdAtS, to)).toSet();

  @override
  Future<String> exportBackupFile(Uint8List payload, int createdAtS) async =>
      _unwrap(await _bindings.exportBackupFile(payload, createdAtS));

  @override
  Future<Uint8List> openBackupFile(String fileText) async {
    final encoded = _unwrap(await _bindings.openBackupFile(fileText));
    return _decode(() => base64Url.decode(base64Url.normalize(encoded)));
  }

  @override
  Future<Uint8List> openBackupFileFor(RecordIdentity handle, String fileText) async {
    if (handle is! _RecordIdentity || !identical(handle.owner, this) || handle.forgotten) {
      throw const RecordStoreException(RecordFailure.notAllowed);
    }
    final encoded = _unwrap(await _bindings.openBackupFileFor(handle.handle, fileText));
    return _decode(() => base64Url.decode(base64Url.normalize(encoded)));
  }
}

final class _RecordIdentity implements RecordIdentity {
  _RecordIdentity(this.owner, this.handle);

  final CoreJsPrivateRecordStore owner;
  final String handle;
  Future<void>? _forget;

  bool get forgotten => _forget != null;

  @override
  Future<void> forget() => _forget ??= _forgetOnce();

  Future<void> _forgetOnce() async => _unwrap(await owner._bindings.forgetIdentity(handle));
}

RecordCopy _copy(Map<String, Object?> map) {
  if (!map.containsKey('body') || !map.containsKey('created_at')) throw const FormatException();
  final answered = map['answered']! as bool;
  final body = _body(map['body']);
  final createdAt = map['created_at'] as int?;
  if ((body == null) != (createdAt == null) || (!answered && body != null)) throw const FormatException();
  return RecordCopy(url: map['url']! as String, answered: answered, body: body, createdAtS: createdAt);
}

Uint8List? _body(Object? value) => value == null ? null : base64Url.decode(base64Url.normalize(value as String));

T _decode<T>(T Function() read) {
  try {
    return read();
  } catch (_) {
    throw const RecordStoreException(RecordFailure.cryptoFailed);
  }
}

T _unwrap<T>(CoreJsResult<T> result) => switch (result) {
  CoreJsOk(:final value) => value,
  CoreJsFailure(:final code) => throw RecordStoreException(switch (code) {
    CoreJsErrorCode.badInput || CoreJsErrorCode.notAllowed => RecordFailure.notAllowed,
    CoreJsErrorCode.network => RecordFailure.network,
    CoreJsErrorCode.corrupt => RecordFailure.corrupt,
    CoreJsErrorCode.recordTooLarge => RecordFailure.tooLarge,
    CoreJsErrorCode.staleRecord => RecordFailure.staleRecord,
    _ => RecordFailure.cryptoFailed,
  }),
};
