import '../setup/setup_flow.dart';

/// Platform boundary for saving and reading user-held encrypted contact-list backup files.
abstract interface class BackupFileTransfer {
  /// Downloads or saves [contents] under [filename], returning true if handoff succeeded.
  Future<bool> saveTextFile(String filename, String contents);

  /// Prompts the user to select a JSON backup file and returns its UTF-8 text, or null if cancelled.
  Future<String?> pickTextFile();
}

/// Optional setup-time recovery check against a user-supplied encrypted backup file.
abstract interface class BackupFileSearch {
  /// Validates and decrypts [fileText] against [words] without installing a profile vault.
  Future<BackupOutcome> searchBackupFile(String words, String fileText);
}
