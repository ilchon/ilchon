library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';

/// What the unlock screen tells the person after a try.
enum UnlockProblem { wrongPin, generic, resetFailed }

/// The cover shown while the vault is closed.
///
/// The PIN is an argument of [submit] only. While a wait after wrong PINs runs, [waitLeft] counts
/// down once a second and [submit] does nothing.
final class UnlockViewModel extends ChangeNotifier {
  UnlockViewModel({required LockSession session, required this._clock}) : _session = session {
    _changes = session.changes.listen((_) => _refresh());
    _refresh(notify: false);
  }

  final LockSession _session;
  final Clock _clock;
  late final StreamSubscription<LockState> _changes;
  Cancelable? _tick;

  Duration? _waitLeft;
  UnlockProblem? _problem;
  bool _busy = false;

  /// Time until the next try is allowed, or null when a try may be made.
  Duration? get waitLeft => _waitLeft;

  UnlockProblem? get problem => _problem;

  /// Whether a try is being checked.
  bool get busy => _busy;

  /// Whether the field and button are blocked.
  bool get blocked => _busy || _waitLeft != null;

  /// Checks [pin]. Does nothing while blocked. Returns whether the vault opened.
  Future<bool> submit(String pin) async {
    if (blocked) return false;
    _busy = true;
    _problem = null;
    notifyListeners();
    final result = await _session.unlock(pin);
    _busy = false;
    switch (result) {
      case Ok():
        notifyListeners();
        return true;
      case Err(:final error):
        _problem = switch (error) {
          LockFailure.wrongPin || LockFailure.pinWait => UnlockProblem.wrongPin,
          _ => UnlockProblem.generic,
        };
        _refresh();
        return false;
    }
  }

  /// Deletes the vault on this device, after the person confirmed in the view.
  Future<bool> reset() async {
    if (_busy) return false;
    _busy = true;
    notifyListeners();
    final result = await _session.wipe();
    _busy = false;
    if (result is Err) {
      _problem = UnlockProblem.resetFailed;
      notifyListeners();
      return false;
    }
    notifyListeners();
    return true;
  }

  void _refresh({bool notify = true}) {
    _tick?.cancel();
    _tick = null;
    final state = _session.state;
    final until = state is Locked ? state.waitUntil : null;
    final left = until == null ? 0 : until.epochMs - _clock.now().epochMs;
    if (left > 0) {
      _waitLeft = Duration(microseconds: left * Duration.microsecondsPerMillisecond);
      _tick = _clock.after(
        Duration(microseconds: (left < 1000 ? left : 1000) * Duration.microsecondsPerMillisecond),
        _refresh,
      );
    } else {
      _waitLeft = null;
    }
    if (notify) notifyListeners();
  }

  bool _disposed = false;

  // A try can finish after the screen is gone: the vault opening removes the cover.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    unawaited(_changes.cancel());
    super.dispose();
  }
}
