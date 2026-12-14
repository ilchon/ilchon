/// Validates DTCG token files and generates Dart design tokens.
///
/// From the repository root:
///   dart run tool/design.dart check [--tokens-dir path/to/tokens] [--only prefix]
///   dart run tool/design.dart self-test
///   dart run tool/design.dart tokens [--tokens-dir path/to/tokens] [--out path/to/tokens.g.dart]
///   dart run tool/design.dart seed-compare src/ui/tokens.css
///
/// Check reads the directory's .tokens.json files and exits 1 on a rule
/// failure. Self-test checks each bad fixture against the rule in its filename.
/// Tokens writes the generated Dart file after every rule passes.
/// See design/tokens/README.md for the seed comparison.
library;

import 'dart:convert';
import 'dart:io';

const _fixturePath = 'test/fixtures/design/bad/';
const _defaultTokens = 'design/tokens';
const _defaultOut = 'packages/ilchon_design/lib/src/tokens/tokens.g.dart';
const _tokenSuffix = '.tokens.json';

const _rules = {
  'D-T1': 'manifest lists every token file with a version',
  'D-T2': 'token paths use valid segments and collections',
  'D-T3': 'Dart field names are distinct and not reserved',
  'D-T4': r'token $type is present and allowed for its collection',
  'D-T5': 'dimension and duration units use px and ms',
  'D-T6': 'aliases resolve without missing targets, cycles, or type mismatches',
  'D-T7': 'token values are well-formed and within valid bounds',
  'D-T8': 'semantic colors alias palette and modes share the same keys',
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

const _collectionClasses = [
  ('color', 'IlchonColors'),
  ('space', 'IlchonSpace'),
  ('radius', 'IlchonRadius'),
  ('size', 'IlchonSize'),
  ('stroke', 'IlchonStroke'),
  ('elevation', 'IlchonElevation'),
  ('opacity', 'IlchonOpacity'),
  ('type', 'IlchonType'),
  ('type-size', 'IlchonTypeSize'),
  ('motion', 'IlchonMotion'),
];

const _knownTypes = {'color', 'dimension', 'number', 'fontFamily', 'duration', 'cubicBezier', 'string'};

const _metadata = {r'$description', r'$type', r'$extensions', r'$deprecated', r'$extends'};
final _segment = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
final _startsWithDigit = RegExp(r'^[0-9]');
final _fixtureRule = RegExp(r'^(D-T[2-8])(?:-|\.tokens\.json$)');
final _aliasPattern = RegExp(r'^\{([a-z0-9]+(?:-[a-z0-9]+)*(?:\.[a-z0-9]+(?:-[a-z0-9]+)*)+)\}$');
final _hexPattern = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
final _cubicBezierString = RegExp(r'^cubic-bezier\(\s*([^,\s]+)\s*,\s*([^,\s]+)\s*,\s*([^,\s]+)\s*,\s*([^,\s]+)\s*\)$');
final _naturalChunk = RegExp(r'(\d+|\D+)');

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

class _TokenEntry {
  _TokenEntry({
    required this.file,
    required this.fileName,
    required this.fileCollection,
    required this.mode,
    required this.path,
    required this.type,
    required this.value,
    required this.description,
  });

  final File file;
  final String fileName;
  final String? fileCollection;
  final String? mode;
  final List<String> path;
  final String? type;
  final Object? value;
  final String? description;

  String get name => path.join('/');
  String get collection => path.first;
  bool get isTypeStyle => path.length > 2 && path.first == 'type' && path[1] == 'style';
  String get lookupKey => (collection == 'type' || collection == 'type-size') && mode != null ? '$name@$mode' : name;
}

class _CheckResult {
  _CheckResult({required this.failures, required this.entries, required this.byKey, required this.figmaVersion});

  final Map<String, List<String>> failures;
  final List<_TokenEntry> entries;
  final Map<String, _TokenEntry> byKey;
  final String? figmaVersion;
}

void main(List<String> args) {
  try {
    exitCode = switch (args) {
      ['check', ...final options] => _checkCommand(options),
      ['tokens', ...final options] => _tokensCommand(options),
      ['seed-compare', final css] => _seedCompare(File(css)),
      ['self-test'] => _selfTest(),
      ['figma-export' || 'review', ...] => _notImplemented(),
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

String _fieldName(List<String> path) {
  final parts = path.skip(1).expand((segment) => segment.split('-'));
  final field = parts.first + parts.skip(1).map((part) => part[0].toUpperCase() + part.substring(1)).join();
  if (!_startsWithDigit.hasMatch(field)) return field;
  final collection = path.first.split('-');
  return collection.first + collection.skip(1).map((part) => part[0].toUpperCase() + part.substring(1)).join() + field;
}

Map<String, dynamic> _readJsonObject(File file) {
  Object? document;
  try {
    document = jsonDecode(file.readAsStringSync());
  } on FormatException catch (error) {
    throw FormatException('${file.path}: ${error.message}');
  }
  if (document is! Map<String, dynamic>) {
    throw FormatException('${file.path}: expected a JSON object');
  }
  return document;
}

(String?, String?) _parseFileName(String fileName) {
  if (!fileName.endsWith(_tokenSuffix)) return (null, null);
  final stem = fileName.substring(0, fileName.length - _tokenSuffix.length);
  final dot = stem.indexOf('.');
  if (dot <= 0 || dot >= stem.length - 1 || stem.substring(dot + 1).contains('.')) {
    return (null, null);
  }
  return (stem.substring(0, dot), stem.substring(dot + 1));
}

Iterable<_TokenEntry> _readTokenEntries(File file) sync* {
  final document = _readJsonObject(file);
  final fileName = file.uri.pathSegments.last;
  final (fileCollection, mode) = _parseFileName(fileName);
  yield* _walkGroup(
    document,
    const [],
    file: file,
    fileName: fileName,
    fileCollection: fileCollection,
    mode: mode,
    inheritedType: null,
  );
}

Iterable<_TokenEntry> _walkGroup(
  Map<String, dynamic> group,
  List<String> path, {
  required File file,
  required String fileName,
  required String? fileCollection,
  required String? mode,
  required String? inheritedType,
}) sync* {
  final hasOwnType = group.containsKey(r'$type');
  final ownType = group[r'$type'];
  final currentType = ownType is String ? ownType : inheritedType;
  if (group.containsKey(r'$value')) {
    final rawDescription = group[r'$description'];
    yield _TokenEntry(
      file: file,
      fileName: fileName,
      fileCollection: fileCollection,
      mode: mode,
      path: path,
      type: hasOwnType ? (ownType is String ? ownType : '') : inheritedType,
      value: group[r'$value'],
      description: rawDescription is String && rawDescription.trim().isNotEmpty ? rawDescription.trim() : null,
    );
    return;
  }
  for (final entry in group.entries) {
    final child = entry.value;
    if (!_metadata.contains(entry.key) && child is Map<String, dynamic>) {
      yield* _walkGroup(
        child,
        [...path, entry.key],
        file: file,
        fileName: fileName,
        fileCollection: fileCollection,
        mode: mode,
        inheritedType: currentType,
      );
    }
  }
}

bool _typeAllowedForToken(_TokenEntry entry) {
  final type = entry.type;
  if (type == null || !_knownTypes.contains(type)) return false;
  return switch (entry.collection) {
    'palette' || 'color' => type == 'color',
    'space' || 'radius' || 'size' || 'stroke' || 'type-size' => type == 'dimension',
    'elevation' => type == 'dimension' || type == 'color',
    'opacity' => type == 'number',
    'type' =>
      type == 'fontFamily' ||
          type == 'number' ||
          (entry.isTypeStyle && entry.path.length == 4 && entry.path[3] == 'size' && type == 'dimension'),
    'motion' =>
      type == 'duration' ||
          type == 'cubicBezier' ||
          (entry.path.length >= 3 && entry.path[1] == 'duration' && type == 'number') ||
          (entry.path.length >= 3 && entry.path[1] == 'easing' && type == 'string'),
    'copy' || 'sample' => type == 'string',
    _ => false,
  };
}

bool _looksLikeAlias(_TokenEntry entry) {
  final value = entry.value;
  if (value is! String) return false;
  if (value.startsWith('{') || value.endsWith('}')) return true;
  if (entry.type == 'fontFamily' || entry.type == 'string') return false;
  // Non-string types only accept strings when referencing another token.
  return true;
}

String? _aliasTargetPath(String raw) {
  final match = _aliasPattern.firstMatch(raw);
  return match?.group(1)?.replaceAll('.', '/');
}

String? _validateManifest(Map<String, dynamic> manifest, Set<String> actualFiles, List<String> errors) {
  final version = manifest['figmaVersion'];
  if (version is! String || version.trim().isEmpty) {
    errors.add('manifest.json: figmaVersion must be a non-empty string');
  }
  final rawFiles = manifest['files'];
  if (rawFiles is! List || rawFiles.isEmpty || rawFiles.any((item) => item is! String)) {
    errors.add('manifest.json: files must be a non-empty list of file names');
    return version is String && version.trim().isNotEmpty ? version.trim() : null;
  }
  final listed = <String>{};
  for (final name in rawFiles.cast<String>()) {
    if (!listed.add(name)) {
      errors.add('manifest.json: duplicate file $name');
    }
    final (collection, mode) = _parseFileName(name);
    if (collection == null ||
        mode == null ||
        !_collections.contains(collection) ||
        !_segment.hasMatch(collection) ||
        !_segment.hasMatch(mode)) {
      errors.add('manifest.json: invalid token file name $name');
    }
    if (!actualFiles.contains(name)) {
      errors.add('manifest.json: listed file $name is missing');
    }
  }
  for (final file in actualFiles) {
    if (!listed.contains(file)) {
      errors.add('manifest.json: unlisted token file $file');
    }
  }
  final repoOwned = manifest['repoOwned'];
  if (repoOwned != null) {
    if (repoOwned is! List || repoOwned.any((item) => item is! String || !_collections.contains(item))) {
      errors.add('manifest.json: repoOwned must list known collection names');
    }
  }
  return version is String && version.trim().isNotEmpty ? version.trim() : null;
}

List<double>? _parseCubicBezier(Object? value) {
  if (value is List) {
    if (value.length != 4) return null;
    final coords = <double>[];
    for (final item in value) {
      if (item is! num || !item.isFinite) return null;
      coords.add(item.toDouble());
    }
    return coords;
  }
  if (value is String) {
    final match = _cubicBezierString.firstMatch(value.trim());
    if (match == null) return null;
    final coords = <double>[];
    for (var i = 1; i <= 4; i++) {
      final parsed = double.tryParse(match.group(i)!);
      if (parsed == null || !parsed.isFinite) return null;
      coords.add(parsed);
    }
    return coords;
  }
  return null;
}

String? _validateUnit(_TokenEntry entry) {
  final value = entry.value;
  if (entry.type == 'dimension') {
    if (value is! Map<String, dynamic>) return '${entry.name}: dimension must be an object with unit "px"';
    if (value['unit'] != 'px') return '${entry.name}: expected unit "px", got ${jsonEncode(value['unit'])}';
  } else if (entry.type == 'duration') {
    if (value is! Map<String, dynamic>) return '${entry.name}: duration must be an object with unit "ms"';
    if (value['unit'] != 'ms') return '${entry.name}: expected unit "ms", got ${jsonEncode(value['unit'])}';
  }
  return null;
}

String? _validateValue(_TokenEntry entry) {
  final value = entry.value;
  switch (entry.type) {
    case 'color':
      if (value is! Map<String, dynamic>) return '${entry.name}: color must be an object';
      if (value['colorSpace'] != 'srgb') {
        return '${entry.name}: colorSpace must be "srgb"';
      }
      final components = value['components'];
      if (components is! List ||
          components.length != 3 ||
          components.any((c) => c is! num || !c.isFinite || c < 0 || c > 1)) {
        return '${entry.name}: color components must be 3 numbers in 0..1';
      }
      final alpha = value['alpha'];
      if (alpha != null && (alpha is! num || !alpha.isFinite || alpha < 0 || alpha > 1)) {
        return '${entry.name}: color alpha must be in 0..1';
      }
      final hex = value['hex'];
      if (hex != null && (hex is! String || !_hexPattern.hasMatch(hex))) {
        return '${entry.name}: invalid hex ${jsonEncode(hex)}';
      }
    case 'dimension':
      final raw = (value as Map<String, dynamic>)['value'];
      if (raw is! num || !raw.isFinite) return '${entry.name}: dimension value must be a finite number';
      final allowNegative =
          entry.collection == 'elevation' && entry.path.length == 3 && (entry.path[2] == 'x' || entry.path[2] == 'y');
      if (!allowNegative && raw < 0) return '${entry.name}: dimension value must be non-negative';
    case 'duration':
      final raw = (value as Map<String, dynamic>)['value'];
      if (raw is! num || !raw.isFinite || raw < 0 || raw != raw.roundToDouble()) {
        return '${entry.name}: duration must be a non-negative integer in ms';
      }
    case 'cubicBezier':
      final coords = _parseCubicBezier(value);
      if (coords == null) return '${entry.name}: cubicBezier must have 4 finite numbers';
      if (coords[0] < 0 || coords[0] > 1 || coords[2] < 0 || coords[2] > 1) {
        return '${entry.name}: cubicBezier x values must be in 0..1';
      }
    case 'number':
      if (value is! num || !value.isFinite) return '${entry.name}: number must be finite';
      if (entry.collection == 'opacity' && (value < 0 || value > 1)) {
        return '${entry.name}: opacity must be in 0..1';
      }
      if (entry.collection == 'motion' && entry.path.length >= 3 && entry.path[1] == 'duration') {
        if (value < 0 || value != value.roundToDouble()) {
          return '${entry.name}: duration must be a non-negative integer in ms';
        }
      }
      if (entry.collection == 'type' && entry.path.length >= 3) {
        if (entry.path[1] == 'line' && value <= 0) {
          return '${entry.name}: line height must be positive';
        }
        if (entry.path[1] == 'weight') {
          if (value != value.roundToDouble() || value < 100 || value > 900 || value.toInt() % 100 != 0) {
            return '${entry.name}: font weight must be 100..900 in steps of 100';
          }
        }
      }
    case 'fontFamily':
      if (value is! String || value.trim().isEmpty) {
        return '${entry.name}: fontFamily must be a non-empty string';
      }
    case 'string':
      if (value is! String) return '${entry.name}: value must be a string';
      if (entry.collection == 'motion' && entry.path.length >= 3 && entry.path[1] == 'easing') {
        final coords = _parseCubicBezier(value);
        if (coords == null || coords[0] < 0 || coords[0] > 1 || coords[2] < 0 || coords[2] > 1) {
          return '${entry.name}: easing string must be cubic-bezier(x1, y1, x2, y2) with x in 0..1';
        }
      }
  }
  return null;
}

_TokenEntry? _lookupTarget(Map<String, _TokenEntry> byKey, String targetPath, String? mode) {
  if (mode != null) {
    final sameMode = byKey['$targetPath@$mode'];
    if (sameMode != null) return sameMode;
  }
  return byKey[targetPath] ?? byKey['$targetPath@x100'];
}

({_TokenEntry? target, String? error}) _resolveAlias(_TokenEntry entry, Map<String, _TokenEntry> byKey) {
  final visited = <String>{entry.lookupKey};
  var current = entry;
  while (_looksLikeAlias(current)) {
    final raw = current.value as String;
    final targetPath = _aliasTargetPath(raw);
    if (targetPath == null) {
      return (target: null, error: '${entry.name}: malformed alias ${jsonEncode(raw)}');
    }
    final next = _lookupTarget(byKey, targetPath, current.mode);
    if (next == null) {
      return (target: null, error: '${entry.name}: unresolved alias $raw');
    }
    if (!visited.add(next.lookupKey)) {
      return (target: null, error: '${entry.name}: cyclic alias $raw');
    }
    current = next;
  }
  if (entry.type != null && current.type != null && entry.type != current.type) {
    return (target: null, error: '${entry.name}: alias target ${current.name} has \$type ${current.type}');
  }
  return (target: current, error: null);
}

_CheckResult _check(List<File> files, {Directory? directory, bool requireManifest = false}) {
  final failures = <String, List<String>>{};
  String? figmaVersion;

  if (directory != null) {
    final manifestFile = File('${directory.path}/manifest.json');
    if (manifestFile.existsSync()) {
      final errors = <String>[];
      try {
        final manifest = _readJsonObject(manifestFile);
        final actual = {for (final f in files) f.uri.pathSegments.last};
        figmaVersion = _validateManifest(manifest, actual, errors);
      } on FormatException catch (error) {
        errors.add(error.message);
      }
      if (errors.isNotEmpty) {
        (failures['D-T1'] ??= []).addAll(errors);
      }
    } else if (requireManifest) {
      (failures['D-T1'] ??= []).add('${directory.path}: missing manifest.json');
    }
  }

  final entries = <_TokenEntry>[];
  final validEntries = <_TokenEntry>[];
  final byKey = <String, _TokenEntry>{};
  final fields = <(String, String), String>{};
  final seen = <String>{};
  final typeModeKeys = <String, Set<String>>{};

  for (final file in files) {
    for (final entry in _readTokenEntries(file)) {
      entries.add(entry);
      final path = entry.path;
      final name = entry.name;
      final collectionMismatch =
          entry.fileCollection != null &&
          _collections.contains(entry.fileCollection) &&
          path.isNotEmpty &&
          path.first != entry.fileCollection;
      if (path.length < 2 ||
          !_collections.contains(path.first) ||
          path.any((segment) => !_segment.hasMatch(segment)) ||
          collectionMismatch) {
        (failures['D-T2'] ??= []).add('${file.path}: invalid token path ${jsonEncode(name)}');
        continue;
      }

      if (_dartCollections.contains(path.first) && !entry.isTypeStyle && seen.add(name)) {
        final field = _fieldName(path);
        if (_reserved.contains(field)) {
          (failures['D-T3'] ??= []).add('$name maps to reserved Dart field $field');
        }
        final previous = fields.putIfAbsent((path.first, field), () => name);
        if (previous != name) {
          (failures['D-T3'] ??= []).add('$previous and $name both map to $field');
        }
      }

      if (!_typeAllowedForToken(entry)) {
        (failures['D-T4'] ??= []).add(
          '$name has unsupported or disallowed \$type ${jsonEncode(entry.type)} for collection ${entry.collection}',
        );
        continue;
      }

      if (byKey.containsKey(entry.lookupKey)) {
        (failures['D-T8'] ??= []).add('duplicate token ${entry.lookupKey}');
      } else {
        byKey[entry.lookupKey] = entry;
      }
      if (entry.collection == 'type' && entry.mode != null && !entry.isTypeStyle) {
        (typeModeKeys[entry.mode!] ??= {}).add(name);
      }
      validEntries.add(entry);
    }
  }

  for (final entry in validEntries) {
    if (_looksLikeAlias(entry)) {
      final resolved = _resolveAlias(entry, byKey);
      if (resolved.error != null) {
        (failures['D-T6'] ??= []).add(resolved.error!);
      } else if (entry.collection == 'color' && resolved.target?.collection != 'palette') {
        (failures['D-T8'] ??= []).add('${entry.name} must alias a palette token');
      }
      continue;
    }

    if (entry.collection == 'color') {
      (failures['D-T8'] ??= []).add('${entry.name} must alias a palette token instead of embedding a raw color');
    }

    final unitError = _validateUnit(entry);
    if (unitError != null) {
      (failures['D-T5'] ??= []).add(unitError);
      continue;
    }

    final valueError = _validateValue(entry);
    if (valueError != null) {
      (failures['D-T7'] ??= []).add(valueError);
    }
  }

  if (typeModeKeys.length > 1) {
    final modes = typeModeKeys.keys.toList()..sort();
    final baselineMode = modes.first;
    final baseline = typeModeKeys[baselineMode]!;
    for (final mode in modes.skip(1)) {
      final keys = typeModeKeys[mode]!;
      for (final missing in baseline.difference(keys)) {
        (failures['D-T8'] ??= []).add('type mode $mode is missing $missing (present in $baselineMode)');
      }
      for (final extra in keys.difference(baseline)) {
        (failures['D-T8'] ??= []).add('type mode $mode has extra $extra (absent in $baselineMode)');
      }
    }
  }

  return _CheckResult(failures: failures, entries: validEntries, byKey: byKey, figmaVersion: figmaVersion);
}

int _selfTest() {
  final failures = <String>[];
  final covered = <String>{};

  // Confirm D-T1 rejects a manifest missing figmaVersion or listing a missing file.
  final manifestErrors = <String>[];
  _validateManifest(
    {
      'files': ['color.light.tokens.json'],
    },
    const {},
    manifestErrors,
  );
  if (manifestErrors.isNotEmpty) {
    covered.add('D-T1');
  } else {
    failures.add('manifest self-test did not trigger D-T1');
  }

  for (final file in _tokenFiles(Directory.fromUri(Platform.script.resolve(_fixturePath)))) {
    final name = file.uri.pathSegments.last;
    final expected = _fixtureRule.firstMatch(name)?.group(1);
    final failed = _check([file]).failures.keys;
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

int _checkCommand(List<String> options) {
  var directory = _defaultTokens;
  var prefix = '';
  if (options.length.isOdd) return _usage();
  for (var i = 0; i < options.length; i += 2) {
    switch (options[i]) {
      case '--tokens-dir':
        directory = options[i + 1];
      case '--only':
        prefix = options[i + 1];
      default:
        return _usage();
    }
  }
  final rules = Map.of(_rules)..removeWhere((id, _) => !id.startsWith(prefix));
  if (rules.isEmpty) return _usage();
  final dir = Directory(directory);
  final result = _check(_tokenFiles(dir), directory: dir, requireManifest: directory == _defaultTokens);
  final failures = Map.of(result.failures)..removeWhere((id, _) => !rules.containsKey(id));
  return _report(rules, failures);
}

// ---------------------------------------------------------------------------------------------
// Dart token code generation (`tokens` command)

int _compareNatural(String a, String b) {
  final partsA = _naturalChunk.allMatches(a).map((m) => m[0]!).toList();
  final partsB = _naturalChunk.allMatches(b).map((m) => m[0]!).toList();
  final length = partsA.length < partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < length; i++) {
    final numA = int.tryParse(partsA[i]);
    final numB = int.tryParse(partsB[i]);
    final cmp = (numA != null && numB != null) ? numA.compareTo(numB) : partsA[i].compareTo(partsB[i]);
    if (cmp != 0) return cmp;
  }
  return partsA.length.compareTo(partsB.length);
}

String _formatNumber(num value) {
  if (value == value.roundToDouble()) return '${value.toInt()}';
  return '$value';
}

String _formatColor(Map<String, dynamic> color) {
  final hex = color['hex'] as String?;
  final alpha = (color['alpha'] as num?) ?? 1;
  if (hex != null) {
    final digits = hex.substring(1).toUpperCase();
    if (digits.length == 8) {
      final aa = digits.substring(6, 8);
      final rgb = digits.substring(0, 6);
      return 'Color(0x$aa$rgb)';
    }
    final aa = (alpha * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
    return 'Color(0x$aa$digits)';
  }
  final components = color['components'] as List;
  final r = ((components[0] as num) * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
  final g = ((components[1] as num) * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
  final b = ((components[2] as num) * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
  final a = (alpha * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
  return 'Color(0x$a$r$g$b)';
}

String _formatString(String value) {
  final escaped = value.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$').replaceAll('\n', r'\n');
  return "'$escaped'";
}

(String dartType, String expression) _formatTokenValue(_TokenEntry entry, Map<String, _TokenEntry> byKey) {
  final resolved = _looksLikeAlias(entry) ? _resolveAlias(entry, byKey).target! : entry;
  final value = resolved.value;
  switch (resolved.type) {
    case 'color':
      return ('Color', _formatColor(value as Map<String, dynamic>));
    case 'dimension':
      return ('double', _formatNumber((value as Map<String, dynamic>)['value'] as num));
    case 'duration':
      final ms = ((value as Map<String, dynamic>)['value'] as num).toInt();
      return ('Duration', 'Duration(milliseconds: $ms)');
    case 'cubicBezier':
      final coords = _parseCubicBezier(value)!;
      return ('Cubic', 'Cubic(${coords.map(_formatNumber).join(', ')})');
    case 'fontFamily':
      return ('String', _formatString(value as String));
    case 'number':
      if (entry.collection == 'motion' && entry.path.length >= 3 && entry.path[1] == 'duration') {
        return ('Duration', 'Duration(milliseconds: ${(value as num).toInt()})');
      }
      if (entry.collection == 'type' && entry.path.length >= 3 && entry.path[1] == 'weight') {
        return ('FontWeight', 'FontWeight.w${(value as num).toInt()}');
      }
      return ('double', _formatNumber(value as num));
    case 'string':
      if (entry.collection == 'motion' && entry.path.length >= 3 && entry.path[1] == 'easing') {
        final coords = _parseCubicBezier(value)!;
        return ('Cubic', 'Cubic(${coords.map(_formatNumber).join(', ')})');
      }
      return ('String', _formatString(value as String));
    default:
      throw FormatException('unsupported token type ${resolved.type} at ${entry.name}');
  }
}

void _writeDocComment(StringBuffer out, String? description, {String indent = '  '}) {
  if (description == null) return;
  for (final line in description.split('\n')) {
    out.writeln('$indent/// ${line.trim()}');
  }
}

const _typeFieldOrder = [
  'familyText',
  'familyNumber',
  'lineTight',
  'lineBody',
  'weightRegular',
  'weightBold',
  'trackingBody',
  'trackingHeading',
];

int _compareTypeFields(String a, String b) {
  final ia = _typeFieldOrder.indexOf(a);
  final ib = _typeFieldOrder.indexOf(b);
  if (ia >= 0 && ib >= 0) return ia.compareTo(ib);
  if (ia >= 0) return -1;
  if (ib >= 0) return 1;
  return _compareNatural(a, b);
}

String _generateDart(_CheckResult checked) {
  final byCollection = <String, List<_TokenEntry>>{};
  for (final entry in checked.entries) {
    if (!_dartCollections.contains(entry.collection)) continue;
    if (entry.collection == 'type-size' && entry.mode != null && entry.mode != 'x100') continue;
    if (entry.isTypeStyle) continue;
    (byCollection[entry.collection] ??= []).add(entry);
  }

  final out = StringBuffer()
    ..writeln(
      '// GENERATED by tool/design.dart from design/tokens (figmaVersion ${checked.figmaVersion}). Do not edit.',
    )
    ..writeln('library;')
    ..writeln()
    ..writeln("import 'package:flutter/animation.dart';")
    ..writeln("import 'package:flutter/painting.dart';");

  for (final (collection, className) in _collectionClasses) {
    final entries = byCollection[collection];
    if (entries == null || entries.isEmpty) continue;
    out.writeln();
    if (collection == 'type') {
      _writeTypeClasses(out, entries, checked.byKey);
      continue;
    }
    final sorted = entries.toList()..sort((a, b) => _compareNatural(_fieldName(a.path), _fieldName(b.path)));
    out.writeln('abstract final class $className {');
    for (final entry in sorted) {
      final field = _fieldName(entry.path);
      final (dartType, expr) = _formatTokenValue(entry, checked.byKey);
      _writeDocComment(out, entry.description);
      out.writeln('  static const $dartType $field = $expr;');
    }
    out.writeln('}');
  }

  return out.toString();
}

void _writeTypeClasses(StringBuffer out, List<_TokenEntry> entries, Map<String, _TokenEntry> byKey) {
  final byMode = <String, Map<String, _TokenEntry>>{};
  for (final entry in entries) {
    final mode = entry.mode ?? 'ko-en';
    (byMode[mode] ??= {})[_fieldName(entry.path)] = entry;
  }

  const modeOrder = [('ko-en', 'koEn'), ('ja', 'ja')];
  final referenceMode = byMode['ko-en'] ?? byMode.values.first;
  final fields = referenceMode.keys.toList()..sort(_compareTypeFields);
  final fieldTypes = {for (final field in fields) field: _formatTokenValue(referenceMode[field]!, byKey).$1};

  out.writeln('final class IlchonTypeSet {');
  out.writeln('  const IlchonTypeSet({');
  for (final field in fields) {
    out.writeln('    required this.$field,');
  }
  out.writeln('  });');
  out.writeln();
  for (final field in fields) {
    _writeDocComment(out, referenceMode[field]?.description);
    out.writeln('  final ${fieldTypes[field]} $field;');
  }
  out.writeln('}');
  out.writeln();
  out.writeln('abstract final class IlchonType {');
  var firstMode = true;
  for (final (modeKey, constName) in modeOrder) {
    final modeEntries = byMode[modeKey];
    if (modeEntries == null) continue;
    if (!firstMode) out.writeln();
    firstMode = false;
    out.writeln('  static const IlchonTypeSet $constName = IlchonTypeSet(');
    for (final field in fields) {
      final (_, expr) = _formatTokenValue(modeEntries[field]!, byKey);
      out.writeln('    $field: $expr,');
    }
    out.writeln('  );');
  }
  out.writeln('}');
}

int _tokensCommand(List<String> options) {
  var directory = _defaultTokens;
  var outPath = _defaultOut;
  if (options.length.isOdd) return _usage();
  for (var i = 0; i < options.length; i += 2) {
    switch (options[i]) {
      case '--tokens-dir':
        directory = options[i + 1];
      case '--out':
        outPath = options[i + 1];
      default:
        return _usage();
    }
  }
  final dir = Directory(directory);
  final result = _check(_tokenFiles(dir), directory: dir, requireManifest: true);
  if (result.failures.isNotEmpty) {
    return _report(_rules, result.failures);
  }
  final output = _generateDart(result);
  final outFile = File(outPath);
  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(output);
  stdout.writeln('WROTE  $outPath');
  return 0;
}

// ---------------------------------------------------------------------------------------------
// Seed comparison against src/ui/tokens.css (`seed-compare` command)

const _excludedCss = {'z-appbar', 'z-nav', 'z-overlay', 'z-toast', 'safe-t', 'safe-r', 'safe-b', 'safe-l', 'wb', 'lb'};

const _typePaths = {
  'font-text': 'type/family/text',
  'font-num': 'type/family/number',
  'lh-tight': 'type/line/tight',
  'lh-body': 'type/line/body',
  'fw-regular': 'type/weight/regular',
  'fw-bold': 'type/weight/bold',
};

const _cssPaths = {
  ..._typePaths,
  'gutter': 'space/gutter',
  'page-pad': 'space/page',
  'h-sm': 'size/control-sm',
  'h-md': 'size/control-md',
  'h-lg': 'size/control-lg',
  'h-input': 'size/input',
  'touch': 'size/touch',
  'appbar-h': 'size/appbar',
  'bottom-nav-h': 'size/bottom-nav',
  'app-max-width': 'size/app-max-width',
  'bw-1': 'stroke/regular',
  'bw-2': 'stroke/strong',
};

const _cssPrefixes = {
  'coco-': 'palette/',
  'c-pal-bg-': 'color/avatar-bg/',
  'c-pal-': 'color/avatar/',
  'c-seg-': 'color/segmented/',
  'c-toast-': 'color/toast/',
  'c-switch-': 'color/switch/',
  'c-': 'color/',
  'sp-': 'space/',
  'radius-': 'radius/',
  'fs-': 'type-size/',
  'dur-': 'motion/duration/',
  'ease-': 'motion/easing/',
};

const _known = {
  'color/danger': ('#db3937', '#da415c'),
  'color/danger-text': ('#b42b29', '#bf285f'),
  'color/danger-soft': ('#db393721', '#da415c26'),
  'color/danger-pressed': ('#db393780', '#da415c80'),
  'color/pressed-overlay': ('#1413180f', '#1413181f'),
  'color/segmented/selected': ('#1c1c1c', '#303030'),
  'color/avatar/0': ('#a364d9', '#8753b4'),
  'color/avatar/1': ('#fa9c5a', '#9b6138'),
  'color/avatar/2': ('#fecc2f', '#896e19'),
  'color/avatar/3': ('#88c125', '#567a17'),
  'color/avatar/4': ('#41a4d8', '#2f769c'),
  'color/avatar/5': ('#ee6579', '#b04b5a'),
  'color/avatar/6': ('#db3937', '#c33331'),
  'color/avatar/7': ('#f56321', '#b54918'),
  'color/avatar/8': ('#777777', '#6c6c6c'),
  'color/avatar/9': ('#33bfb8', '#217c78'),
  'color/warning': ('#b97a00', '#986400'),
  'color/info': ('#2a86b8', '#2576a2'),
  'color/shadow': ('#1413181f', '#1413180f'),
  'size/touch': ('44px', '48px'),
};

String? _cssPath(String name) {
  if (_cssPaths.containsKey(name)) return _cssPaths[name];
  for (final entry in _cssPrefixes.entries) {
    if (name.startsWith(entry.key)) {
      final suffix = name.substring(entry.key.length);
      return entry.value + (entry.key == 'coco-' ? suffix.replaceAll('-', '/') : suffix);
    }
  }
  return null;
}

Map<String, String> _cssVariables(String css, String selector) {
  final block = RegExp('(?:^|\\n)\\s*${RegExp.escape(selector)}\\s*\\{([^}]*)\\}').firstMatch(css)?.group(1);
  if (block == null) throw FormatException('missing CSS block $selector');
  return {
    for (final declaration in RegExp(r'(?:^|;)\s*--([\w-]+)\s*:\s*([^;]+)(?=;|$)').allMatches(block))
      declaration[1]!: declaration[2]!.trim(),
  };
}

Map<String, ({String type, Object? value})> _seedTokens() {
  final tokens = <String, ({String type, Object? value})>{};
  for (final file in _tokenFiles(Directory(_defaultTokens))) {
    for (final entry in _readTokenEntries(file)) {
      final key = entry.collection == 'type' ? '${entry.name}@${entry.mode}' : entry.name;
      if (tokens.containsKey(key)) throw FormatException('duplicate token $key');
      tokens[key] = (type: entry.type!, value: entry.value);
    }
  }
  return tokens;
}

String _hexColor(Iterable<num> channels) =>
    '#${channels.map((channel) => channel.round().toRadixString(16).padLeft(2, '0')).join()}';

String _normalizeHex(String hex) {
  hex = hex.toLowerCase();
  if (hex.length == 4 || hex.length == 5) {
    hex = '#${hex.substring(1).split('').map((digit) => digit * 2).join()}';
  }
  return hex.length == 9 && hex.endsWith('ff') ? hex.substring(0, 7) : hex;
}

String _tokenColor(Map<String, dynamic> color) {
  final hex = color['hex'] as String?;
  if (hex != null) return _normalizeHex(hex);
  return _normalizeHex(
    _hexColor([
      for (final channel in color['components'] as List) (channel as num) * 255,
      (color['alpha'] as num) * 255,
    ]),
  );
}

String _cssColor(String css) {
  if (css.startsWith('#')) return _normalizeHex(css);
  final match = RegExp(r'^rgba?\(([^()]*)\)$').firstMatch(css);
  final channels = match?[1]?.split(',').map((channel) => num.tryParse(channel.trim())).toList();
  if (channels == null || channels.any((channel) => channel == null)) return css;
  if (channels.length == 4) channels[3] = channels[3]! * 255;
  return _normalizeHex(_hexColor(channels.cast<num>()));
}

({String css, String figma, bool equal}) _compareValue(String css, String type, Object? value) {
  final figma = switch (type) {
    'color' => _tokenColor(value as Map<String, dynamic>),
    'dimension' || 'duration' => '${(value as Map)['value']}${value['unit']}',
    'cubicBezier' => 'cubic-bezier(${(value as List).join(', ')})',
    _ => '$value',
  };
  final normalizedCss = type == 'color' ? _cssColor(css) : css;
  bool equal;
  switch (type) {
    case 'fontFamily':
      equal = css.split(',').any((family) => family.trim().replaceAll(RegExp(r"""^['"]|['"]$"""), '') == figma);
    case 'number':
      equal = num.tryParse(css) == value;
    case 'dimension' || 'duration':
      final unit = (value as Map)['unit'] as String;
      equal = css.endsWith(unit) && num.tryParse(css.substring(0, css.length - unit.length)) == value['value'];
    case 'cubicBezier':
      final match = RegExp(r'^cubic-bezier\(([^()]*)\)$').firstMatch(css);
      final coordinates = match?[1]?.split(',').map((part) => num.tryParse(part.trim())).toList();
      equal =
          coordinates != null &&
          coordinates.length == (value as List).length &&
          Iterable<int>.generate(value.length).every((i) => coordinates[i] == value[i]);
    default:
      equal = normalizedCss == figma;
  }
  return (css: normalizedCss, figma: figma, equal: equal);
}

int _seedCompare(File source) {
  final css = source.readAsStringSync().replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  final root = _cssVariables(css, ':root')..removeWhere((name, _) => _excludedCss.contains(name));
  final ja = _cssVariables(css, ':root:lang(ja)')..removeWhere((name, _) => _excludedCss.contains(name));
  final japaneseType = {...Map.of(root)..removeWhere((name, _) => !_typePaths.containsKey(name)), ...ja};
  final tokens = _seedTokens();
  final comparisons = [
    for (final entry in root.entries) (entry: entry, mode: _typePaths.containsKey(entry.key) ? 'ko-en' : null),
    for (final entry in japaneseType.entries) (entry: entry, mode: 'ja'),
  ];

  var passed = 0;
  for (final comparison in comparisons) {
    final entry = comparison.entry;
    final name = comparison.mode == 'ja' ? _typePaths[entry.key] : _cssPath(entry.key);
    final key = comparison.mode == null ? name : '$name@${comparison.mode}';
    final token = tokens[key];
    if (token == null) {
      stdout.writeln('MISSING  ${name ?? '--${entry.key}'}  css=${entry.value}');
      continue;
    }
    Object? value = token.value;
    if (token.type == 'color' && value is String && value.startsWith('{') && value.endsWith('}')) {
      value = tokens[value.substring(1, value.length - 1).replaceAll('.', '/')]?.value;
    }
    if (value == null) {
      stdout.writeln('MISSING  $key  css=${entry.value}');
      continue;
    }
    final result = _compareValue(entry.value, token.type, value);
    final known = _known[name] == (result.css, result.figma);
    if (result.equal) {
      stdout.writeln('PASS  $key');
    } else {
      stdout.writeln('${known ? 'KNOWN' : 'FAIL'}  $key  css=${entry.value}  figma=${result.figma}');
    }
    if (result.equal || known) passed++;
  }
  stdout.writeln('compared ${comparisons.length}');
  return passed == comparisons.length ? 0 : 1;
}
