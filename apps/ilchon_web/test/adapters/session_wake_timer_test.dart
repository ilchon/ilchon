import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_web/adapters/session_wake_timer.dart';

void main() {
  testWidgets('an update preempts the idle poll and later replies preserve the first wake', (tester) async {
    final timer = SessionWakeTimer(stopwatch: tester.binding.clock.stopwatch());
    final calls = <String>[];
    timer.pollIfIdle(() => calls.add('idle'));
    timer.scheduleQueuedSend({
      'confirmed': false,
      'rolled_back': false,
      'epoch': 1,
      'queued_send_wake_ms': 1000,
    }, () => calls.add('update'));
    await tester.pump(const Duration(milliseconds: 600));
    timer.scheduleQueuedSend({'queued_send_wake_ms': 500}, () => calls.add('later'));
    await tester.pump(const Duration(milliseconds: 399));
    expect(calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(seconds: 5));
    expect(calls, ['update']);
  });

  testWidgets('a queued send wakes once at the MDK cutoff, even across room refresh', (tester) async {
    final timer = SessionWakeTimer();
    final calls = <String>[];
    timer.scheduleQueuedSend({'queued_send_wake_ms': 1000}, () => calls.add('send'));
    await tester.pump(const Duration(milliseconds: 400));
    timer.pollIfIdle(() => calls.add('poll'));
    await tester.pump(const Duration(milliseconds: 599));
    expect(calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(seconds: 5));
    expect(calls, ['send']);
  });

  testWidgets('a ready send can wake now and a foreground wake supersedes a pending cutoff', (tester) async {
    final timer = SessionWakeTimer();
    final calls = <String>[];
    timer.scheduleQueuedSend({'queued_send_wake_ms': 0}, () => calls.add('ready'));
    await tester.pump(Duration.zero);
    timer.scheduleQueuedSend({'queued_send_wake_ms': 1000}, () => calls.add('old cutoff'));
    timer.schedule(Duration.zero, () => calls.add('foreground'));
    await tester.pump(Duration.zero);
    timer.scheduleQueuedSend({'queued_send_wake_ms': 500}, () => calls.add('after stop'));
    timer.cancel();
    await tester.pump(const Duration(seconds: 5));
    expect(calls, ['ready', 'foreground']);
  });

  testWidgets('idle sessions, older facades and later deadlines keep the normal poll', (tester) async {
    for (final response in [
      <String, Object?>{},
      {'queued_send_wake_ms': null},
      {'queued_send_wake_ms': 6000},
    ]) {
      final timer = SessionWakeTimer();
      final calls = <String>[];
      timer.scheduleQueuedSend(response, () => calls.add('send'));
      timer.pollIfIdle(() => calls.add('poll'));
      await tester.pump(const Duration(milliseconds: 4999));
      expect(calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, ['poll']);
    }
  });
}
