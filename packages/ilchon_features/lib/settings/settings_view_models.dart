library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:ilchon_core/ilchon_core.dart';

import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart';

/// Puts [text] on the system clipboard and says whether it worked.
Future<bool> copyToClipboard(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } on PlatformException {
    return false;
  }
}

/// The settings tab: what it shows comes from the core, what the person taps goes to the router.
final class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({required this.core, required this._dispatch, required this._copy, this.lock});

  final IlchonCore core;
  final NavDispatch _dispatch;
  final CopyText _copy;

  /// Null when the app has no lock to close.
  final LockSession? lock;

  bool get canLock => lock != null;

  void openWords() => _dispatch(const TapOpen(LayerKind.wordsSheet));

  void askReset() => _dispatch(const TapOpen(LayerKind.confirmDialog));

  void lockNow() => lock?.lock();

  /// Saves how long the app may stay out of sight before it locks again; false when saving failed.
  Future<bool> setRelockDelay(RelockDelay delay) async => await core.setRelockDelay(delay) is Ok;

  Future<CopyOutcome> copyNpub(String npub) async => await _copy(npub) ? CopyOutcome.copied : CopyOutcome.failed;

  Future<CopyOutcome> copySupportLog() async =>
      await _copy(await core.supportLog()) ? CopyOutcome.copied : CopyOutcome.failed;
}

/// What is wrong with the PIN typed to see the words.
enum WordsProblem { wrongPin, pinWait, generic }

/// The sheet that shows my 12 words after the PIN. The words live in the core only while the view
/// is open; leaving the sheet closes the view.
final class WordsViewModel extends ChangeNotifier {
  WordsViewModel({required this.core, required this._dispatch});

  final IlchonCore core;
  final NavDispatch _dispatch;

  bool _busy = false;
  bool _disposed = false;
  WordsProblem? _problem;

  bool get busy => _busy;

  WordsProblem? get problem => _problem;

  /// Checks [pin] and opens the words view. The PIN is used for this call only.
  Future<void> submit(String pin) async {
    if (_busy) return;
    _busy = true;
    _problem = null;
    notifyListeners();
    final result = await core.openSecretView(pin: pin);
    _busy = false;
    if (result case Err(:final error)) {
      _problem = switch (error) {
        IlchonFailure.wrongPin => WordsProblem.wrongPin,
        IlchonFailure.pinWait => WordsProblem.pinWait,
        _ => WordsProblem.generic,
      };
    }
    notifyListeners();
  }

  /// Leaves the sheet; the words view closes with it.
  void close() => _dispatch(const Close(LayerKind.wordsSheet));

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(core.closeSecretView());
    super.dispose();
  }
}

/// The dialog that asks before the device is wiped.
final class ResetViewModel extends ChangeNotifier {
  ResetViewModel({required this.core, required this._dispatch});

  final IlchonCore core;
  final NavDispatch _dispatch;

  bool _busy = false;
  bool _failed = false;
  bool _disposed = false;

  bool get busy => _busy;

  /// The last try did not finish.
  bool get failed => _failed;

  Future<void> confirm() async {
    if (_busy) return;
    _busy = true;
    _failed = false;
    notifyListeners();
    final result = await core.resetAll();
    _busy = false;
    if (result is Err) {
      _failed = true;
      notifyListeners();
      return;
    }
    notifyListeners();
    _dispatch(const Close(LayerKind.confirmDialog));
  }

  void cancel() => _dispatch(const Close(LayerKind.confirmDialog));

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
