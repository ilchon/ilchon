import 'dart:io';

import 'package:test/test.dart';

import '../check_parity.dart' as parity;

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

  List<String> expectParity(int code, String lastLine, {String zone = 'x'}) {
    final out = StringBuffer();
    final err = StringBuffer();
    final status = parity.run(
      ['--zones', zones.path, '--tests', '${fixture.path}/tests', '--retired', retired.path, '--zone', zone],
      out: out,
      err: err,
    );
    expect(status, code, reason: '$out\n$err');
    final lines = out.toString().trimRight().split('\n');
    expect(lines.last, lastLine);
    return lines;
  }

  test('parity missing one', () {
    zones.writeAsStringSync('S-A\tx\tengine\t\t\nS-B\tx\tspec\t\t\n');
    tests.writeAsStringSync("void main() { test('S-A', () {}); /* test('S-B', () {}); */ }");
    expectParity(1, 'parity x missing=1');
  });

  test('parity tail added', () {
    zones.writeAsStringSync("S-TWIN (A lower key's)\tx\tengine\t\t\n");
    tests.writeAsStringSync(r"""void main() { test('S-TWIN (A lower key\'s) [corrected O-21]', () {}); }""");
    expectParity(0, 'parity x missing=0');
  });

  test('parity one letter', () {
    zones.writeAsStringSync('LN-NEW-2\tvec:lnaddress\tspec\t\t\n');
    tests.writeAsStringSync('void main() { test("Ln-NEW-2", () {}); test("prefix LN-NEW-2", () {}); }');
    expectParity(1, 'parity vec:lnaddress missing=1', zone: 'vec:lnaddress');
  });

  test('parity corrected suffix', () {
    zones.writeAsStringSync('S-A\tx\tengine\t\t\nS-B\tx\tengine\t\t\nS-C\tx\tengine\t\t\n');
    tests.writeAsStringSync('''
void main() {
  test("S-A [corrected O-24]", () {});
  test("S-B [corrected O-21] [corrected O-24]", () {});
  test("S-C [corrected O-24] extra", () {});
}
''');
    expectParity(1, 'parity x missing=2');
  });

  test('parity retired skipped', () {
    zones.writeAsStringSync('S-A\tx\tspec\t\t\nS-B\tretired\tengine\t\t\n');
    tests.writeAsStringSync('void main() { test("S-A", () {}); }');

    final lines = expectParity(1, 'parity all missing=0', zone: 'all');
    expect(lines, contains('retired unexplained S-B'));

    retired.writeAsStringSync('S-B\tO-21\n');
    expectParity(0, 'parity all missing=0', zone: 'all');
    expectParity(0, 'parity retired missing=0', zone: 'retired');
  });
}
