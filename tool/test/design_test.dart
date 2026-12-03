import 'dart:io';

import 'package:test/test.dart';

Future<ProcessResult> design(List<String> args) =>
    Process.run(Platform.resolvedExecutable, ['run', 'tool/design.dart', ...args]);

const fixtures = 'tool/test/fixtures/design';

void main() {
  test('D-T2 rejects invalid path segments and unknown collections', () async {
    final result = await design(['check', '--tokens-dir', '$fixtures/bad']);
    expect(result.exitCode, 1, reason: '${result.stderr}');
    expect(result.stdout, matches(RegExp(r'^FAIL  D-T2  .*opacity/Text-dim.*unknown/disabled', multiLine: true)));
  });

  test('D-T3 rejects reserved and colliding Dart field names', () async {
    final result = await design(['check', '--tokens-dir', '$fixtures/bad']);
    expect(result.exitCode, 1, reason: '${result.stderr}');
    final failure = (result.stdout as String).split('\n').singleWhere((line) => line.startsWith('FAIL  D-T3  '));
    expect(failure, allOf(contains('default'), contains('avatar/3'), contains('avatar-3'), contains('avatar3')));
  });

  test('check accepts valid nested paths and numeric segments', () async {
    final result = await design(['check', '--tokens-dir', '$fixtures/good']);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect((result.stdout as String).trim().split('\n').last, 'ALL PASS');
  });

  test('self-test checks each bad fixture in isolation', () async {
    final result = await design(['self-test']);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(result.stdout, contains('PASS  D-S1  bad samples raise exactly the expected rule ids'));
  });
}
