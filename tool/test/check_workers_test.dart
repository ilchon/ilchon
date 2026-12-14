import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<ProcessResult> _runScript(String script, Map<String, String> env) => Process.run(
  '/bin/bash',
  [script],
  environment: {'HOME': '/nonexistent', 'PATH': '/usr/bin:/bin', ...env},
  includeParentEnvironment: false,
);

/// Builds an empty temp folder with dummy `dart` or `flutter` executables to observe runner flags.
Directory _stubToolchain(String name) {
  final dir = Directory.systemTemp.createTempSync('workers_test_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final exe = File(p.join(dir.path, name))..writeAsStringSync('#!/bin/sh\nexit 99\n');
  Process.runSync('chmod', ['+x', exe.path]);
  return dir;
}

void main() {
  for (final script in ['tool/check_dart.sh', 'tool/check_flutter.sh']) {
    group(script, () {
      for (final value in ['0', 'abc', '99', '-1']) {
        test('rejects ILCHON_TEST_WORKERS=$value before starting checks', () async {
          final result = await _runScript(script, {'ILCHON_TEST_WORKERS': value});
          expect(result.exitCode, 2);
          expect(result.stderr, contains('ILCHON_TEST_WORKERS'));
        });
      }

      test('accepts valid ILCHON_TEST_WORKERS=12 without worker validation error', () async {
        final stub = _stubToolchain('dart');
        final result = await _runScript(script, {
          'ILCHON_TEST_WORKERS': '12',
          if (script == 'tool/check_dart.sh') 'ILCHON_DART': p.join(stub.path, 'dart'),
        });
        expect(result.exitCode, isNot(2));
        expect(result.stderr, isNot(contains('ILCHON_TEST_WORKERS')));
      });
    });
  }

  test('tool/check_dart.sh rejects ILCHON_WEB_TEST_WORKERS=-1 before starting checks', () async {
    final result = await _runScript('tool/check_dart.sh', {'ILCHON_WEB_TEST_WORKERS': '-1'});
    expect(result.exitCode, 2);
    expect(result.stderr, contains('ILCHON_WEB_TEST_WORKERS'));
  });
}
