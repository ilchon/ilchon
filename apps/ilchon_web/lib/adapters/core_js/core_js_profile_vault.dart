import 'dart:async';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'core_js_bindings.dart';
import 'core_js_lock_store.dart';
import 'core_js_secure_kv.dart';

/// [ProfileVault] adapter over the `core_js` vault calls, for PIN vaults.
///
/// ```dart
/// final vault = CoreJsProfileVault(bindings);
/// final session = await vault.create('482915', initial: ops);
/// ```
final class CoreJsProfileVault implements ProfileVault {
  const CoreJsProfileVault(this._bindings, {this.schema = domainSchema});

  final CoreJsBindings _bindings;
  final int schema;

  @override
  Future<VaultStatus?> status() async {
    try {
      if (await CoreJsLockStore(_bindings).isReplaced()) throw const VaultException(VaultFailure.replaced);
    } on StorageException catch (error) {
      throw VaultException(switch (error.failure) {
        StorageFailure.damaged => VaultFailure.storageDamaged,
        _ => VaultFailure.storageUnavailable,
      });
    }
    final status = _unwrap(await _bindings.vaultStatus());
    if (status == null) return null;
    final until = status.waitUntilMs;
    return VaultStatus(waitUntil: until > 0 ? Instant(until) : null);
  }

  @override
  Future<VaultSession> create(String pin, {required List<KvOp> initial}) async {
    // Encode and invoke JS synchronously before awaiting so core_js queues calls in Dart call order.
    final pending = _bindings.vaultCreateWithPin(
      pin,
      encodeKvOps(initial),
      schema: encodeRecord('meta:schema', schema),
    );
    return _session(_unwrap(await pending));
  }

  @override
  Future<VaultSession> unlock(String pin) async {
    final pending = _bindings.vaultUnlockWithPin(pin);
    return _session(_unwrap(await pending));
  }

  @override
  Future<void> wipe() async {
    final pending = _bindings.vaultWipe();
    _unwrap(await pending);
  }

  VaultSession _session(String handle) => _CoreJsVaultSession(_bindings, handle);
}

final class _CoreJsVaultSession implements VaultSession {
  _CoreJsVaultSession(this._bindings, this._handle) : kv = _ClosableKv(CoreJsSecureKv(_bindings, _handle));

  final CoreJsBindings _bindings;
  final String _handle;

  @override
  final SecureKv kv;

  /// Closes `core_js`'s session once. Calls already made keep their order; the result is not awaited because
  /// the key is dropped inside the call and a repeat close is a no-op here.
  @override
  void close() {
    final closable = kv as _ClosableKv;
    if (closable.closed) return;
    closable.closed = true;
    unawaited(_bindings.vaultLock(_handle));
  }
}

final class _ClosableKv implements SecureKv {
  _ClosableKv(this._inner);

  final SecureKv _inner;
  bool closed = false;

  void _check() {
    if (closed) throw const StorageException(StorageFailure.locked);
  }

  @override
  Future<Uint8List?> get(String key) {
    _check();
    return _inner.get(key);
  }

  @override
  Future<List<String>> keys({String prefix = ''}) {
    _check();
    return _inner.keys(prefix: prefix);
  }

  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) {
    _check();
    return _inner.write(ops, expect: expect);
  }
}

T _unwrap<T>(CoreJsResult<T> result) => switch (result) {
  CoreJsOk(:final value) => value,
  CoreJsFailure(:final code) => throw VaultException(_failure(code)),
};

VaultFailure _failure(CoreJsErrorCode code) => switch (code) {
  CoreJsErrorCode.weakPin => VaultFailure.weakPin,
  CoreJsErrorCode.wrongPin => VaultFailure.wrongPin,
  CoreJsErrorCode.pinWait => VaultFailure.pinWait,
  CoreJsErrorCode.identityExists => VaultFailure.identityExists,
  CoreJsErrorCode.corrupt => VaultFailure.corrupt,
  CoreJsErrorCode.storageDamaged => VaultFailure.storageDamaged,
  CoreJsErrorCode.storageFormat => VaultFailure.storageFormat,
  CoreJsErrorCode.storageQuota => VaultFailure.storageQuota,
  CoreJsErrorCode.resetFailed => VaultFailure.resetFailed,
  CoreJsErrorCode.notAllowed => VaultFailure.notAllowed,
  _ => VaultFailure.storageUnavailable,
};
