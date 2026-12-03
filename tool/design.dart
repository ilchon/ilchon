/// Checks names in DTCG token files.
///
/// From the repository root:
///   dart run tool/design.dart check --tokens-dir path/to/tokens
///   dart run tool/design.dart self-test
///   dart run tool/design.dart seed-compare src/ui/tokens.css
///
/// Check reads the directory's .tokens.json files and exits 1 on a rule
/// failure. Self-test checks each bad fixture against the rule in its filename.
/// See design/tokens/README.md for the seed comparison.
library;

import 'dart:convert';
import 'dart:io';

const _fixturePath = 'test/fixtures/design/bad/';
const _defaultTokens = 'design/tokens';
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
      ['check', ...final options] => _checkCommand(options),
      ['seed-compare', final css] => _seedCompare(File(css)),
      ['self-test'] => _selfTest(),
      ['tokens' || 'figma-export' || 'review', ...] => _notImplemented(),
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

Map<String, dynamic> _readTokens(File file) {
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

Map<String, List<String>> _check(List<File> files) {
  final failures = <String, List<String>>{};
  final fields = <(String, String), String>{};
  final seen = <String>{};
  for (final file in files) {
    final document = _readTokens(file);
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
  final failures = _check(_tokenFiles(Directory(directory)))..removeWhere((id, _) => !rules.containsKey(id));
  return _report(rules, failures);
}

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
    final document = _readTokens(file);
    final mode = file.uri.pathSegments.last.split('.')[1];
    for (final path in _tokenPaths(document, const [])) {
      var token = document;
      for (final segment in path) {
        token = token[segment] as Map<String, dynamic>;
      }
      final name = path.join('/');
      final key = path.first == 'type' ? '$name@$mode' : name;
      if (tokens.containsKey(key)) throw FormatException('duplicate token $key');
      tokens[key] = (type: token[r'$type'] as String, value: token[r'$value']);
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
