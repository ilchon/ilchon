// Required test output is checked by the task's acceptance commands.
// ignore_for_file: avoid_print

import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

void main() {
  test('TK1-ADVANCE', () async {
    final clock = VirtualClock(const Instant(0));
    final order = <String>[];
    void record(String name) => order.add('$name@${clock.now().epochMs}');

    clock.after(const Duration(milliseconds: 100), () {
      record('t1');
      scheduleMicrotask(() {
        clock.after(const Duration(milliseconds: 150), () => record('t3'));
      });
    });
    clock.after(const Duration(milliseconds: 100), () => record('t2'));
    clock.after(const Duration(milliseconds: 10), () => record('canceled')).cancel();
    clock.after(const Duration(milliseconds: 301), () => record('later'));

    await clock.advance(const Duration(milliseconds: 300));

    expect(order, ['t1@100', 't2@100', 't3@250']);
    expect(clock.now().epochMs, 300);
    print('advance order: ${order.join(' ')}');
  });

  test('TK1-RUNUNTIL', () async {
    final clock = VirtualClock(const Instant(0));
    var ready = false;
    var later = false;
    clock.after(const Duration(milliseconds: 100), () => scheduleMicrotask(() => ready = true));
    clock.after(const Duration(milliseconds: 100), () => later = true);

    await clock.runUntil(() => ready, limit: const Duration(milliseconds: 100));
    expect(clock.now().epochMs, 100);
    expect(later, isFalse);

    clock.after(const Duration(milliseconds: 100), () => ready = false);
    await expectLater(clock.runUntil(() => !ready, limit: const Duration(milliseconds: 50)), throwsStateError);
    expect(later, isTrue);
    expect(clock.now().epochMs, 150);
    print('runUntil limit StateError');
  });

  test('TK1-WALL', () async {
    final clock = VirtualClock(const Instant(100));
    final firedAt = <int>[];
    clock.after(const Duration(milliseconds: 50), () => firedAt.add(clock.now().epochMs));
    clock.after(const Duration(milliseconds: 100), () => firedAt.add(clock.now().epochMs));

    clock.setWallClock(const Instant(200));
    expect(clock.now().epochMs, 200);
    expect(firedAt, isEmpty);

    await clock.advance(const Duration(milliseconds: 49));
    expect(clock.now().epochMs, 249);
    expect(firedAt, isEmpty);

    await clock.runUntil(() => firedAt.isNotEmpty, limit: const Duration(milliseconds: 1));
    expect(firedAt, [250]);
    expect(clock.now().epochMs, 250);

    clock.setWallClock(const Instant(0));
    expect(clock.now().epochMs, 0);
    await clock.advance(const Duration(milliseconds: 49));
    expect(clock.now().epochMs, 49);
    expect(firedAt, [250]);

    await clock.advance(const Duration(milliseconds: 1));
    expect(firedAt, [250, 50]);
    expect(clock.now().epochMs, 50);
  });

  test('TK1-PUMP64', () async {
    final clock = VirtualClock(const Instant(0));
    var drained = 0;
    void enqueueNext() {
      drained++;
      if (drained < 64) scheduleMicrotask(enqueueNext);
    }

    scheduleMicrotask(enqueueNext);
    await clock.pump();

    expect(drained, 64);
    expect(clock.now().epochMs, 0);
    print('pump drained $drained');
  });

  test('TK1-WAITUNTIL-PATH', () async {
    const expected = 'lib/src/realtime/wait_until.dart';
    // Inspect source files on the test runner's host, outside the pure library.
    final host = spawnHybridCode(r'''
import 'dart:io';
import 'dart:isolate';

Future<void> hybridMain(channel) async {
  // Flutter's hybrid isolate may have no package map when run from the package directory.
  final uri = await Isolate.resolvePackageUri(Uri.parse('package:ilchon_testkit/ilchon_testkit.dart')) ??
      Uri.base.resolve('lib/ilchon_testkit.dart');
  final root = File.fromUri(uri).parent.parent.path;
  final declaration = RegExp(r'^\S[^\n]*\s+waitUntil\s*\(', multiLine: true);
  final definitions = [
    for (final folder in ['lib', 'test'])
      for (final file in Directory('$root/$folder').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart') && declaration.hasMatch(file.readAsStringSync()))
          file.path.substring(root.length + 1).replaceAll(Platform.pathSeparator, '/'),
  ];
  channel.sink.add(definitions);
}
''');
    expect(await host.stream.first, [expected]);
  });
}
