/// Runs the MDK host VM tests and checks the declared specification-to-test mapping.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

typedef _Coverage = ({String id, String name, String file});
typedef _Test = ({String name, int suite});

Future<void> main() async {
  final rows = <_Coverage>[];
  final unverified = <String>{};
  for (final line in File('spec/mdk/host_rows.txt').readAsLinesSync()) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final columns = line.split('\t');
    if (columns.length != 4) throw FormatException('Invalid host test row: $line');
    final [id, status, name, file] = columns;
    if (status == '시험 있음') {
      rows.add((id: id, name: name, file: file));
    } else if (status.startsWith('미검증')) {
      unverified.add(id);
    } else {
      throw FormatException('Invalid host test status: $id');
    }
  }
  if (rows.isEmpty) throw const FormatException('No declared host tests');

  final result = await Process.run(Platform.resolvedExecutable, [
    'test',
    '--reporter=json',
    '--concurrency=2',
    'packages/ilchon_marmot_host/test',
  ]);
  if ((result.stderr as String).isNotEmpty) stderr.write(result.stderr);
  final suites = <int, String>{};
  final tests = <int, _Test>{};
  final passes = <int>{};
  final failures = <(int, String)>[];
  var completed = false;
  for (final line in const LineSplitter().convert(result.stdout as String)) {
    Object? event;
    try {
      event = jsonDecode(line);
    } on FormatException {
      if (result.exitCode == 0) rethrow;
      stderr.writeln(line);
      continue;
    }
    switch (event) {
      case {'type': 'suite', 'suite': {'id': final int id, 'path': final String file}}:
        suites[id] = p.normalize(p.relative(file));
      case {'type': 'testStart', 'test': {'id': final int id, 'name': final String name, 'suiteID': final int suite}}:
        tests[id] = (name: name, suite: suite);
      case {'type': 'testDone', 'testID': final int id, 'result': 'success', 'skipped': false, 'hidden': false}:
        passes.add(id);
      case {'type': 'error', 'testID': final int id, 'error': final String message}:
        failures.add((id, message));
      case {'type': 'done', 'success': true}:
        completed = true;
    }
  }

  if (result.exitCode != 0) {
    for (final (id, message) in failures) {
      final test = tests[id];
      stderr.writeln('${suites[test?.suite]}: ${test?.name}');
      stderr.writeln(message);
    }
    exitCode = result.exitCode;
    return;
  }

  final byFile = <String, List<String>>{};
  for (final id in passes) {
    final test = tests[id]!;
    final file = suites[test.suite]!;
    (byFile[file] ??= []).add(test.name);
  }
  var invalid = 0;
  for (final row in rows) {
    final matches = byFile[p.normalize(row.file)]?.where((name) => name == row.name || name.endsWith(' ${row.name}'));
    if (matches?.length == 1) continue;
    stderr.writeln('${row.file}: ${row.id} expected one passing test named "${row.name}"');
    invalid++;
  }
  stdout.writeln(
    '${passes.length} host tests passed; ${rows.length - invalid}/${rows.length} declared mappings verified',
  );
  if (unverified.isNotEmpty) stdout.writeln('Declared outside host coverage: ${unverified.join(', ')}');
  if (!completed || invalid != 0) exitCode = 1;
}
