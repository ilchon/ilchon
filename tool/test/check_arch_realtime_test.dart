// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

void main() {
  group('real time', () {
    const testkit = 'packages/ilchon_testkit';
    const waitUntil = '$testkit/lib/src/realtime/wait_until.dart';
    const fixtures = 'tool/test/fixtures/time';

    String fixture(String name) => File('$fixtures/$name.dart.txt').readAsStringSync();

    const clocks = {
      'DateTime.now': 'final a = DateTime.now();',
      'Timer': "import 'dart:async';\nvoid f() => Timer(Duration.zero, () {});",
      'Future.delayed': 'Future<void> f() => Future<void>.delayed(Duration.zero);',
      'Stopwatch': 'final a = Stopwatch();',
      'sleep': "import 'dart:io';\nvoid f() => sleep(Duration.zero);",
      'Zone.current.createTimer': "import 'dart:async';\nvoid f() => Zone.current.createTimer(Duration.zero, () {});",
    };
    const clockFolders = ['$testkit/lib', '$core/test', application];
    String clockFile(String folder, int i) => '$folder/clock_$i.dart';
    const waitUntilBody =
        "import 'dart:async';\nfinal a = DateTime.now();\nFuture<void> f() => Future<void>.delayed(Duration.zero);\n";
    const import = "import '../lib/src/realtime/wait_until.dart';";

    // A resolved check reads the whole workspace and takes tens of seconds on the check machine, so
    // every case is planted into one copy, checked once, and each test reads the rules found at its files.
    late Map<String, Set<String>> rulesAt;
    Set<String> at(String path) => rulesAt[path] ?? const {};

    setUpAll(() async {
      final violations = await violationsAfter({
        for (final (i, code) in clocks.values.indexed)
          for (final folder in clockFolders) clockFile(folder, i): code,
        '$testkit/lib/lookalike.dart': "// DateTime.now()\nconst s = 'Stopwatch()';\nfinal a = DateTime(2026);",
        'tool/clock.dart': clocks['DateTime.now']!,
        '$core/test/m2.dart': fixture('m2_future_delayed'),
        '$testkit/test/m3.dart': fixture('m3_stopwatch'),
        'tool/test/m4.dart': fixture('m4_run_async'),
        'apps/ilchon_app/test/m4.dart': fixture('m4_run_async'),
        'tool/test/periodic.dart': "import 'dart:async';\nvoid f() => Timer.periodic(Duration.zero, (_) {});",
        '$core/test/sleep.dart': clocks['sleep']!,
        '$testkit/test/now.dart': clocks['DateTime.now']!,
        'tool/stopwatch.dart': clocks['Stopwatch']!,
        '$testkit/lib/stopwatch.dart': clocks['Stopwatch']!,
        '$core/test/fake_clock.dart': "void f(dynamic tester) {}\nclass Clock { void runAsync() {} }\nvoid g() => Clock().runAsync();\n// Future.delayed\n",
        waitUntil: waitUntilBody,
        '$testkit/lib/src/realtime/other.dart': waitUntilBody,
        '$testkit/test/imports_wait_until.dart': import,
        '$testkit/lib/src/realtime/sibling.dart': "import 'wait_until.dart';",
        '$testkit/lib/exports_wait_until.dart': "export 'src/realtime/wait_until.dart';",
        '$testkit/integration_test/x.dart': import,
        '$testkit/test_realtime/x.dart': import,
        'apps/ilchon_app/test/test_realtime/periodic.dart':
            "import 'dart:async';\nvoid f() => Timer.periodic(Duration.zero, (_) {});",
      }, resolve: true);
      rulesAt = {};
      for (final v in violations) {
        (rulesAt[v.path] ??= {}).add(v.rule);
      }
    });

    for (final (i, name) in clocks.keys.indexed) {
      test('check_arch d-clock $name', () {
        for (final folder in clockFolders) {
          expect(at(clockFile(folder, i)), contains('d-clock'), reason: folder);
        }
      });
    }

    test('check_arch a real clock in application is also an identifier violation', () {
      expect(at(clockFile(application, 0)), {'identifier', 'd-clock'});
    });

    test('check_arch clock look-alikes and other folders pass', () {
      expect(at('$testkit/lib/lookalike.dart'), isNot(contains('d-clock')));
      expect(at('tool/clock.dart'), isNot(contains('d-clock')));
    });

    test('check_arch real-time M-2 Future.delayed', () {
      expect(at('$core/test/m2.dart'), contains('real-time'));
    });

    test('check_arch real-time M-3 Stopwatch', () {
      expect(at('$testkit/test/m3.dart'), contains('real-time'));
    });

    test('check_arch real-time M-4 WidgetTester.runAsync, matched by name', () {
      expect(at('tool/test/m4.dart'), contains('real-time'));
      expect(at('apps/ilchon_app/test/m4.dart'), contains('real-time'));
    });

    test('check_arch real-time Timer.periodic, sleep and DateTime.now in any test folder', () {
      expect(at('tool/test/periodic.dart'), contains('real-time'));
      expect(at('$core/test/sleep.dart'), contains('real-time'));
      expect(at('$testkit/test/now.dart'), contains('real-time'));
    });

    test('check_arch real-time skips a test_realtime folder inside test', () {
      expect(at('apps/ilchon_app/test/test_realtime/periodic.dart'), isNot(contains('real-time')));
    });

    test('check_arch real-time reads tests only, and a fake clock or a look-alike passes', () {
      expect(at('tool/stopwatch.dart'), isNot(contains('real-time')));
      expect(at('$testkit/lib/stopwatch.dart'), isNot(contains('real-time')));
      expect(at('$core/test/fake_clock.dart'), isNot(contains('real-time')));
    });

    test('check_arch real-time and d-clock excuse wait_until.dart alone', () {
      expect(at(waitUntil), isEmpty);
      expect(at('$testkit/lib/src/realtime/other.dart'), contains('d-clock'));
    });

    const waitUntilTest = 'wait_until.dart is imported from integration_test and test_realtime only';

    test('$waitUntilTest: test/ import is refused', () {
      expect(at('$testkit/test/imports_wait_until.dart'), contains('d-clock'));
    });

    test('$waitUntilTest: sibling import is refused', () {
      expect(at('$testkit/lib/src/realtime/sibling.dart'), contains('d-clock'));
    });

    test('$waitUntilTest: library export is refused', () {
      expect(at('$testkit/lib/exports_wait_until.dart'), contains('d-clock'));
    });

    test('$waitUntilTest: integration_test import is allowed', () {
      expect(at('$testkit/integration_test/x.dart'), isNot(contains('d-clock')));
    });

    test('$waitUntilTest: test_realtime import is allowed', () {
      expect(at('$testkit/test_realtime/x.dart'), isNot(contains('d-clock')));
    });
  });
}
