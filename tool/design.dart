/// Checks names in DTCG token files.
///
/// From the repository root:
///   dart run tool/design.dart check --tokens-dir path/to/tokens
///   dart run tool/design.dart self-test
///
/// Check reads the directory's .tokens.json files and exits 1 on a rule
/// failure. Self-test checks each bad fixture against the rule in its filename.
/// The remaining commands, including check without a directory, exit 2.
library;

import 'dart:convert';
import 'dart:io';

const _fixturePath = 'test/fixtures/design/bad/';
const _tokenSuffix = '.tokens.json';
const _rules = {
  'D-T2': 'token paths use valid segments and collections',
  'D-T3': 'Dart field names are distinct and not reserved',
};
const _dartCollections = {
  'color',
  'space',
  'radius',
  'size',
  'stroke',
  'elevation',
  'opacity',
  'type',
  'type-size',
  'motion',
};
const _collections = {..._dartCollections, 'palette', 'copy', 'sample'};
const _metadata = {r'$description', r'$type', r'$extensions', r'$deprecated', r'$extends'};
final _segment = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
final _startsWithDigit = RegExp(r'^[0-9]');
final _fixtureRule = RegExp(r'^(D-T[23])(?:-|\.tokens\.json$)');

// https://dart.dev/language/keywords distinguishes reserved words from
// contextual and built-in keywords that Dart permits as field names.
const _reserved = {
  'assert',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'default',
  'do',
  'else',
  'enum',
  'extends',
  'false',
  'final',
  'finally',
  'for',
  'if',
  'in',
  'is',
  'new',
  'null',
  'rethrow',
  'return',
  'super',
  'switch',
  'this',
  'throw',
  'true',
  'try',
  'var',
  'void',
  'while',
  'with',
};

void main(List<String> args) {
  try {
    exitCode = switch (args) {
      ['check', '--tokens-dir', final dir] => _report(_rules, _check(_tokenFiles(Directory(dir)))),
      ['self-test'] => _selfTest(),
      ['tokens' || 'check' || 'seed-compare' || 'figma-export' || 'review', ...] => _notImplemented(),
      _ => _usage(),
    };
  } on FileSystemException catch (error) {
    stderr.writeln('ERROR  ${error.path}: ${error.message}');
    exitCode = 2;
  } on FormatException catch (error) {
    stderr.writeln('ERROR  ${error.message}');
    exitCode = 2;
  }
}

int _notImplemented() {
  stdout.writeln('NOT IMPLEMENTED');
  return 2;
}

int _usage() {
  stderr.writeln('Usage: design.dart <check|self-test|tokens|seed-compare|figma-export|review>');
  return 2;
}

List<File> _tokenFiles(Directory directory) {
  final files = directory.listSync().whereType<File>().where((file) => file.path.endsWith(_tokenSuffix)).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    throw FormatException('${directory.path}: no $_tokenSuffix files');
  }
  return files;
}

Iterable<List<String>> _tokenPaths(Map<String, dynamic> group, List<String> path) sync* {
  if (group.containsKey(r'$value')) {
    yield path;
    return;
  }
  for (final entry in group.entries) {
    final child = entry.value;
    if (!_metadata.contains(entry.key) && child is Map<String, dynamic>) {
      yield* _tokenPaths(child, [...path, entry.key]);
    }
  }
}

String _fieldName(List<String> path) {
  final parts = path.skip(1).expand((segment) => segment.split('-'));
  final field = parts.first + parts.skip(1).map((part) => part[0].toUpperCase() + part.substring(1)).join();
  if (!_startsWithDigit.hasMatch(field)) return field;
  final collection = path.first.split('-');
  return collection.first + collection.skip(1).map((part) => part[0].toUpperCase() + part.substring(1)).join() + field;
}

Map<String, List<String>> _check(List<File> files) {
  final failures = <String, List<String>>{};
  final fields = <(String, String), String>{};
  final seen = <String>{};
  for (final file in files) {
    Object? document;
    try {
      document = jsonDecode(file.readAsStringSync());
    } on FormatException catch (error) {
      throw FormatException('${file.path}: ${error.message}');
    }
    if (document is! Map<String, dynamic>) {
      throw FormatException('${file.path}: expected a JSON object');
    }

    for (final path in _tokenPaths(document, const [])) {
      final name = path.join('/');
      if (path.length < 2 || !_collections.contains(path.first) || path.any((segment) => !_segment.hasMatch(segment))) {
        (failures['D-T2'] ??= []).add('${file.path}: invalid token path ${jsonEncode(name)}');
        continue;
      }
      if (!_dartCollections.contains(path.first) ||
          (path.first == 'type' && path[1] == 'style' && path.length > 2) ||
          !seen.add(name)) {
        continue;
      }
      final field = _fieldName(path);
      if (_reserved.contains(field)) {
        (failures['D-T3'] ??= []).add('$name maps to reserved Dart field $field');
      }
      final previous = fields.putIfAbsent((path.first, field), () => name);
      if (previous != name) {
        (failures['D-T3'] ??= []).add('$previous and $name both map to $field');
      }
    }
  }
  return failures;
}

int _selfTest() {
  final failures = <String>[];
  final covered = <String>{};
  for (final file in _tokenFiles(Directory.fromUri(Platform.script.resolve(_fixturePath)))) {
    final name = file.uri.pathSegments.last;
    final expected = _fixtureRule.firstMatch(name)?.group(1);
    final failed = _check([file]).keys;
    if (expected != null && failed.length == 1 && failed.single == expected) {
      covered.add(expected);
    } else {
      failures.add('$name: expected ${expected ?? 'a rule ID in the filename'}, got [${failed.join(', ')}]');
    }
  }
  for (final id in _rules.keys.where((id) => !covered.contains(id))) {
    failures.add('no bad sample confirmed $id');
  }
  return _report(
    const {'D-S1': 'bad samples raise exactly the expected rule ids'},
    {if (failures.isNotEmpty) 'D-S1': failures},
  );
}

int _report(Map<String, String> rules, Map<String, List<String>> failures) {
  for (final rule in rules.entries) {
    final reasons = failures[rule.key];
    if (reasons == null) {
      stdout.writeln('PASS  ${rule.key}  ${rule.value}');
    } else {
      stdout.writeln('FAIL  ${rule.key}  ${reasons.join('; ')}');
    }
  }
  stdout.writeln(failures.isEmpty ? 'ALL PASS' : '${failures.length} FAILED');
  return failures.isEmpty ? 0 : 1;
}
