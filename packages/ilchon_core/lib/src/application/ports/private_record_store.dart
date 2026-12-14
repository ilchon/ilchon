import 'dart:typed_data';

/// Closed failures from the dedicated list-store adapter.
enum RecordFailure {
  /// No server answered within the lookup deadline.
  network,

  /// An event could not be decrypted or had an invalid plaintext size.
  corrupt,

  /// The active profile or temporary handle is unavailable.
  notAllowed,

  /// The plaintext exceeds the fixed list-size limit.
  tooLarge,

  /// Publication time is stale or too far in the future.
  staleRecord,

  /// The adapter could not derive, seal or sign the list.
  cryptoFailed,
}

/// A list-store failure carrying no plaintext or platform error message.
final class RecordStoreException implements Exception {
  /// A failure from the closed list-store vocabulary.
  const RecordStoreException(this.failure);

  /// The failed operation's category.
  final RecordFailure failure;
}

/// An opaque temporary identity owned and disposed by the identity adapter.
abstract interface class RecordIdentity {
  /// Releases the adapter's temporary key material.
  Future<void> forget();
}

/// Derives a temporary identity solely for reading a recovery list.
abstract interface class RecordIdentityDerivation {
  /// The returned handle is never installed as the active identity.
  Future<RecordIdentity> deriveRecordIdentity(String words);
}

/// A verified, decrypted kind 30078 result from one list server.
final class RecordCopy {
  /// A server response; [body] and [createdAtS] are null if there is no event.
  const RecordCopy({required this.url, required this.answered, this.body, this.createdAtS});

  /// The dedicated list-server address that produced this response.
  final String url;

  /// Whether this server answered, including an answered empty list.
  final bool answered;

  /// Verified decrypted list bytes, or null when no event was found.
  final Uint8List? body;

  /// The verified event creation time in Unix seconds.
  final int? createdAtS;
}

/// The list-only boundary corresponding to fetchRecords, fetchRecordsFor and publishRecords.
/// Encryption, signatures, server selection and temporary key handles stay in the adapter.
abstract interface class PrivateRecordStore implements RecordIdentityDerivation {
  /// Verified copies for the currently unlocked profile, including unanswered servers.
  Future<List<RecordCopy>> fetchRecords();

  /// Reads the newest copy for a temporary identity without installing or publishing it.
  Future<Uint8List?> fetchRecordsFor(RecordIdentity handle);

  /// Publishes exactly 32768 plaintext bytes, sealed by the adapter's dedicated list key.
  Future<Set<String>> publishRecords(Uint8List payload, int createdAtS, Set<String> to);
}

/// Optional capability for sealing and opening user-held encrypted contact-list backup files.
abstract interface class BackupFileCodec {
  /// Encrypts and wraps a contact-list payload as an authenticated JSON backup string.
  Future<String> exportBackupFile(Uint8List payload, int createdAtS);

  /// Decrypts and authenticates a backup file under the currently unlocked profile's list key.
  Future<Uint8List> openBackupFile(String fileText);

  /// Decrypts and authenticates a backup file using a derived temporary recovery [identity].
  Future<Uint8List> openBackupFileFor(RecordIdentity identity, String fileText);
}
