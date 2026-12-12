import 'dart:async';

import '../../domain/protection/protection.dart';
import '../../domain/shared/instant.dart';
import '../ports/clock.dart';
import '../ports/profile_vault.dart';
import '../ports/result.dart';
import '../ports/secure_kv.dart';

/// Where the lock stands.
sealed class LockState {
  const LockState();
}

/// There is no vault yet.
final class NoVault extends LockState {
  /// No vault.
  const NoVault();
}

/// The vault exists and is closed.
final class Locked extends LockState {
  /// Closed; the next PIN try is taken from [waitUntil], or now when null.
  const Locked({this.waitUntil});

  /// The first moment the next PIN try is taken.
  final Instant? waitUntil;
}

/// The vault is open.
final class Unlocked extends LockState {
  /// Open through [session].
  const Unlocked(this.session);

  /// The open vault.
  final VaultSession session;
}

/// Why [LockSession.create] or [LockSession.unlock] did not open the vault.
enum LockFailure {
  /// The new PIN is not allowed.
  weakPin,

  /// The PIN is wrong. The try was counted.
  wrongPin,

  /// The try was refused because of the wait; nothing was derived or counted.
  pinWait,

  /// A vault exists already.
  vaultExists,

  /// The call does not fit the state: unlock without a closed vault, create over a vault.
  wrongState,

  /// The vault or its store failed.
  storage,
}

/// How the page looks right now, read when an event or a wait needs it.
typedef PageConditions = ({bool hidden, bool focused, bool blurCovers});

/// The lock of the app: no vault, closed, or open, and when it closes again.
///
/// ```dart
/// final lock = await LockSession.open(vault: vault, clock: clock, page: readPage);
/// await lock.create('482915', initial: ops);       // Unlocked
/// lock.pageEvent(const RelockHide());               // covers; a hidden page locks after the wait
/// await lock.unlock('482915');                      // Unlocked again
/// ```
///
/// A PIN lives only as an argument of one call. The state holds the open [VaultSession], never a PIN.
final class LockSession {
  LockSession._(this._vault, this._clock, this._page, this._state, this.lockAfter);

  /// Reads the vault's status and starts in the matching state. Propagates exceptions from [ProfileVault.status].
  static Future<LockSession> open({
    required ProfileVault vault,
    required Clock clock,
    required PageConditions Function() page,
    Duration lockAfter = const Duration(minutes: 5),
  }) async {
    final status = await vault.status();
    return LockSession._(vault, clock, page, _closed(status), lockAfter);
  }

  final ProfileVault _vault;
  final Clock _clock;
  final PageConditions Function() _page;
  final _changes = StreamController<LockState>.broadcast(sync: true);
  final _coverChanges = StreamController<bool>.broadcast(sync: true);
  final _timers = <RelockTimer, Cancelable>{};
  LockState _state;
  RelockState _relock = const RelockState();
  Duration? _hiddenLockAfter;
  bool _opening = false;
  Instant? _openingHiddenAt;
  bool _covered = false;
  VaultFailure? _lastVaultFailure;

  /// The auto-lock time counted while the page is out of view (1, 5, 15 or 30 minutes).
  Duration lockAfter;

  /// The current state.
  LockState get state => _state;

  /// The platform failure from the latest attempt, including failures that stop startup.
  VaultFailure? get lastVaultFailure => _lastVaultFailure;

  /// Whether the opaque cover is on.
  bool get covered => _covered;

  /// Every new state, in order.
  Stream<LockState> get changes => _changes.stream;

  /// Every change of [covered], in order.
  Stream<bool> get coverChanges => _coverChanges.stream;

  /// Creates the vault protected by [pin], applies [initial] to its store, and opens it.
  Future<Result<void, LockFailure>> create(String pin, {required List<KvOp> initial}) async {
    if (_opening || _state is! NoVault) return const Err(LockFailure.wrongState);
    if (pinProblem(pin) != null) return const Err(LockFailure.weakPin);
    return _openFrom(() => _vault.create(pin, initial: initial));
  }

  /// Opens the closed vault with [pin]. While the wait runs it answers [LockFailure.pinWait] without
  /// asking the vault.
  Future<Result<void, LockFailure>> unlock(String pin) async {
    final state = _state;
    if (_opening || state is! Locked) return const Err(LockFailure.wrongState);
    final until = state.waitUntil;
    if (until != null && _clock.now().epochMs < until.epochMs) return const Err(LockFailure.pinWait);
    return _openFrom(() => _vault.unlock(pin));
  }

