library;

import 'package:ilchon_core/ilchon_core.dart';

import '../settings/backup_file_port.dart';

/// Why the key could not be made and locked.
enum SetupFailure {
  /// No 12 words are held: the screens were reached out of order.
  noWords,

  /// The PIN is not one the app allows.
  weakPin,

  /// The 12 words could not be turned into a key.
  identity,

  /// A vault already exists, for example made in another tab.
  vaultExists,

  /// The vault could not be written.
  storage,
}

/// What looking for an earlier backup found.
enum BackupOutcome {
  /// A backup exists: earlier contacts come back after the PIN.
  found,

  /// The relays answered and hold no backup for these words.
  nothing,

  /// The relays could not be reached, so nothing is known.
  unreachable,

  /// The newest backup needs a newer version of the app.
  newer,

  /// The relays returned a backup that cannot be read.
  damaged,
}

/// Looks for a backup made with typed words. There is no real search yet; a flow built without one goes
/// straight to the PIN after the words are accepted.
abstract interface class BackupSearch {
  /// Looks for the backup of [words].
  Future<BackupOutcome> search(String words);
}

/// Holds the 12 words between the setup screens and, on the last screen, makes the key and locks it
/// with a PIN. The words live here only from the moment they are made or typed until the vault is
/// written or the person leaves the flow.
final class SetupFlow {
  SetupFlow({
    required this._entropy,
    required this._derivation,
    required this._lock,
    required this._clock,
    this.backupSearch,
  });

  /// Looks for an earlier backup after restore words are typed, when the build has one.
  final BackupSearch? backupSearch;

  final Entropy _entropy;
  final IdentityDerivation _derivation;
  final LockSession _lock;
  final Clock _clock;

  String? _words;
  bool _restored = false;

  /// Whether 12 words are held.
  bool get hasWords => _words != null;

  /// Whether the held words were typed in to restore a key, rather than made new.
  bool get restored => _restored;

  /// The new 12 words. The same words come back until [discard] or a successful [finish].
  List<String> draftNewWords() {
    _words ??= Mnemonic.fromEntropy(_entropy.bytes(16)).words.join(' ');
    return _words!.split(' ');
  }

  /// Keeps typed words that [validate] accepted.
  void adopt(String words) {
    assert(validate(words), 'adopt takes 12 words with a right checksum');
    _words = normalizeWords(words);
    _restored = true;
  }

  /// Whether [backupSearch] can verify user-selected encrypted backup files.
  bool get supportsBackupFile => backupSearch is BackupFileSearch;

  /// Looks for the backup of the held words. Without a search or words nothing is known: unreachable.
  Future<BackupOutcome> searchBackup() {
    final words = _words;
    final search = backupSearch;
    if (words == null || search == null) return Future.value(BackupOutcome.unreachable);
    return search.search(words);
  }

  /// Validates and decrypts [fileText] against the held words.
  Future<BackupOutcome> searchBackupFile(String fileText) {
    final words = _words;
    final search = backupSearch;
    if (words == null || search is! BackupFileSearch) return Future.value(BackupOutcome.unreachable);
    return (search as BackupFileSearch).searchBackupFile(words, fileText);
  }

  /// Forgets the held words.
  void discard() {
    _words = null;
    _restored = false;
  }

  /// Makes the key from the held words, writes it to a new vault protected by [pin] and opens it.
  /// The words are forgotten on success and kept on failure so that the person can try again.
  Future<Result<void, SetupFailure>> finish(String pin) async {
    final words = _words;
    if (words == null) return const Err(SetupFailure.noWords);
    if (pinProblem(pin) != null) return const Err(SetupFailure.weakPin);
    final key = await _derivation.pubkeyOf(words);
    final pubkey = switch (key) {
      Ok(:final value) => value,
      Err() => null,
    };
    if (pubkey == null) return const Err(SetupFailure.identity);
    final record = encodeRecord(StoredKey.idRecord.pattern, {
      'words': words,
      'createdAtS': _clock.now().epochMs ~/ 1000,
      'pubkey': pubkey,
    });
    final created = await _lock.create(pin, initial: [Put(StoredKey.idRecord.pattern, record)]);
    return switch (created) {
      Ok() => _forgetThenOk(),
      Err(:final error) => Err(switch (error) {
        LockFailure.weakPin => SetupFailure.weakPin,
        LockFailure.vaultExists || LockFailure.wrongState => SetupFailure.vaultExists,
        _ => SetupFailure.storage,
      }),
    };
  }

  Result<void, SetupFailure> _forgetThenOk() {
    discard();
    return const Ok(null);
  }
}
