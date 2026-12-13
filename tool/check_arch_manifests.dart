/// Checks just the workspace package manifests without loading the Dart analyzer.
///
///   dart run tool/check_arch_manifests.dart [<workspace root>]
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'arch_rules.dart';

void main(List<String> args) {
  final clock = Stopwatch()..start();
  final root = p.normalize(p.absolute(args.firstOrNull ?? '.'));
  reportViolations(checkManifests(Workspace.load(root)), clock);
}

/// One broken rule.
class Violation {
  Violation(this.path, this.line, this.rule, this.message);

  final String path;
  final int line;
  final String rule;
  final String message;

  @override
  String toString() => '$path:$line $rule $message';
}

/// Writes the sorted, deduplicated diagnostics and sets the command exit code.
void reportViolations(Iterable<Violation> violations, Stopwatch clock) {
  final found = {for (final violation in violations) violation.toString()}.toList()..sort();
  found.forEach(stdout.writeln);
  stdout.writeln('check_arch: ${found.length} violation(s), ${clock.elapsedMilliseconds} ms');
  exitCode = found.isEmpty ? 0 : 1;
}

Iterable<Violation> checkManifests(Workspace workspace) sync* {
  for (final member in workspace.members) {
    yield* _checkPubspec(workspace, member);
    yield* _checkSdkRange(workspace, member);
  }
}

class WorkspaceMember {
  WorkspaceMember(this.dir, this.name, this.pubspec);

  final String dir;
  final String name;
  final YamlMap pubspec;

  /// The root package owns `tool/`; every other member owns its whole folder.
  bool get isRoot => name == 'ilchon_workspace';
  String get lib => p.join(dir, 'lib');
}

class Workspace {
  Workspace(this.root, this.members);

  final String root;
  final List<WorkspaceMember> members;

  static Workspace load(String root) {
    final rootPubspec = _readYaml(p.join(root, 'pubspec.yaml'));
    final members = [WorkspaceMember(root, rootPubspec['name'] as String, rootPubspec)];
    for (final entry in (rootPubspec['workspace'] as YamlList? ?? YamlList()).cast<String>()) {
      final dirs = entry.endsWith('/*')
          ? (Directory(p.join(root, entry.substring(0, entry.length - 2)))
                .listSync()
                .whereType<Directory>()
                .map((d) => d.path)
                .toList()
              ..sort())
          : [p.join(root, entry)];
      for (final dir in dirs) {
        final file = p.join(dir, 'pubspec.yaml');
        if (!File(file).existsSync()) continue;
        final pubspec = _readYaml(file);
        members.add(WorkspaceMember(dir, pubspec['name'] as String, pubspec));
      }
    }
    return Workspace(root, members);
  }

  WorkspaceMember? memberNamed(String name) => members.where((m) => m.name == name).firstOrNull;

  /// The member whose folder holds [file] (the root only for `tool/`).
  WorkspaceMember? memberOf(String file) {
    WorkspaceMember? best;
    for (final m in members) {
      if (m.isRoot) continue;
      if (p.isWithin(m.dir, file) && (best == null || m.dir.length > best.dir.length)) best = m;
    }
    if (best == null && p.isWithin(p.join(root, 'tool'), file)) return members.first;
    return best;
  }

  String rel(String file) => p.relative(file, from: root);
}

YamlMap _readYaml(String file) => loadYaml(File(file).readAsStringSync()) as YamlMap;

/// Every member asks for the same Dart SDK range as the root, so one pinned toolchain fits all of them.
Iterable<Violation> _checkSdkRange(Workspace ws, WorkspaceMember member) sync* {
  if (member.isRoot) return;
  String? sdkOf(WorkspaceMember m) => (m.pubspec['environment'] as YamlMap?)?['sdk']?.toString();
  final want = sdkOf(ws.members.first);
  final have = sdkOf(member);
  if (have != want) {
    yield Violation(
      ws.rel(p.join(member.dir, 'pubspec.yaml')),
      1,
      'sdk',
      'environment.sdk is $have, the root asks for $want',
    );
  }
}

Iterable<Violation> _checkPubspec(Workspace ws, WorkspaceMember member) sync* {
  final at = ws.rel(p.join(member.dir, 'pubspec.yaml'));
  final rule = packageRules[member.name];
  if (rule == null) {
    yield Violation(at, 1, 'dependency', '${member.name} has no row in tool/arch_rules.dart');
    return;
  }
  if (!member.isRoot && member.pubspec['resolution'] != 'workspace') {
    yield Violation(at, 1, 'dependency', '${member.name} must say "resolution: workspace"');
  }
  if (!member.isRoot && member.pubspec['dependency_overrides'] != null) {
    yield Violation(at, 1, 'dependency', '${member.name} may not override dependencies; only the root can');
  }
  final env = member.pubspec['environment'];
  if ((rule.pure || !rule.flutter) && env is YamlMap && env.containsKey('flutter')) {
    yield Violation(at, 1, 'dependency', '${member.name} may not require the Flutter SDK ("environment: flutter")');
  }
  for (final (key, allowed) in [
    ('dependencies', rule.dependencies),
    ('dev_dependencies', {...rule.devDependencies}),
  ]) {
    final deps = member.pubspec[key];
    if (deps is! YamlMap) continue;
    for (final MapEntry(key: name, value: spec) in deps.entries) {
      final onFlutterSdk = spec is YamlMap && spec['sdk'] == 'flutter';
      if (onFlutterSdk && !rule.flutter) {
        yield Violation(at, 1, 'dependency', '${member.name} may not depend on the Flutter SDK ($name)');
      } else if (!allowed.contains(name) && !onFlutterSdk) {
        yield Violation(at, 1, 'dependency', '${member.name} may not list $name under $key');
      }
      if (spec is YamlMap && (spec.containsKey('git') || spec.containsKey('path') || spec.containsKey('hosted'))) {
        yield Violation(
          at,
          1,
          'dependency',
          '$name: only plain version constraints; git, path and hosted urls are not allowed',
        );
      }
    }
  }
}
