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

  test('seed-compare matches the original CSS and lists only approved changes', () async {
    final result = await design(['seed-compare', 'src/ui/tokens.css']);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    final lines = (result.stdout as String).trim().split('\n');
    expect(lines.last, 'compared 141');
    expect(lines.where((line) => line.startsWith('PASS  ')), hasLength(127));
    expect(lines.where((line) => line.startsWith('FAIL') || line.startsWith('MISSING')), isEmpty);
    expect(
      lines.where((line) => line.startsWith('KNOWN  ')),
      unorderedEquals([
        'KNOWN  color/avatar/0  css=#a364d9  figma=#8753b4',
        'KNOWN  color/avatar/1  css=#fa9c5a  figma=#9b6138',
        'KNOWN  color/avatar/2  css=#fecc2f  figma=#896e19',
        'KNOWN  color/avatar/3  css=#88c125  figma=#567a17',
        'KNOWN  color/avatar/4  css=#41a4d8  figma=#2f769c',
        'KNOWN  color/avatar/5  css=#ee6579  figma=#b04b5a',
        'KNOWN  color/avatar/6  css=#db3937  figma=#c33331',
        'KNOWN  color/avatar/7  css=#f56321  figma=#b54918',
        'KNOWN  color/avatar/8  css=#777777  figma=#6c6c6c',
        'KNOWN  color/avatar/9  css=#33bfb8  figma=#217c78',
        'KNOWN  color/warning  css=#b97a00  figma=#986400',
        'KNOWN  color/info  css=#2a86b8  figma=#2576a2',
        'KNOWN  color/shadow  css=rgba(20, 19, 24, 0.12)  figma=#1413180f',
        'KNOWN  size/touch  css=44px  figma=48px',
      ]),
    );
  });

  test('seed-compare rejects a changed text color in a CSS copy', () async {
    final directory = await Directory('.loop').create();
    final temporary = await directory.createTemp('design-test-');
    addTearDown(() => temporary.delete(recursive: true));
    final original = await File('src/ui/tokens.css').readAsString();
    final modified = await File('${temporary.path}/tokens.css')
        .writeAsString(original.replaceFirst('--c-text: #141318', '--c-text: #141319'));
    final result = await design(['seed-compare', modified.path]);
    expect(result.exitCode, 1, reason: '${result.stdout}${result.stderr}');
    final lines = (result.stdout as String).trim().split('\n');
    expect(lines.where((line) => line.startsWith('FAIL') || line.startsWith('MISSING')), [
      'FAIL  color/text  css=#141319  figma=#141318',
    ]);
  });
}