  Future<Result<void, LockFailure>> _openFrom(Future<VaultSession> Function() open) async {
    _opening = true;
    _lastVaultFailure = null;
    if (_page().hidden) _openingHiddenAt = _clock.now();
    try {
      return _open(await open()) ? const Ok(null) : const Err(LockFailure.wrongState);
    } on VaultException catch (e) {
      _lastVaultFailure = e.failure;
      if (e.failure == VaultFailure.wrongPin || e.failure == VaultFailure.pinWait) await _refreshWait();
      return Err(_failure(e));
    } finally {
      _opening = false;
      _openingHiddenAt = null;
    }
  }

  /// Deletes the vault from any state and returns to [NoVault].
  Future<Result<void, LockFailure>> wipe() async {
    final state = _state;
    try {
      await _vault.wipe();
    } on VaultException catch (e) {
      return Err(_failure(e));
    }
    if (state is Unlocked) state.session.close();
    _resetRelock();
    _set(const NoVault());
    return const Ok(null);
  }

  /// Closes an open vault now. Nothing happens in any other state.
  void lock() {
    final state = _state;
    if (state is! Unlocked) return;
    state.session.close();
    _resetRelock();
    _set(const Locked());
  }

  /// Gives a page event to the relock rules and carries out what they ask.
  void pageEvent(RelockEvent event) {
    final page = _page();
    if (_opening) {
      if (event is RelockHide) _openingHiddenAt ??= _clock.now();
      if (event is RelockShow) _openingHiddenAt = null;
    }
    _handlePageEvent(event, page);
  }

  void _handlePageEvent(RelockEvent event, PageConditions page, {Instant? hiddenAt}) {
    final now = _clock.now();
    final delay = _hiddenLockAfter ?? lockAfter;
    final step = relockStep(
      _relock,
      event,
      RelockConditions(
        now: hiddenAt ?? now,
        armed: _state is Unlocked,
        hidden: page.hidden,
        focused: page.focused,
        blurCovers: page.blurCovers,
        lockAfter: delay,
      ),
    );
    _relock = step.state;
    _hiddenLockAfter = _relock.hiddenAt == null ? null : delay;
    for (final effect in step.effects) {
      switch (effect) {
        case RelockCover():
          _setCovered(true);
        case RelockUncover():
          _setCovered(false);
        case RelockLock():
          lock();
        case RelockSetTimer(:final timer, :final after):
          _timers.remove(timer)?.cancel();
          final remaining = hiddenAt == null ? after : after - Duration(milliseconds: now.epochMs - hiddenAt.epochMs);
          _timers[timer] = _clock.after(remaining, () {
            _timers.remove(timer);
            pageEvent(RelockTimerFired(timer));
          });
        case RelockCancelTimer(:final timer):
          _timers.remove(timer)?.cancel();
      }
    }
  }

  /// Stops the timers and the stream. The vault is left as it is.
  void dispose() {
    _cancelTimers();
    unawaited(_changes.close());
    unawaited(_coverChanges.close());
  }

  bool _open(VaultSession session) {
    _resetRelock();
    final page = _page();
    final since = _openingHiddenAt;
    if (page.hidden) {
      final elapsed = since == null ? 0 : _clock.now().epochMs - since.epochMs;
      if (elapsed < 0 || elapsed >= lockAfter.inMilliseconds) {
        session.close();
        _set(const Locked());
        return false;
      }
      _setCovered(true);
    }
    _set(Unlocked(session));
    if (page.hidden) _handlePageEvent(const RelockHide(), page, hiddenAt: since);
    return true;
  }

  Future<void> _refreshWait() async {
    try {
      final status = await _vault.status();
      if (_state is Locked) _set(_closed(status));
    } on VaultException {
      // The wait stays as it was; the next try asks the vault, which refuses it too.
    }
  }

  void _cancelTimers() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
  }

  void _resetRelock() {
    _cancelTimers();
    _relock = const RelockState();
    _hiddenLockAfter = null;
    _setCovered(false);
  }

  void _setCovered(bool covered) {
    if (_covered == covered) return;
    _covered = covered;
    _coverChanges.add(covered);
  }

  void _set(LockState state) {
    _state = state;
    _changes.add(state);
  }
}

LockState _closed(VaultStatus? status) => status == null ? const NoVault() : Locked(waitUntil: status.waitUntil);

LockFailure _failure(VaultException e) => switch (e.failure) {
  VaultFailure.weakPin => LockFailure.weakPin,
  VaultFailure.wrongPin => LockFailure.wrongPin,
  VaultFailure.pinWait => LockFailure.pinWait,
  VaultFailure.identityExists => LockFailure.vaultExists,
  _ => LockFailure.storage,
};
