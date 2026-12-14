import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../check_arch.dart';

/// What of the checkout a copy of the Dart workspace needs, with its resolved `.dart_tool`.
const workspaceEntries = [
  'pubspec.yaml',
  'pubspec.lock',
  'analysis_options.yaml',
  '.dart_tool',
  'apps',
  'packages',
  'tool',
];

const core = 'packages/ilchon_core';
const domain = '$core/lib/src/domain';
const application = '$core/lib/src/application';
const marmotHost = 'packages/ilchon_marmot_host';

/// A copy of the Dart workspace in a temporary folder, removed after the test.
Future<Directory> copyWorkspace() async {
  final tmp = Directory.systemTemp.createTempSync('check_arch');
  addTearDown(() => tmp.deleteSync(recursive: true));
  final copy = await Process.run('cp', ['-R', ...workspaceEntries, tmp.path]);
  expect(copy.exitCode, 0, reason: '${copy.stderr}');
  return tmp;
}

/// Copies the workspace, writes [plant] into the copy and returns what the check finds.
Future<List<Violation>> violationsAfter(Map<String, String> plant, {bool resolve = false}) async {
  final tmp = await copyWorkspace();
  for (final MapEntry(key: path, value: text) in plant.entries) {
    File(p.join(tmp.path, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }
  return check(tmp.path, resolve: resolve);
}

Future<Set<String>> rulesAfter(Map<String, String> plant, {bool resolve = false}) async => {
  for (final v in await violationsAfter(plant, resolve: resolve)) v.rule,
};

String hostPubspec({String dependencies = '', String devDependencies = ''}) =>
    '''
name: ilchon_marmot_host
publish_to: none
resolution: workspace
environment:
  sdk: ^3.14.0
dependencies:
  ilchon_core: any
  meta: any
  collection: any
$dependencies
dev_dependencies:
  ilchon_testkit: any
  test: any
  lints: any
$devDependencies
''';

/// Runs `arch:nav` against fixture `nav_<name>.dart.txt` and asserts the reported lines match [lines].
Future<void> expectNavViolations(String name, List<int> lines) async {
  final fixture = 'nav_$name.dart';
  final source = File('tool/test/fixtures/arch/$fixture.txt').readAsStringSync();
  final path = 'packages/ilchon_features/lib/$fixture';
  final violations = await violationsAfter({path: source}, resolve: true);
  final hits = violations.where((v) => v.path == path && v.rule == 'arch:nav-$name');
  expect(hits.map((v) => v.line).toSet(), unorderedEquals(lines));
}
