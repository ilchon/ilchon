import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../version.dart';

Directory _fixture({
  String pubspecVersion = '0.2.0+1',
  String packageVersion = '0.2.0',
  String changelog = '# Changelog\n\n## [Unreleased]\n\n## [0.2.0] - 2026-12-15\n\n- Release.\n',
}) {
  final root = Directory.systemTemp.createTempSync('version_test');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'apps', 'ilchon_web', 'pubspec.yaml'))
    ..createSync(recursive: true)
    ..writeAsStringSync('name: ilchon_web\nversion: $pubspecVersion\n');
  File(p.join(root.path, 'package.json'))
      .writeAsStringSync('{\n  "name": "ilchon",\n  "version": "$packageVersion"\n}\n');
  File(p.join(root.path, 'CHANGELOG.md')).writeAsStringSync(changelog);
  return root;
}

void main() {
  test('--check succeeds when pubspec, package.json, and CHANGELOG match', () {
    final root = _fixture();
    final out = StringBuffer();
    final err = StringBuffer();
    final code = runVersionCli(['--check', '--root', root.path], out: out, err: err);
    expect(code, 0, reason: '$err');
    expect(out.toString().trim(), 'version: 0.2.0+1 ok');
  });

  test('--check fails without +build suffix, on package.json mismatch, or missing changelog', () {
    final out = StringBuffer();
    final err = StringBuffer();

    final noBuild = _fixture(pubspecVersion: '0.2.0');
    expect(runVersionCli(['--check', '--root', noBuild.path], out: out, err: err), 1);
    expect(err.toString(), contains('MAJOR.MINOR.PATCH+BUILD'));

    err.clear();
    final mismatch = _fixture(pubspecVersion: '0.2.0+1', packageVersion: '0.1.0');
    expect(runVersionCli(['--check', '--root', mismatch.path], out: out, err: err), 1);
    expect(err.toString(), contains('package.json version'));

    err.clear();
    final missingChangelog = _fixture(changelog: '# Changelog\n\n## [Unreleased]\n');
    expect(runVersionCli(['--check', '--root', missingChangelog.path], out: out, err: err), 1);
    expect(err.toString(), contains('CHANGELOG.md'));
  });

  test('bump build increments build number only and keeps package.json semver', () {
    final root = _fixture();
    final out = StringBuffer();
    final err = StringBuffer();
    final code = runVersionCli(['bump', 'build', '--root', root.path], out: out, err: err);
    expect(code, 0, reason: '$err');
    expect(out.toString().trim(), '0.2.0+2');
    expect(
      File(p.join(root.path, 'apps', 'ilchon_web', 'pubspec.yaml')).readAsStringSync(),
      contains('version: 0.2.0+2'),
    );
    expect(File(p.join(root.path, 'package.json')).readAsStringSync(), contains('"version": "0.2.0"'));
    expect(runVersionCli(['--check', '--root', root.path], out: out, err: err), 0);
  });

  test('bump patch, minor, and major update semver, reset build to 1, and update CHANGELOG', () {
    final root = _fixture(
      pubspecVersion: '0.2.3+5',
      packageVersion: '0.2.3',
      changelog: '# Changelog\n\n## [Unreleased]\n\n## [0.2.3] - 2026-12-15\n',
    );
    final now = DateTime.utc(2026, 12, 16);
    final out = StringBuffer();
    final err = StringBuffer();

    expect(runVersionCli(['bump', 'patch', '--root', root.path], out: out, err: err, now: now), 0);
    expect(out.toString().trim(), '0.2.4+1');
    expect(runVersionCli(['--check', '--root', root.path], out: out, err: err), 0);

    out.clear();
    expect(runVersionCli(['bump', 'minor', '--root', root.path], out: out, err: err, now: now), 0);
    expect(out.toString().trim(), '0.3.0+1');
    expect(runVersionCli(['--check', '--root', root.path], out: out, err: err), 0);

    out.clear();
    expect(runVersionCli(['bump', 'major', '--root', root.path], out: out, err: err, now: now), 0);
    expect(out.toString().trim(), '1.0.0+1');
    expect(runVersionCli(['--check', '--root', root.path], out: out, err: err), 0);
  });
}
