import 'package:ilchon_core/ilchon_core.dart';

/// A manually advanced clock for deterministic tests.
final class VirtualClock implements Clock {
  VirtualClock(this._wallBase);

  Instant _wallBase;
  int _wallBaseElapsedUs = 0;
  int _elapsedUs = 0;
  final _pending = <_ScheduledCallback>{};

  @override
  Instant now() =>
      Instant(_wallBase.epochMs + (_elapsedUs - _wallBaseElapsedUs) ~/ Duration.microsecondsPerMillisecond);

  @override
  Cancelable after(Duration delay, void Function() callback) {
    final due = _timeAfter(delay);
    final scheduled = _ScheduledCallback(due, callback, _pending);
    _pending.add(scheduled);
    return scheduled;
  }

  /// Changes the wall time without changing the delay of any pending callback.
  void setWallClock(Instant time) {
    _wallBase = time;
    _wallBaseElapsedUs = _elapsedUs;
  }

  /// Gives a chain of up to 64 microtasks a chance to run.
  Future<void> pump() async {
    for (var step = 0; step < 64; step++) {
      await Future<void>.microtask(() {});
    }
  }

  /// Runs callbacks due within [duration] in time and registration order.
  Future<void> advance(Duration duration) async {
    final end = _timeAfter(duration);
    await pump();
    while (true) {
      final next = _nextDue(end);
      if (next == null) break;
      await _fire(next);
    }
    _elapsedUs = end;
    await pump();
  }

  /// Advances to scheduled callbacks until [cond] is true or [limit] expires.
  Future<void> runUntil(bool Function() cond, {Duration limit = const Duration(seconds: 10)}) async {
    final end = _timeAfter(limit);
    await pump();
    while (!cond()) {
      final next = _nextDue(end);
      if (next == null) {
        _elapsedUs = end;
        throw StateError('Condition not met within $limit');
      }
      await _fire(next);
    }
  }

  int _timeAfter(Duration duration) => _elapsedUs + (duration.isNegative ? 0 : duration.inMicroseconds);

  _ScheduledCallback? _nextDue(int end) {
    _ScheduledCallback? first;
    // Set iteration preserves registration order for equal due times.
    for (final scheduled in _pending) {
      if (scheduled.due <= end && (first == null || scheduled.due < first.due)) {
        first = scheduled;
      }
    }
    return first;
  }

  Future<void> _fire(_ScheduledCallback scheduled) {
    scheduled.cancel();
    _elapsedUs = scheduled.due;
    scheduled.callback();
    return pump();
  }
}

final class _ScheduledCallback implements Cancelable {
  _ScheduledCallback(this.due, this.callback, this._pending);

  final int due;
  final void Function() callback;
  final Set<_ScheduledCallback> _pending;

  @override
  void cancel() => _pending.remove(this);
}
