import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/shell/install/storage_persistence.dart';

import 'mdk_support_log.dart';

/// Creates the transport for an identity with access to its current authenticated session.
typedef DeployNetworkFactory = FutureOr<MessagingNetwork> Function(PeerId peer, VaultSession? Function() session);

/// Connects the shell's PIN screens to the core that owns the authenticated vault session.
final class DeployProfile implements ProfileVault, BackupSearch, BackupFileSearch {
  DeployProfile({
    required ProfileVault vault,
    required Clock clock,
    required Entropy entropy,
    required IdentityDerivation derivation,
    required DeployNetworkFactory networkForIdentity,
    required PrivateRecordStore Function(PeerId?) recordStoreFor,
    required this._lockHeld,
    ProfileStorageFormat? storageFormat,
    StoragePersistence? storagePersistence,
    MdkSupportLog? supportLog,
  }) : _vault = _SessionVault(vault) {
    final deployed = _DeployCore(
      vault: _vault,
      portsForIdentity: (peer) async =>
          (network: await networkForIdentity(peer, () => _vault.current), records: recordStoreFor(peer)),
      recoveryRecords: recordStoreFor(null),
      clock: clock,
      entropy: entropy,
      identityDerivation: derivation,
      storageFormat: storageFormat,
      supportDiagnostics: supportLog,
    );
    core = deployed;
    if (storagePersistence != null) {
      _persistence = StoragePersistenceRequest(storagePersistence, (result) => deployed.persistence = result);
    }
  }

  final _SessionVault _vault;
  StoragePersistenceRequest? _persistence;
  final bool Function() _lockHeld;
  late final RealCore core;

  @override
  Future<VaultStatus?> status() => _vault.status();

  @override
  Future<BackupOutcome> search(String words) async {
    if (!_lockHeld()) return BackupOutcome.unreachable;
    try {
      return _outcome(await core.checkMnemonic(words));
    } on RecordStoreException {
      return BackupOutcome.unreachable;
    }
  }

  @override
  Future<BackupOutcome> searchBackupFile(String words, String fileText) async {
    if (!_lockHeld()) return BackupOutcome.unreachable;
    try {
      return _outcome(await core.checkMnemonicBackupFile(words, fileText));
    } on RecordStoreException {
      return BackupOutcome.unreachable;
    }
  }

  static BackupOutcome _outcome(Result<({bool found}), CoreFailure> result) => switch (result) {
    Ok(value: (found: true)) => BackupOutcome.found,
    Ok() => BackupOutcome.nothing,
    Err(error: CoreFailure.newerVersion) => BackupOutcome.newer,
    Err(error: CoreFailure.corrupt) => BackupOutcome.damaged,
    Err() => BackupOutcome.unreachable,
  };

  @override
  Future<VaultSession> create(String pin, {required List<KvOp> initial}) async {
    _requireLock();
    final key = StoredKey.idRecord.pattern;
    final words = switch (initial) {
      [Put(key: final storedKey, :final value)] when storedKey == key => switch (decodeRecord(key, value)) {
        {'words': final String words} => words,
        _ => throw const VaultException(VaultFailure.corrupt),
      },
      _ => throw const VaultException(VaultFailure.notAllowed),
    };
    final restored = await core.restoreIdentity(words, pin: pin);
    final installed = switch (restored) {
      Err(error: CoreFailure.notAllowed) => await core.createIdentityFromWords(words, pin: pin),
      _ => restored,
    };
    if (installed is Err) throw const VaultException(VaultFailure.storageUnavailable);
    final session = _opened();
    unawaited(_persistence?.afterProfileCreated());
    return session;
  }

  @override
  Future<VaultSession> unlock(String pin) async {
    _requireLock();
    switch (await core.unlock(pin: pin)) {
      case Ok():
        return _opened();
      case Err(:final error):
        throw VaultException(switch (error) {
          IlchonFailure.wrongPin => VaultFailure.wrongPin,
          IlchonFailure.pinWait => VaultFailure.pinWait,
          _ => VaultFailure.storageUnavailable,
        });
    }
  }

  VaultSession _opened() {
    if (core.boot.current != CoreBoot.ready) throw const VaultException(VaultFailure.storageUnavailable);
    return _ShellSession(_vault, core);
  }

  @override
  Future<void> wipe() async {
    _requireLock();
    if (await core.resetAll() is Err) throw const VaultException(VaultFailure.resetFailed);
  }

  void _requireLock() {
    if (!_lockHeld()) throw const VaultException(VaultFailure.notAllowed);
  }
}

final class _DeployCore extends RealCore implements ContactRenaming, ContactDeleting {
  _DeployCore({
    required super.vault,
    required super.portsForIdentity,
    required super.recoveryRecords,
    required super.clock,
    required super.entropy,
    required super.identityDerivation,
    super.storageFormat,
    required this._supportDiagnostics,
  }) : super.withIdentityPorts();

  final MdkSupportLog? _supportDiagnostics;
  PersistenceResult? persistence;

  @override
  Future<String> supportLog() async {
    final log = await super.supportLog();
    final result = persistence;
    final persistenceLine = result == null ? '' : 'persist=${result.name}\n';
    return '$log$persistenceLine${_supportDiagnostics?.render() ?? ''}';
  }

  @override
  Future<bool> rename(PeerId peer, String name) async => await renameContact(peer, name) is Ok<void, IlchonFailure>;

  @override
  Future<bool> remove(PeerId peer) async => await deleteContact(peer) is Ok<void, IlchonFailure>;
}

final class _SessionVault implements ProfileVault {
  _SessionVault(this._inner);

  final ProfileVault _inner;
  VaultSession? current;

  @override
  Future<VaultStatus?> status() => _inner.status();

  @override
  Future<VaultSession> create(String pin, {required List<KvOp> initial}) async =>
      _track(await _inner.create(pin, initial: initial));

  @override
  Future<VaultSession> unlock(String pin) async => _track(await _inner.unlock(pin));

  VaultSession _track(VaultSession session) => current = _TrackedSession(session, this);

  @override
  Future<void> wipe() async {
    await _inner.wipe();
    current = null;
  }
}

final class _TrackedSession implements VaultSession {
  _TrackedSession(this._inner, this._vault);

  final VaultSession _inner;
  final _SessionVault _vault;

  @override
  SecureKv get kv => _inner.kv;

  @override
  void close() {
    if (identical(_vault.current, this)) _vault.current = null;
    _inner.close();
  }
}

final class _ShellSession implements VaultSession {
  _ShellSession(this._vault, this._core);

  final _SessionVault _vault;
  final RealCore _core;
  bool _closed = false;

  @override
  SecureKv get kv {
    final current = _vault.current;
    if (_closed || current == null) throw const StorageException(StorageFailure.locked);
    return current.kv;
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    final current = _vault.current;
    if (current == null) return;
    current.close();
    if (_core.boot.current != CoreBoot.locked) unawaited(_core.lock());
  }
}
