import 'package:ilchon_core/ilchon_core.dart' show Clock, Instant;

import 'history_port.dart';

/// Called synchronously when [InMemoryHistoryPort.back] steps back to an earlier entry.
typedef PopStateCallback = void Function(int serial, String? token);

/// An in-memory [HistoryPort] for host-embedded flows without a browser history stack.
final class InMemoryHistoryPort implements HistoryPort {
  final List<String?> _entries = [null];
  int _index = 0;

  /// Invoked when [back] steps back to an earlier entry.
  PopStateCallback? onPop;

  @override
  int get serial => _index;

  @override
  void push(String token) {
    _entries.removeRange(_index + 1, _entries.length);
    _entries.add(token);
    _index++;
  }

  @override
  void replace(String? token) => _entries[_index] = token;

  @override
  void back() {
    if (_index == 0) return;
    _index--;
    onPop?.call(_index, _entries[_index]);
  }
}

/// An [ActivationClock] that treats every in-app action in a host mobile app as active now.
final class ImmediateActivationClock implements ActivationClock {
  const ImmediateActivationClock(this._clock);

  final Clock _clock;

  @override
  Instant get lastActivation => _clock.now();
}
