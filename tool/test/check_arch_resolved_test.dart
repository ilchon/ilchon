// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

void main() {
  group('forbidden identifiers (resolved tree)', () {
    test('time, randomness, printing, timers and async in domain; clean look-alikes pass', () async {
      const bad = {
        'now': 'final a = DateTime.now();',
        'now_tearoff': 'final a = DateTime.now;',
        'random': "import 'dart:math';\nfinal a = Random();",
        'random_prefixed': "import 'dart:math' as m;\nfinal a = m.Random.secure();",
        'print': "void f() => print('x');",
        'timer': "import 'dart:async';\nfinal a = Timer;",
        'delayed': 'final a = Future.delayed;',
        'async': 'Future<void> f() async {}',
        'stopwatch': 'final s = Stopwatch();',
      };
      const clean = {
        'local_print': "void print(String s) {}\nvoid f() => print('x');",
        'comments_and_strings': "// DateTime.now()\nconst s = 'Random()';",
        'fixed_date': 'final a = DateTime(2026);',
      };
      final plant = {
        for (final MapEntry(:key, :value) in {...bad, ...clean}.entries) '$domain/payments/$key.dart': value,
        '$application/clock.dart': 'final a = DateTime.now();',
        '$application/asynchronous.dart': 'Future<void> f() async {}',
      };
      final found = await violationsAfter(plant, resolve: true);
      expect(found.where((v) => v.rule == 'identifier').map((v) => p.basename(v.path)).toSet(), {
        for (final k in bad.keys) '$k.dart',
        'clock.dart',
      });
    });
  });

  group('folders named like tool output (resolved)', () {
    test('the same folders are searched for forbidden identifiers', () async {
      final found = await violationsAfter({
        '$domain/payments/build/clock.dart': 'final a = DateTime.now();',
      }, resolve: true);
      expect(
        {for (final v in found) '${p.basename(v.path)} ${v.rule}'},
        {'clock.dart identifier', 'clock.dart d-clock'},
      );
    });
  });
}
