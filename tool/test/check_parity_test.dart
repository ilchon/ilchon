import 'dart:io';

import 'package:test/test.dart';

void main() {
  late Directory fixture;
  late File zones;
  late File retired;
  late File tests;

  setUp(() {
    fixture = Directory.systemTemp.createTempSync('check_parity_');
    addTearDown(() => fixture.deleteSync(recursive: true));
    zones = File('${fixture.path}/zones.tsv');
    retired = File('${fixture.path}/retired.tsv')..writeAsStringSync('');
    tests = File('${fixture.path}/tests/nested/scenarios_test.dart')..createSync(recursive: true);
  });

  Future<ProcessResult> run({String zone = 'x'}) {
    return Process.run(Platform.resolvedExecutable, [
      'tool/check_parity.dart',
      '--zones',
      zones.path,
      '--tests',
      '${fixture.path}/tests',
      '--retired',
      retired.path,
      '--zone',
      zone,
    ]);
  }

  void expectParity(ProcessResult result, int code, String lastLine) {
    expect(result.exitCode, code, reason: '${result.stdout}\n${result.stderr}');
    expect((result.stdout as String).trimRight().split('\n').last, lastLine);
  }

  test('parity missing one', () async {
    zones.writeAsStringSync('S-A\tx\tengine\t\t\nS-B\tx\tspec\t\t\n');
    tests.writeAsStringSync("void main() { test('S-A', () {}); /* test('S-B', () {}); */ }");
    expectParity(await run(), 1, 'parity x missing=1');
  });

  test('parity tail added', () async {
    zones.writeAsStringSync("S-TWIN (A lower key's)\tx\tengine\t\t\n");
    tests.writeAsStringSync(r"""void main() { test('S-TWIN (A lower key\'s) [corrected O-21]', () {}); }""");
    expectParity(await run(), 0, 'parity x missing=0');
  });

  test('parity one letter', () async {
    zones.writeAsStringSync('LN-NEW-2\tvec:lnaddress\tspec\t\t\n');
    tests.writeAsStringSync('void main() { test("Ln-NEW-2", () {}); test("prefix LN-NEW-2", () {}); }');
    expectParity(await run(zone: 'vec:lnaddress'), 1, 'parity vec:lnaddress missing=1');
  });

  test('parity corrected suffix', () async {
    zones.writeAsStringSync('S-A\tx\tengine\t\t\nS-B\tx\tengine\t\t\nS-C\tx\tengine\t\t\n');
    tests.writeAsStringSync('''
void main() {
  test("S-A [corrected O-24]", () {});
  test("S-B [corrected O-21] [corrected O-24]", () {});
  test("S-C [corrected O-24] extra", () {});
}
''');
    expectParity(await run(), 1, 'parity x missing=2');
  });

  test('parity retired skipped', () async {
    zones.writeAsStringSync('S-A\tx\tspec\t\t\nS-B\tretired\tengine\t\t\n');
    tests.writeAsStringSync('void main() { test("S-A", () {}); }');

    final unexplained = await run(zone: 'all');
    expectParity(unexplained, 1, 'parity all missing=0');
    expect((unexplained.stdout as String).split('\n'), contains('retired unexplained S-B'));

    retired.writeAsStringSync('S-B\tO-21\n');
    expectParity(await run(zone: 'all'), 0, 'parity all missing=0');
    expectParity(await run(zone: 'retired'), 0, 'parity retired missing=0');
  });
}
