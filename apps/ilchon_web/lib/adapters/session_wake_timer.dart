import 'dart:async';

/// Owns the session's single wake timer, including MDK's queued-send cutoff.
final class SessionWakeTimer {
  static const _pollInterval = Duration(seconds: 5);
  SessionWakeTimer({Stopwatch? stopwatch}) : _clock = (stopwatch ?? Stopwatch())..start();

  final Stopwatch _clock;
  Timer? _timer;
  Duration? _wakeAt;

  bool get isActive => _timer?.isActive ?? false;

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _wakeAt = null;
  }

  void schedule(Duration delay, void Function() wake) {
    cancel();
    _wakeAt = _clock.elapsed + delay;
    _timer = Timer(delay, wake);
  }

  void scheduleQueuedSend(Object? response, void Function() wake) {
    if (response case {'queued_send_wake_ms': final int ms} when ms >= 0 && ms <= _pollInterval.inMilliseconds) {
      final delay = Duration(milliseconds: ms);
      // A reply can arrive while a foreground wake or an earlier cutoff is armed.
      final scheduled = _wakeAt;
      if (isActive && scheduled != null && scheduled <= _clock.elapsed + delay) return;
      schedule(delay, wake);
    }
  }

  void pollIfIdle(void Function() poll) {
    if (isActive) return;
    _wakeAt = null;
    _timer = Timer(_pollInterval, poll);
  }
}
