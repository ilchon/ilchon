@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _logo = 'brand/ilchon-mark.svg';

void _checkShell(String directory) {
  final html = File('$directory/index.html').readAsStringSync();
  expect(File('$directory/$_logo').existsSync(), isTrue);
  expect(html, contains('<div id="boot" aria-hidden="true"><img src="/$_logo" alt=""></div>'));
  expect(RegExp(r'<script\b[^>]*>').allMatches(html).map((m) => m[0]), [
    '<script src="core_js.js" defer>',
    '<script src="flutter_bootstrap.js" defer>',
  ]);
  expect(html, isNot(matches(RegExp(r'\son\w+\s*=', caseSensitive: false))));
}

void _checkWorker(File worker) {
  final text = worker.readAsStringSync().split('const SW_MANIFEST = ').last.split(';').first;
  final manifest = jsonDecode(text) as Map<String, dynamic>;
  final install = (manifest['install'] as List).cast<Map<String, dynamic>>();
  expect(install.where((file) => (file['url'] as String).startsWith('brand/')), [
    {'url': _logo, 'urlHashed': false},
  ]);
}

void main() {
  final app = Directory('apps/ilchon_web').existsSync() ? 'apps/ilchon_web' : '.';
  test('the boot logo is available before the deferred scripts and is the only brand file cached', () async {
    _checkShell('$app/web');
    final dir = Directory.systemTemp.createTempSync('boot_splash');
    addTearDown(() => dir.deleteSync(recursive: true));
    final manifest = File('${dir.path}/precache_manifest.json')
      ..writeAsStringSync(
        jsonEncode({
          'version': 1,
          'entries': [
            for (final path in [_logo, 'brand/ilchon-wordmark.svg'])
              {'url': path, 'hash': '11223344', 'urlHashed': false},
          ],
        }),
      );
    final worker = File('$app/web/sw.js').copySync('${dir.path}/sw.js');
    final result = await Process.run('bash', [
      'tool/pinned.sh',
      'dart',
      'run',
      'tool/sw_manifest.dart',
      '--manifest',
      manifest.path,
      '--out',
      worker.path,
    ], workingDirectory: '$app/../..');
    expect(result.exitCode, 0, reason: result.stderr.toString());
    _checkWorker(worker);
  });

  if (const bool.fromEnvironment('CHECK_WEB_BUILD')) {
    test('the release shell and installed worker use the same boot logo', () {
      _checkShell('$app/build/web');
      _checkWorker(File('$app/build/web/sw.js'));
    });
  }

  test('every web entrypoint dismisses the boot splash on first frame', () {
    final entrypoints =
        Directory('$app/lib')
            .listSync()
            .whereType<File>()
            .where((file) => file.uri.pathSegments.last.startsWith('main') && file.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    expect(entrypoints.length, greaterThanOrEqualTo(2));
    for (final file in entrypoints) {
      expect(
        file.readAsStringSync(),
        contains('onFirstFrame: dismissBootSplash'),
        reason: '${file.path} must dismiss #boot on first frame',
      );
    }
  });
}
