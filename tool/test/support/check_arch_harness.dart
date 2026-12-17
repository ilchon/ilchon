import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../check_arch.dart';
import '../../check_arch_manifests.dart' show Workspace;

const core = 'packages/ilchon_core';
const domain = '$core/lib/src/domain';
const application = '$core/lib/src/application';
const marmotHost = 'packages/ilchon_marmot_host';

// Checkout-wide assertions still scan real sources. The VM job separately runs
// the fully resolved checker on the checkout, including every production file.
final checkoutViolations = check(Directory.current.path, resolve: false);

final _workspace = Workspace.load(Directory.current.path);

/// Preserve real package boundaries and analyzer resolution. Each rule example
/// supplies its own source files, including any imports and exports it exercises.
Directory fixtureWorkspace() {
  final tmp = Directory.systemTemp.createTempSync('check_arch');
  addTearDown(() => tmp.deleteSync(recursive: true));
  for (final path in [
    for (final member in _workspace.members) _workspace.rel(p.join(member.dir, 'pubspec.yaml')),
    'analysis_options.yaml',
    '.dart_tool/package_config.json',
  ]) {
    final target = File(p.join(tmp.path, path));
    target.parent.createSync(recursive: true);
    File(path).copySync(target.path);
  }
  return tmp;
}

/// Run the real checker on an isolated example.
Future<List<Violation>> violationsAfter(Map<String, String> plant, {bool resolve = false}) async {
  final tmp = fixtureWorkspace();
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
