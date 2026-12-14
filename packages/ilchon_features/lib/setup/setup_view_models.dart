library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';

import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import 'setup_flow.dart';

/// Hands one navigation event to the router. Screens only say what the person wants.
typedef NavDispatch = void Function(NavEvent event);

/// Puts text on the clipboard and says whether it worked.
typedef CopyText = Future<bool> Function(String text);

/// The first screen: make a new key or restore one.
final class StartViewModel extends ChangeNotifier {
  /// Arriving here starts the flow over, so held words from an earlier try are dropped.
  StartViewModel({required SetupFlow flow, required this._dispatch}) {
    flow.discard();
  }

  final NavDispatch _dispatch;

  void chooseNew() => _dispatch(const TapOpen(LayerKind.setupWords));

  void chooseRestore() => _dispatch(const TapOpen(LayerKind.setupRestore));
}

/// What happened to the last tap on the copy button.
enum CopyOutcome { copied, failed }

/// The screen that shows the new 12 words.
final class SetupWordsViewModel extends ChangeNotifier {
  SetupWordsViewModel({required this._flow, required this._dispatch, required this._copy})
    : words = List.unmodifiable(_flow.draftNewWords());

  final SetupFlow _flow;
  final NavDispatch _dispatch;
  final CopyText _copy;

  /// The 12 words, in order.
  final List<String> words;

  bool _acknowledged = false;
  bool _checkRequired = false;
  CopyOutcome? _copyOutcome;

  /// Whether the person ticked that the words are written down.
  bool get acknowledged => _acknowledged;

  /// Whether the red line asking for the tick is shown.
  bool get checkRequired => _checkRequired;

  /// The result of the last copy, until it is read with [takeCopyOutcome].
  CopyOutcome? get copyOutcome => _copyOutcome;

  void setAcknowledged(bool value) {
    _acknowledged = value;
    if (value) _checkRequired = false;
    notifyListeners();
  }

  /// Reads and clears the last copy result so that a toast is shown once.
  CopyOutcome? takeCopyOutcome() {
    final outcome = _copyOutcome;
    _copyOutcome = null;
    return outcome;
  }

  Future<void> copy() async {
    final ok = await _copy(words.join(' '));
    _copyOutcome = ok ? CopyOutcome.copied : CopyOutcome.failed;
    notifyListeners();
  }

  /// Goes on to the lock screen, or asks for the tick first.
  void next() {
    if (!_acknowledged) {
      _checkRequired = true;
      notifyListeners();
      return;
    }
    _dispatch(const TapOpen(LayerKind.setupLock));
  }

  /// Leaves the screen and forgets the words.
  void back() {
    _flow.discard();
    _dispatch(const Close(LayerKind.setupWords));
  }
}

/// What is wrong with the words typed so far.
sealed class RestoreProblem {
  const RestoreProblem();
}

/// Fewer or more than 12 words.
final class WrongCount extends RestoreProblem {
  const WrongCount(this.count);
  final int count;
}

/// These words (1-based places) are not in the word list.
final class UnknownWords extends RestoreProblem {
  const UnknownWords(this.places);
  final List<int> places;
}

/// 12 listed words that do not belong together.
final class BadChecksum extends RestoreProblem {
  const BadChecksum();
}

/// Where the backup search of the restore screen stands.
sealed class BackupSearchState {
  const BackupSearchState();
}

/// Looking for the backup.
final class BackupSearching extends BackupSearchState {
  const BackupSearching();
}

/// The search ended with [outcome].
final class BackupSearched extends BackupSearchState {
  const BackupSearched(this.outcome);
  final BackupOutcome outcome;
}

/// The screen that takes 12 words typed or pasted by the person.
///
/// The typed text is not kept here: the view hands it over on each change and on submit, and clears
/// its field after submit.
final class SetupRestoreViewModel extends ChangeNotifier {
  SetupRestoreViewModel({required this._flow, required this._dispatch});

  final SetupFlow _flow;
  final NavDispatch _dispatch;

  int _count = 0;
  RestoreProblem? _problem;
  BackupSearchState? _backup;
  bool _leaving = false;
  int _searchEpoch = 0;

  /// The backup search after the words were accepted, or null while no search runs or the build has none.
  BackupSearchState? get backup => _backup;

  /// Whether user-selected encrypted backup files can be verified in setup.
  bool get supportsBackupFile => _flow.supportsBackupFile;

