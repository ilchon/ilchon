/// Compare the scenario IDs in a zone with literal Dart test names.
///
/// Run `dart run tool/check_parity.dart --zone <zone>|all`. Use `--zones <file>`,
/// `--tests <directory>`, and `--retired <file>` to override the default inputs.
/// The final line is `parity <zone> missing=<n>`. Missing tests, unexplained
/// retired IDs, and input errors cause exit code 1.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

void main(List<String> arguments) {
  exitCode = run(arguments);
}

/// Runs the command and returns its exit status. The sinks default to stdout and stderr.
int run(List<String> arguments, {StringSink? out, StringSink? err}) {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  var status = 0;
  final options = {
    '--zone': '',
    '--zones': 'spec/scenarios/zones.tsv',
    '--tests': 'packages/ilchon_core/test',
    '--retired': 'spec/scenarios/retired.tsv',
  };
  var missing = 0;
  try {
    for (var i = 0; i < arguments.length; i += 2) {
      final option = arguments[i];
      if (!options.containsKey(option) || i + 1 >= arguments.length || arguments[i + 1].startsWith('--')) {
        throw FormatException('invalid option or missing value for $option');
      }
      options[option] = arguments[i + 1];
    }

    final zone = options['--zone']!;
    if (zone.isEmpty) {
      throw const FormatException('--zone is required');
    }

    final scenarios = <String, List<String>>{};
    for (final line in File(options['--zones']!).readAsLinesSync()) {
      if (line.isEmpty) continue;
      final columns = line.split('\t');
      if (columns.length < 2 || columns[0].isEmpty || columns[1].isEmpty) {
        throw FormatException('invalid zone row: $line');
      }
      (scenarios[columns[1]] ??= []).add(columns[0]);
    }
    if (zone != 'all' && !scenarios.containsKey(zone)) {
      throw FormatException('unknown zone $zone');
    }

    if (zone == 'all' || zone == 'retired') {
      final retired = scenarios['retired'] ?? [];
      if (retired.isNotEmpty) {
        final file = File(options['--retired']!);
        final explained = file.existsSync()
            ? file.readAsLinesSync().map((line) => line.split('\t').first).toSet()
            : <String>{};
        for (final id in retired) {
          if (!explained.contains(id)) {
            stdoutSink.writeln('retired unexplained $id');
            status = 1;
          }
        }
      }
    }

    if (zone != 'retired') {
      final names = _testNames(Directory(options['--tests']!));
      final ids = zone == 'all'
          ? scenarios.entries.where((entry) => entry.key != 'retired').expand((entry) => entry.value)
          : scenarios[zone]!;
      missing = ids.where((id) => !names.contains(id)).length;
      if (missing != 0) status = 1;
    }
  } on FormatException catch (error) {
    stderrSink.writeln('ERROR ${error.message}');
    status = 1;
  } on FileSystemException catch (error) {
    stderrSink.writeln('ERROR $error');
    status = 1;
  }
  final zone = options['--zone']!;
  stdoutSink.writeln('parity ${zone.isEmpty ? '<zone>' : zone} missing=$missing');
  return status;
}

Set<String> _testNames(Directory root) {
  final visitor = _TestNames();
  if (root.existsSync()) {
    for (final entry in root.listSync(recursive: true, followLinks: false)) {
      if (entry is File && entry.path.endsWith('.dart')) {
        final result = parseString(content: entry.readAsStringSync(), path: entry.path, throwIfDiagnostics: false);
        result.unit.accept(visitor);
      }
    }
  }
  return visitor.names;
}

class _TestNames extends RecursiveAstVisitor<void> {
  static final _correctedSuffix = RegExp(r' \[corrected O-[0-9]+\](?![\s\S])');

  final names = <String>{};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final arguments = node.argumentList.arguments;
    if (node.methodName.name == 'test' && arguments.isNotEmpty) {
      final first = arguments.first;
      if (first is StringLiteral) {
        final name = first.stringValue;
        if (name != null) names.add(name.replaceFirst(_correctedSuffix, ''));
      }
    }
    super.visitMethodInvocation(node);
  }
}
