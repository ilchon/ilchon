import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';

/// [Clock] over the system time and [Timer].
final class WebClock implements Clock {
  const WebClock();

  @override
  Instant now() => Instant(DateTime.now().millisecondsSinceEpoch);

  @override
  Cancelable after(Duration delay, void Function() callback) => _TimerCancel(Timer(delay, callback));
}

final class _TimerCancel implements Cancelable {
  const _TimerCancel(this._timer);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}
