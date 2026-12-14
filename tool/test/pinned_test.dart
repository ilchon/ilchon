import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Runs `bash tool/pinned.sh [args]` from the repository root with only [env] (plus a bare PATH) set.
Future<ProcessResult> pinned(List<String> args, Map<String, String> env) {
  return Process.run(
    '/bin/bash',
    ['tool/pinned.sh', ...args],
    environment: {'HOME': '/nonexistent', 'PATH': '/usr/bin:/bin', ...env},
    includeParentEnvironment: false,
  );
}

/// A folder holding an executable [name] that prints [output], removed after the test.
Directory fakeTool(String name, String output) {
  final dir = Directory.systemTemp.createTempSync('pinned_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File(p.join(dir.path, name))
    ..createSync(recursive: true)
    ..writeAsStringSync('#!/bin/sh\necho $output\n');
  Process.runSync('chmod', ['+x', file.path]);
  return dir;
}

void main() {
  test('pinned: ILCHON_DART is the Dart that runs', () async {
    final dir = fakeTool('dart', 'fake-dart-ran');
    final r = await pinned(['dart'], {'ILCHON_DART': p.join(dir.path, 'dart')});
    expect(r.exitCode, 0);
    expect(r.stdout, contains('fake-dart-ran'));
  });

  test('pinned: ILCHON_FLUTTER_ROOT supplies flutter and its Dart', () async {
    final dir = fakeTool('bin/flutter', 'fake-flutter-ran');
    final r = await pinned(['flutter', '--version'], {'ILCHON_FLUTTER_ROOT': dir.path});
    expect(r.exitCode, 0);
    expect(r.stdout, contains('fake-flutter-ran'));

    final sdk = fakeTool('bin/cache/dart-sdk/bin/dart', 'fake-sdk-dart-ran');
    final d = await pinned(['dart'], {'ILCHON_FLUTTER_ROOT': sdk.path});
    expect(d.exitCode, 0);
    expect(d.stdout, contains('fake-sdk-dart-ran'));
  });

  test('pinned: a missing Dart exits 127 and says what to install', () async {
    final r = await pinned(['dart', '--version'], {});
    expect(r.exitCode, 127);
    expect(r.stderr, contains('no Dart SDK'));
  });

  test('pinned: an ILCHON_DART that is not executable exits 127 and does not fall through', () async {
    final other = fakeTool('dart', 'fallback-dart-ran');
    final plain = File(p.join(other.path, 'plain'))..writeAsStringSync('not a program');
    final r = await pinned(
      ['dart', '--version'],
      {'ILCHON_DART': plain.path, 'ILCHON_FLUTTER_ROOT': other.path, 'PATH': '${other.path}:/usr/bin:/bin'},
    );
    expect(r.exitCode, 127);
    expect(r.stderr, contains('ILCHON_DART is not executable'));
    expect(r.stdout, isNot(contains('fallback-dart-ran')));
  });

  test('pinned: a missing Flutter exits 127', () async {
    final r = await pinned(['flutter'], {});
    expect(r.exitCode, 127);
    expect(r.stderr, contains('no Flutter SDK'));
  });

  test('pinned: an unknown tool exits 64', () async {
    final r = await pinned(['nosuchtool'], {});
    expect(r.exitCode, 64);
  });

  test('pinned: chrome --print-path prints ILCHON_CHROME alone', () async {
    final dir = fakeTool('chrome', 'fake-chrome-ran');
    final path = p.join(dir.path, 'chrome');
    final r = await pinned(['chrome', '--print-path'], {'ILCHON_CHROME': path});
    expect(r.exitCode, 0);
    expect(r.stdout, '$path\n');
  });

  test('pinned: no Chrome exits 127', () async {
    // The default env has no browser on PATH, no ILCHON_CHROME and a HOME without apps. The macOS location is an
    // absolute path that cannot be hidden by the environment, so it is only checked where it does not exist.
    const mac = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
    final bare = Directory.systemTemp.createTempSync('pinned_path');
    addTearDown(() => bare.deleteSync(recursive: true));
    for (final t in ['sed', 'dirname']) {
      Link(p.join(bare.path, t)).createSync('/usr/bin/$t');
    }
    final r = await pinned(
      ['chrome', '--print-path'],
      {'ILCHON_CHROME': '/nonexistent/chrome', 'HOME': bare.path, 'PATH': bare.path},
    );
    if (File(mac).existsSync()) {
      expect(r.exitCode, 0);
      expect(r.stdout, '$mac\n');
      return;
    }
    expect(r.exitCode, 127);
    expect(r.stderr, contains('no Chrome'));
  });

  group('deploy web version defines', () {
    /// Creates an isolated workspace copy with stub flutter, dart, font and MDK assets.
    Directory setupDeployWorkspace({required bool withGit}) {
      final raw = Directory.systemTemp.createTempSync('pinned_deploy_test');
      final root = Directory(raw.resolveSymbolicLinksSync());
      addTearDown(() => root.deleteSync(recursive: true));

      Directory(p.join(root.path, 'tool')).createSync(recursive: true);
      File('tool/pinned.sh').copySync(p.join(root.path, 'tool/pinned.sh'));
      final fontsScript = File(p.join(root.path, 'tool/stage_fallback_fonts.sh'))
        ..writeAsStringSync('#!/bin/sh\nmkdir -p "\$1"\n');
      Process.runSync('chmod', ['+x', fontsScript.path]);

      final webDir = Directory(p.join(root.path, 'apps/ilchon_web/web'))..createSync(recursive: true);
      File(p.join(root.path, 'apps/ilchon_web/pubspec.yaml'))
          .writeAsStringSync('name: ilchon_web\nversion: 0.1.0+42 # release\n');
      File(p.join(webDir.path, 'core_js.js')).writeAsStringSync('console.log("core");\n');

      final mdkRelease = Directory(p.join(root.path, 'mdk-dist/release'))..createSync(recursive: true);
      File(p.join(mdkRelease.path, 'ilchon_mdk_wasm.js')).writeAsStringSync('js');
      File(p.join(mdkRelease.path, 'ilchon_mdk_wasm_bg.wasm')).writeAsStringSync('wasm');

      final sdk = Directory(p.join(root.path, 'sdk'))..createSync(recursive: true);
      final flutter = File(p.join(sdk.path, 'bin/flutter'))
        ..createSync(recursive: true)
        ..writeAsStringSync('#!/bin/sh\nprintf "%s\\n" "\$@" > "\$PINNED_ARGS_FILE"\n');
      final dart = File(p.join(sdk.path, 'bin/dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync('#!/bin/sh\nexit 0\n');
      Process.runSync('chmod', ['+x', flutter.path, dart.path]);

      if (withGit) {
        final init = Process.runSync('git', ['init'], workingDirectory: root.path);
        if (init.exitCode != 0) throw StateError('git init failed: ${init.stderr}');
        final commit = Process.runSync('git', [
          '-c',
          'user.name=test',
          '-c',
          'user.email=noreply@github.com',
          'commit',
          '--allow-empty',
          '-m',
          'init',
        ], workingDirectory: root.path);
        if (commit.exitCode != 0) throw StateError('git commit failed: ${commit.stderr}');
      }
      return root;
    }

    Future<(ProcessResult, List<String>)> runDeploy(Directory root, List<String> flutterArgs) async {
      final argsFile = File(p.join(root.path, 'flutter_args.txt'));
      final res = await Process.run(
        '/bin/bash',
        [p.join(root.path, 'tool/pinned.sh'), 'flutter', ...flutterArgs],
        workingDirectory: p.join(root.path, 'apps/ilchon_web'),
        environment: {
          'HOME': '/nonexistent',
          'PATH': '/usr/bin:/bin',
          'ILCHON_FLUTTER_ROOT': p.join(root.path, 'sdk'),
          'ILCHON_DART': p.join(root.path, 'sdk/bin/dart'),
          'MDK_FACADE_DIST': p.join(root.path, 'mdk-dist'),
          'PINNED_ARGS_FILE': argsFile.path,
        },
        includeParentEnvironment: false,
      );
      final lines = argsFile.existsSync() ? argsFile.readAsLinesSync() : const <String>[];
      return (res, lines);
    }

    test('injects ILCHON_VERSION from pubspec.yaml and ILCHON_COMMIT from git', () async {
      final root = setupDeployWorkspace(withGit: true);
      final sha = (Process.runSync('git', ['-C', root.path, 'rev-parse', '--short', 'HEAD']).stdout as String).trim();

      final (res, args) = await runDeploy(root, [
        'build',
        'web',
        '--release',
        '--wasm',
        '--dart-define=ILCHON_BUILD=deploy',
      ]);
      expect(res.exitCode, 0, reason: '${res.stderr}');
      expect(args, contains('--dart-define=ILCHON_VERSION=0.1.0'));
      expect(args, contains('--dart-define=ILCHON_BUILD_NUMBER=42'));
      expect(args, contains('--dart-define=ILCHON_COMMIT=$sha'));
    });

    test('preserves explicit ILCHON_VERSION, ILCHON_BUILD_NUMBER, and ILCHON_COMMIT without duplication', () async {
      final root = setupDeployWorkspace(withGit: true);
      final (res, args) = await runDeploy(root, [
        'build',
        'web',
        '--dart-define=ILCHON_VERSION=9.9.9',
        '--dart-define=ILCHON_BUILD_NUMBER=99',
        '--dart-define',
        'ILCHON_COMMIT=deadbee',
      ]);
      expect(res.exitCode, 0, reason: '${res.stderr}');
      expect(args.where((a) => a.startsWith('ILCHON_VERSION=') || a.startsWith('--dart-define=ILCHON_VERSION=')), [
        '--dart-define=ILCHON_VERSION=9.9.9',
      ]);
      expect(
        args.where((a) => a.startsWith('ILCHON_BUILD_NUMBER=') || a.startsWith('--dart-define=ILCHON_BUILD_NUMBER=')),
        ['--dart-define=ILCHON_BUILD_NUMBER=99'],
      );
      expect(args.where((a) => a.startsWith('ILCHON_COMMIT=') || a.startsWith('--dart-define=ILCHON_COMMIT=')), [
        'ILCHON_COMMIT=deadbee',
      ]);
    });

    test('injects ILCHON_VERSION and ILCHON_BUILD_NUMBER and omits ILCHON_COMMIT when git history is absent', () async {
      final root = setupDeployWorkspace(withGit: false);
      final (res, args) = await runDeploy(root, ['build', 'web', '--release']);
      expect(res.exitCode, 0, reason: '${res.stderr}');
      expect(args, contains('--dart-define=ILCHON_VERSION=0.1.0'));
      expect(args, contains('--dart-define=ILCHON_BUILD_NUMBER=42'));
      expect(args.any((a) => a.contains('ILCHON_COMMIT')), isFalse);
    });

    test('does not inject ILCHON_BUILD_NUMBER from pubspec when caller overrides ILCHON_VERSION alone', () async {
      final root = setupDeployWorkspace(withGit: true);
      final (res, args) = await runDeploy(root, ['build', 'web', '--release', '--dart-define=ILCHON_VERSION=9.9.9']);
      expect(res.exitCode, 0, reason: '${res.stderr}');
      expect(args, contains('--dart-define=ILCHON_VERSION=9.9.9'));
      expect(args.any((a) => a.contains('ILCHON_BUILD_NUMBER')), isFalse);
    });
  });
}