  /// How many words are in the field now.
  int get count => _count;

  /// What blocks going on, shown after a submit or once words are unlisted.
  RestoreProblem? get problem => _problem;

  /// Called on every edit: counts the words and marks unlisted ones, without judging the checksum.
  void edited(String text) {
    final found = wordProblems(text);
    _count = found.count;
    _problem = found.unknown.isEmpty ? null : UnknownWords(found.unknown);
    notifyListeners();
  }

  /// Checks [text] and, when it is 12 listed words with a right checksum, goes on to the lock screen,
  /// or, when the build can look for a backup, first looks for it.
  /// Returns whether the words were accepted, so the view can clear its field.
  bool submit(String text) {
    final found = wordProblems(text);
    _count = found.count;
    if (found.unknown.isNotEmpty) {
      _problem = UnknownWords(found.unknown);
    } else if (found.count != 12) {
      _problem = WrongCount(found.count);
    } else if (!checksumOk(text)) {
      _problem = const BadChecksum();
    } else {
      _problem = null;
      _flow.adopt(text);
      if (_flow.backupSearch == null) {
        notifyListeners();
        _dispatch(const TapOpen(LayerKind.setupLock));
      } else {
        unawaited(searchBackup());
      }
      return true;
    }
    notifyListeners();
    return false;
  }

  /// Looks for the backup of the accepted words and shows how that went.
  Future<void> searchBackup() => _runSearch(() => _flow.searchBackup());

  /// Verifies and decrypts a user-selected backup file for the accepted words.
  Future<void> searchBackupFile(String fileText) => _runSearch(() => _flow.searchBackupFile(fileText));

  Future<void> _runSearch(Future<BackupOutcome> Function() search) async {
    final epoch = ++_searchEpoch;
    _backup = const BackupSearching();
    notifyListeners();
    final outcome = await search();
    if (_leaving || epoch != _searchEpoch) return;
    _backup = BackupSearched(outcome);
    notifyListeners();
  }

  /// Goes on to the PIN, with the backup found, missing or not checked.
  void continueToLock() {
    if (_backup case BackupSearched(outcome: BackupOutcome.newer || BackupOutcome.damaged)) return;
    _dispatch(const TapOpen(LayerKind.setupLock));
  }

  @override
  void dispose() {
    _leaving = true;
    super.dispose();
  }

  /// Leaves the screen.
  void back() {
    _leaving = true;
    _flow.discard();
    _dispatch(const Close(LayerKind.setupRestore));
  }
}

/// What is wrong with the PIN typed on the lock screen.
enum SetupLockProblem { mismatch, weakPin, vaultExists, generic }

/// The screen that sets the PIN and writes the vault.
final class SetupLockViewModel extends ChangeNotifier {
  SetupLockViewModel({required this._flow, required this._dispatch});

  final SetupFlow _flow;
  final NavDispatch _dispatch;

  bool _busy = false;
  SetupLockProblem? _problem;

  /// Whether the vault is being written.
  bool get busy => _busy;

  SetupLockProblem? get problem => _problem;

  /// Whether the words being locked were typed in to restore a key.
  bool get restoring => _flow.restored;

  /// Checks the two PINs, writes the vault and, when that works, tells the router that setup is done.
  /// Returns whether it worked. The PINs are used for this call only and are not kept.
  Future<bool> submit(String pin, String confirm) async {
    if (_busy) return false;
    if (pin != confirm) return _fail(SetupLockProblem.mismatch);
    if (pinProblem(pin) != null) return _fail(SetupLockProblem.weakPin);
    _busy = true;
    _problem = null;
    notifyListeners();
    final result = await _flow.finish(pin);
    _busy = false;
    switch (result) {
      case Ok():
        notifyListeners();
        _dispatch(const SetupDone());
        return true;
      case Err(:final error):
        return _fail(switch (error) {
          SetupFailure.weakPin => SetupLockProblem.weakPin,
          SetupFailure.vaultExists => SetupLockProblem.vaultExists,
          _ => SetupLockProblem.generic,
        });
    }
  }

  bool _fail(SetupLockProblem problem) {
    _problem = problem;
    notifyListeners();
    return false;
  }

  /// Leaves the screen and forgets the words.
  void back() {
    _flow.discard();
    _dispatch(const Close(LayerKind.setupLock));
  }
}
