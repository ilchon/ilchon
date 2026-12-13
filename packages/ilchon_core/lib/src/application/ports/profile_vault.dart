import '../../domain/shared/instant.dart';
import 'secure_kv.dart';

/// Why a vault call failed.
enum VaultFailure {
  /// The PIN is not allowed as a new PIN.
  weakPin('weak-pin'),

  /// The PIN does not open the vault. The try was counted.
  wrongPin('wrong-pin'),

  /// Too many wrong PINs in a row: this try was refused, not counted, and no key was derived.
  pinWait('pin-wait'),

  /// A vault is already there.
  identityExists('identity-exists'),

  /// Another device or a recovery replaced this profile's stored data.
  replaced('replaced'),

  /// The call is not allowed for this vault.
  notAllowed('not-allowed'),

  /// The stored vault cannot be read.
  corrupt('corrupt'),

  /// A stored value failed authentication.
  storageDamaged('storage-damaged'),

  /// The stored data has another format.
  storageFormat('storage-format'),

  /// The browser refused to store more.
  storageQuota('storage-quota'),

  /// The store cannot be reached.
  storageUnavailable('storage-unavailable'),

  /// The vault could not be deleted.
  resetFailed('reset-failed');

  const VaultFailure(this.code);

  /// The code written to the support log.
  final String code;
}

/// The exception a [ProfileVault] call throws.
final class VaultException implements Exception {
  /// An exception for [failure].
  const VaultException(this.failure);

  /// What went wrong.
  final VaultFailure failure;

  @override
  String toString() => 'VaultException(${failure.code})';
}

/// What is stored about an existing PIN vault. No PIN and no key is in it.
final class VaultStatus {
  /// A PIN vault that accepts tries from [waitUntil], or now when null.
  const VaultStatus({this.waitUntil});

  /// The first moment the next PIN try is taken, or null when it is taken now.
  final Instant? waitUntil;
}

/// An open vault: its encrypted store, for as long as it is not closed.
abstract interface class VaultSession {
  /// The encrypted store of this session. After [close] every call throws [StorageFailure.locked].
  SecureKv get kv;

  /// Drops this handle. The vault stays on disk and opens again with the PIN.
  void close();
}

/// The PIN vault that protects the encrypted store. Failures are [VaultException]s.
///
/// The vault counts wrong PINs and refuses tries during the wait itself; the PIN and the key never
/// leave it.
abstract interface class ProfileVault {
  /// The vault's status, or null when there is no vault. Throws [VaultFailure.replaced] through [VaultException].
  Future<VaultStatus?> status();

  /// Creates the vault protected by [pin] and applies [initial] to its store in the same step.
  Future<VaultSession> create(String pin, {required List<KvOp> initial});

  /// Opens the vault with [pin].
  Future<VaultSession> unlock(String pin);

  /// Deletes the vault and everything stored behind it. Also valid while locked.
  Future<void> wipe();
}
