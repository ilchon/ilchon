import 'dart:async';

/// Polls [condition] using real time and throws if [timeout] expires.
Future<void> waitUntil(bool Function() condition, Duration timeout) async {
  const interval = Duration(milliseconds: 10);
  final elapsed = Stopwatch()..start();
  while (!condition()) {
    final remaining = timeout - elapsed.elapsed;
    if (remaining <= Duration.zero) {
      throw TimeoutException('Condition not met', timeout);
    }
    await Future<void>.delayed(remaining < interval ? remaining : interval);
  }
}
