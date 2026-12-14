import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

final _pubspecVersionPattern = RegExp(r'^(\d+)\.(\d+)\.(\d+)\+(\d+)$');
final _pubspecLinePattern = RegExp(r'^(\s*version:\s*)([^\s#]+)(.*)$', multiLine: true);
final _packageJsonVersionPattern = RegExp(r'("version"\s*:\s*)"[^"]*"');

Future<void> main(List<String> args) async {
  exitCode = runVersionCli(args);
}

/// Runs `tool/version.dart` CLI and returns the process exit code.
int runVersionCli(List<String> args, {StringSink? out, StringSink? err, DateTime? now}) {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final parsed = _parseArgs(args);
  if (parsed == null) {
    stderrSink.writeln('usage: dart run tool/version.dart <--check | bump <major|minor|patch|build>> [--root <dir>]');
    return 64;
  }

  final root = parsed.root ?? _findRepoRoot(Directory.current.path);
  final pubspecFile = File(p.join(root, 'apps', 'ilchon_web', 'pubspec.yaml'));
  final packageJsonFile = File(p.join(root, 'package.json'));
  final changelogFile = File(p.join(root, 'CHANGELOG.md'));

  for (final required in [pubspecFile, packageJsonFile, changelogFile]) {
    if (!required.existsSync()) {
      stderrSink.writeln('version: missing file ${required.path}');
      return 1;
    }
  }

  final pubspecText = pubspecFile.readAsStringSync();
  final doc = loadYaml(pubspecText);
  if (doc is! YamlMap || doc['version'] is! String) {
    stderrSink.writeln('version: apps/ilchon_web/pubspec.yaml has no string version');
    return 1;
  }
  final pubspecVersion = (doc['version'] as String).trim();
  final match = _pubspecVersionPattern.firstMatch(pubspecVersion);
  if (match == null) {
    stderrSink.writeln('version: pubspec version "$pubspecVersion" must match MAJOR.MINOR.PATCH+BUILD');
    return 1;
  }

  final major = int.parse(match.group(1)!);
  final minor = int.parse(match.group(2)!);
  final patch = int.parse(match.group(3)!);
  final build = int.parse(match.group(4)!);
  final semver = '$major.$minor.$patch';

  if (parsed.command == '--check') {
    final pkgRaw = packageJsonFile.readAsStringSync();
    final pkgJson = jsonDecode(pkgRaw);
    if (pkgJson is! Map || pkgJson['version'] is! String) {
      stderrSink.writeln('version: package.json has no string version');
      return 1;
    }
    final pkgVersion = (pkgJson['version'] as String).trim();
    if (pkgVersion != semver) {
      stderrSink.writeln(
        'version: package.json version ($pkgVersion) != apps/ilchon_web/pubspec.yaml semver ($semver)',
      );
      return 1;
    }

    final changelog = changelogFile.readAsStringSync();
    final header = RegExp('^## \\[${RegExp.escape(semver)}\\](?:\\s|\$)', multiLine: true);
    if (!header.hasMatch(changelog)) {
      stderrSink.writeln('version: CHANGELOG.md is missing section "## [$semver]"');
      return 1;
    }

    stdoutSink.writeln('version: $pubspecVersion ok');
    return 0;
  }

  final (nextMajor, nextMinor, nextPatch, nextBuild) = switch (parsed.part) {
    'major' => (major + 1, 0, 0, 1),
    'minor' => (major, minor + 1, 0, 1),
    'patch' => (major, minor, patch + 1, 1),
    'build' => (major, minor, patch, build + 1),
    _ => throw StateError('unreachable'),
  };
  final nextSemver = '$nextMajor.$nextMinor.$nextPatch';
  final nextFull = '$nextSemver+$nextBuild';

  if (!_pubspecLinePattern.hasMatch(pubspecText)) {
    stderrSink.writeln('version: could not rewrite version line in ${pubspecFile.path}');
    return 1;
  }
  pubspecFile.writeAsStringSync(
    pubspecText.replaceFirstMapped(_pubspecLinePattern, (m) => '${m.group(1)}$nextFull${m.group(3)}'),
  );

  if (parsed.part != 'build') {
    final pkgRaw = packageJsonFile.readAsStringSync();
    if (!_packageJsonVersionPattern.hasMatch(pkgRaw)) {
      stderrSink.writeln('version: could not rewrite "version" in ${packageJsonFile.path}');
      return 1;
    }
    packageJsonFile.writeAsStringSync(
      pkgRaw.replaceFirstMapped(_packageJsonVersionPattern, (m) => '${m.group(1)}"$nextSemver"'),
    );

    final changelog = changelogFile.readAsStringSync();
    final header = RegExp('^## \\[${RegExp.escape(nextSemver)}\\](?:\\s|\$)', multiLine: true);
    if (!header.hasMatch(changelog)) {
      final date = (now ?? DateTime.now().toUtc()).toIso8601String().split('T').first;
      final section = '## [$nextSemver] - $date\n\n### Changed\n\n- Release $nextSemver.\n\n';
      final unreleased = RegExp(r'^## \[Unreleased\]\s*\n+', multiLine: true);
      final updated = unreleased.hasMatch(changelog)
          ? changelog.replaceFirstMapped(unreleased, (m) => '${m.group(0)}$section')
          : '$section$changelog';
      changelogFile.writeAsStringSync(updated);
    }
  }

  stdoutSink.writeln(nextFull);
  return 0;
}

({String command, String? part, String? root})? _parseArgs(List<String> args) {
  String? command;
  String? part;
  String? root;
  var i = 0;
  while (i < args.length) {
    final arg = args[i];
    if (arg == '--root') {
      if (i + 1 >= args.length) return null;
      root = args[i + 1];
      i += 2;
      continue;
    }
    if (arg == '--check' && command == null) {
      command = '--check';
      i++;
      continue;
    }
    if (arg == 'bump' && command == null && i + 1 < args.length) {
      final candidate = args[i + 1];
      if (!const {'major', 'minor', 'patch', 'build'}.contains(candidate)) return null;
      command = 'bump';
      part = candidate;
      i += 2;
      continue;
    }
    return null;
  }
  if (command == null) return null;
  return (command: command, part: part, root: root);
}

String _findRepoRoot(String start) {
  var dir = Directory(start).absolute;
  while (true) {
    if (File(p.join(dir.path, 'apps', 'ilchon_web', 'pubspec.yaml')).existsSync()) {
      return dir.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) return start;
    dir = parent;
  }
}
