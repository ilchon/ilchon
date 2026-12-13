import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';

Future<ProcessResult> check(String path) =>
    Process.run(Platform.resolvedExecutable, ['tool/check_web_build.dart', path]);

void expectStatus(ProcessResult result, int code, String dev, String relays) {
  expect(result.exitCode, code, reason: '${result.stdout}\n${result.stderr}');
  expect((result.stdout as String).trim().split('\n'), ['$dev web:no-dev-markers', '$relays web:no-test-relays']);
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('web-build-test-');
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test('missing and empty directories fail', () async {
    expect((await check('${dir.path}/missing')).exitCode, isNot(0));
    expect((await check(dir.path)).exitCode, isNot(0));
  });

  test('clean nested output and case variants pass', () async {
    final nested = await Directory('${dir.path}/assets').create();
    await File('${nested.path}/app.js')
        .writeAsString('ILCHON_TEST NoLOCK __IlchonTest ilchon_build=dev Ilchon_Test_Relays DEV.TEST');
    expectStatus(await check(dir.path), 0, 'PASS', 'PASS');
  });

  test('web:no-dev-markers and web:no-test-relays fail independently', () async {
    const root = 'tool/test/fixtures/web';
    expectStatus(await check('$root/no-dev-markers/bad'), 1, 'FAIL', 'PASS');
    expectStatus(await check('$root/no-test-relays/bad'), 1, 'PASS', 'FAIL');
  });

  final cases = <(String, bool)>[
    ('ilchon_test', true),
    ('nolock', true),
    ('NoLock', true),
    ('__ilchonTest', true),
    ('ILCHON_BUILD=dev', true),
    ('ILCHON_TEST_RELAYS', false),
    ('dev.test', false),
  ];
  for (final (marker, isDev) in cases) {
    for (final utf16 in [false, true]) {
      test('$marker in nested ${utf16 ? 'UTF-16LE' : 'UTF-8'} binary', () async {
        final nested = await Directory('${dir.path}/assets/nested').create(recursive: true);
        final bytes = utf16 ? marker.codeUnits.expand((unit) => [unit & 0xff, unit >> 8]).toList() : marker.codeUnits;
        await File('${nested.path}/app.wasm').writeAsBytes([0xff, 0x00, ...bytes, 0xff]);
        expectStatus(await check(dir.path), 1, isDev ? 'FAIL' : 'PASS', isDev ? 'PASS' : 'FAIL');
      });
    }
  }

  test('finds a marker crossing a 64 KiB boundary', () async {
    final bytes = Uint8List(65536 - 4 + 'ilchon_test'.length);
    bytes.setRange(65536 - 4, bytes.length, 'ilchon_test'.codeUnits);
    await File('${dir.path}/large.bin').writeAsBytes(bytes);
    expectStatus(await check(dir.path), 1, 'FAIL', 'PASS');
  });
}
