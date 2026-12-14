/// Migrates the JSON translation table into Flutter gen-l10n ARB files for `ilchon_features`.
///
///   `dart run tool/i18n_migrate.dart <path-to-i18n-table.json> [--out-dir <dir>]`
///
/// Writes `app_ko.arb`, `app_en.arb`, and `app_ja.arb` with sorted keys, two-space indentation,
/// and a trailing newline. Running twice on the same input produces identical bytes.
library;

import 'dart:convert';
import 'dart:io';

/// The nine screen-flow namespaces allowed in generated ARB keys.
const Set<String> allowedNamespaces = {
  'shell',
  'install',
  'ui',
  'connect',
  'contacts',
  'board',
  'room',
  'lock',
  'settings',
};

/// Explicit ARB key overrides for entries collected outside the main screen dictionary
/// and for source keys containing non-alphanumeric separators.
const Map<String, String> defaultKeyOverrides = {
  '_outside.crash.title': 'shellCrashTitle',
  '_outside.crash.body': 'shellCrashBody',
  '_outside.crash.reload': 'shellCrashReload',
  '_outside.copylog.copy': 'uiCopyLogCopy',
  '_outside.copylog.copied': 'uiCopyLogCopied',
  '_outside.copylog.failed': 'uiCopyLogFailed',
  '_outside.splash.loading': 'shellSplashLoading',
  '_outside.splash.slow': 'shellSplashSlow',
  'settings.relayWarn_noInfo': 'settingsRelayWarnNoInfo',
  'settings.relayWarn_fewSubscriptions': 'settingsRelayWarnFewSubscriptions',
  'settings.relayWarn_smallMessages': 'settingsRelayWarnSmallMessages',
  'settings.relayWarn_authRequired': 'settingsRelayWarnAuthRequired',
  'settings.relayWarn_paymentRequired': 'settingsRelayWarnPaymentRequired',
  'settings.relayWarn_restrictedWrites': 'settingsRelayWarnRestrictedWrites',
};

/// Placeholders whose runtime values are integers rather than formatted display strings.
const Map<String, Set<String>> intPlaceholdersBySourceKey = {
  'contacts.count': {'n'},
  'connect.rotatesIn': {'s'},
  'board.statusChecking': {'answered', 'asked'},
  'board.statusMatchOne': {'count'},
  'board.statusMatches': {'count'},
  'board.progress': {'answered', 'asked'},
  'board.progressAll': {'asked'},
  'board.progressOne': {'answered', 'asked'},
  'room.stepGo': {'n'},
  'room.stepGoChecked': {'n'},
  'room.stepGoCheckedOnchain': {'n'},
  'room.stepSummary': {'n', 'total'},
  'room.invLeftSeconds': {'n'},
  'room.invLeftMinutes': {'n'},
  'room.invLeftHours': {'n'},
  'room.invLeftDays': {'n'},
  'room.tooLong': {'max'},
  'room.reqErrRange': {'min', 'max'},
  'lock.restoreCount': {'n'},
  'settings.relayMinNote': {'n'},
  'settings.relayErrMax': {'n'},
  'settings.relayErrMin': {'n'},
  'settings.relockMin': {'n'},
};

/// Identifiers reserved by Dart or by Flutter's generated `IlchonLocalizations` class.
const Set<String> _reservedArbKeys = {
  'localeName',
  'of',
  'delegate',
  'localizationsDelegates',
  'supportedLocales',
  'hashCode',
  'runtimeType',
  'toString',
  'noSuchMethod',
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'base',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'function',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'new',
  'null',
  'on',
  'operator',
  'part',
  'required',
  'rethrow',
  'return',
  'sealed',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'type',
  'typedef',
  'var',
  'void',
  'when',
  'while',
  'with',
  'yield',
};

const String defaultOutputDir = 'packages/ilchon_features/lib/l10n';

final RegExp _segmentPattern = RegExp(r'^[A-Za-z][A-Za-z0-9]*$');
final RegExp _arbIdentifierPattern = RegExp(r'^[a-z][A-Za-z0-9]*$');
final RegExp _placeholderPattern = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');

/// Thrown when the input translation table violates naming, namespace, or translation rules.
class MigrationError implements Exception {
  MigrationError(this.message);

  final String message;

  @override
  String toString() => 'i18n_migrate: $message';
}

/// Output ARB documents and diagnostics from migrating a translation table.
class MigrationResult {
  MigrationResult({
    required this.koArb,
    required this.enArb,
    required this.jaArb,
    required this.entryCount,
    required this.jaFallbackKeys,
  });

  final String koArb;
  final String enArb;
  final String jaArb;
  final int entryCount;

  /// Source keys whose `ja` field was `null` in the table and fell back to `en`.
  final List<String> jaFallbackKeys;
}

/// Converts a dotted source key into a lowerCamelCase ARB identifier.
///
/// Applies [overrides] first. Otherwise verifies the first segment is in [allowedNamespaces]
/// and every segment matches ASCII `[A-Za-z][A-Za-z0-9]*`, then joins the namespace with
/// each remaining segment having its first ASCII lowercase letter uppercased.
String toArbKey(String sourceKey, {Map<String, String> overrides = defaultKeyOverrides}) {
  final override = overrides[sourceKey];
  final String candidate;
  if (override != null) {
    candidate = override;
  } else {
    final parts = sourceKey.split('.');
    if (parts.length < 2) {
      throw MigrationError('invalid key "$sourceKey": expected namespace.name');
    }
    final namespace = parts.first;
    if (!allowedNamespaces.contains(namespace)) {
      throw MigrationError('unsupported namespace "$namespace" in key "$sourceKey"');
    }
    for (final segment in parts) {
      if (!_segmentPattern.hasMatch(segment)) {
        throw MigrationError('invalid segment "$segment" in key "$sourceKey"');
      }
    }
    final buffer = StringBuffer(namespace);
    for (final segment in parts.skip(1)) {
      buffer.write(_upperFirstAscii(segment));
    }
    candidate = buffer.toString();
  }

  if (!_arbIdentifierPattern.hasMatch(candidate)) {
    throw MigrationError('target key "$candidate" for "$sourceKey" is not a valid lowerCamelCase identifier');
  }
  if (!_startsWithAllowedNamespace(candidate)) {
    throw MigrationError('target key "$candidate" for "$sourceKey" does not start with an allowed namespace');
  }
  if (_reservedArbKeys.contains(candidate)) {
    throw MigrationError('target key "$candidate" for "$sourceKey" collides with a reserved identifier');
  }
  return candidate;
}

bool _startsWithAllowedNamespace(String arbKey) {
  for (final ns in allowedNamespaces) {
    if (arbKey.startsWith(ns) && arbKey.length > ns.length) {
      final nextCode = arbKey.codeUnitAt(ns.length);
      if (nextCode >= 0x41 && nextCode <= 0x5a) return true;
    }
  }
  return false;
}

String _upperFirstAscii(String segment) {
  final code = segment.codeUnitAt(0);
  if (code >= 0x61 && code <= 0x7a) {
    return String.fromCharCode(code - 32) + segment.substring(1);
  }
  return segment;
}

/// Extracts placeholder names in order of first appearance in [message].
List<String> extractPlaceholdersInOrder(String message) {
  final ordered = <String>[];
  final seen = <String>{};
  for (final match in _placeholderPattern.allMatches(message)) {
    final name = match.group(1)!;
    if (seen.add(name)) ordered.add(name);
  }
  return ordered;
}

/// Escapes literal single quotes and stray braces for Flutter gen-l10n with `use-escaping: true`,
/// while leaving declared `{placeholder}` tokens intact.
String escapeIcuMessage(String message, Set<String> placeholders) {
  final buffer = StringBuffer();
  var i = 0;
  while (i < message.length) {
    final ch = message[i];
    if (ch == "'") {
      // With use-escaping: true, ICU treats single quotes as escape delimiters unless doubled.
      buffer.write("''");
      i++;
      continue;
    }
    if (ch == '{') {
      final match = _placeholderPattern.matchAsPrefix(message, i);
      if (match != null && placeholders.contains(match.group(1))) {
        buffer.write(match.group(0));
        i = match.end;
        continue;
      }
      buffer.write("'{'");
      i++;
      continue;
    }
    if (ch == '}') {
      buffer.write("'}'");
      i++;
      continue;
    }
    buffer.write(ch);
    i++;
  }
  return buffer.toString();
}

/// Extracts the Korean screen description from `screen` (before the ` / ` separator).
String koreanScreenDescription(String screen, String sourceKey) {
  final trimmed = screen.split(' / ').first.trim();
  if (trimmed.isEmpty) {
    throw MigrationError('missing Korean screen description for "$sourceKey"');
  }
  return trimmed;
}

/// Validates and converts the decoded JSON translation table into three ARB JSON strings.
MigrationResult migrateTable(
  Map<String, dynamic> data, {
  Map<String, String> overrides = defaultKeyOverrides,
  bool checkUnusedOverrides = true,
}) {
  final rawKeys = data['keys'];
  if (rawKeys is! List) {
    throw MigrationError('input JSON must contain a "keys" list');
  }

  final entries = <_MigratedEntry>[];
  final seenSourceKeys = <String>{};
  final targetToSource = <String, String>{};
  final usedOverrides = <String>{};
  final jaFallbackKeys = <String>[];

  for (var index = 0; index < rawKeys.length; index++) {
    final raw = rawKeys[index];
    if (raw is! Map<String, dynamic>) {
      throw MigrationError('entry at index $index is not a JSON object');
    }
    final sourceKey = raw['key'];
    if (sourceKey is! String || sourceKey.isEmpty) {
      throw MigrationError('entry at index $index has a missing or empty "key"');
    }
    if (!seenSourceKeys.add(sourceKey)) {
      throw MigrationError('duplicate source key "$sourceKey"');
    }
    if (overrides.containsKey(sourceKey)) {
      usedOverrides.add(sourceKey);
    }

    final arbKey = toArbKey(sourceKey, overrides: overrides);
    final existingSource = targetToSource[arbKey];
    if (existingSource != null) {
      throw MigrationError('target key collision "$arbKey" between "$existingSource" and "$sourceKey"');
    }
    targetToSource[arbKey] = sourceKey;

    final ko = _requireNonEmptyString(raw, 'ko', sourceKey);
    final en = _requireNonEmptyString(raw, 'en', sourceKey);

    // Entries with null `ja` are explicitly untranslated in the table; fall back to `en`
    // rather than inventing Japanese copy, while still rejecting empty strings.
    final rawJa = raw['ja'];
    final String ja;
    if (rawJa == null) {
      ja = en;
      jaFallbackKeys.add(sourceKey);
    } else if (rawJa is String && rawJa.isNotEmpty) {
      ja = rawJa;
    } else {
      throw MigrationError('empty or invalid "ja" translation for "$sourceKey"');
    }

    final screen = raw['screen'];
    if (screen is! String) {
      throw MigrationError('missing "screen" for "$sourceKey"');
    }
    final description = koreanScreenDescription(screen, sourceKey);

    final declaredRaw = raw['placeholders'];
    if (declaredRaw is! List) {
      throw MigrationError('missing "placeholders" list for "$sourceKey"');
    }
    final declaredSet = <String>{};
    for (final item in declaredRaw) {
      if (item is! String || item.isEmpty) {
        throw MigrationError('invalid placeholder entry in "$sourceKey"');
      }
      declaredSet.add(item);
    }

    final koPlaceholders = extractPlaceholdersInOrder(ko);
    final enPlaceholders = extractPlaceholdersInOrder(en);
    final jaPlaceholders = extractPlaceholdersInOrder(ja);

    if (!_sameSet(koPlaceholders.toSet(), declaredSet)) {
      throw MigrationError(
        'ko placeholders ${koPlaceholders.toSet()} do not match declared $declaredSet in "$sourceKey"',
      );
    }
    if (!_sameSet(enPlaceholders.toSet(), declaredSet)) {
      throw MigrationError(
        'en placeholders ${enPlaceholders.toSet()} do not match declared $declaredSet in "$sourceKey"',
      );
    }
    if (!_sameSet(jaPlaceholders.toSet(), declaredSet)) {
      throw MigrationError(
        'ja placeholders ${jaPlaceholders.toSet()} do not match declared $declaredSet in "$sourceKey"',
      );
    }

    final intNames = intPlaceholdersBySourceKey[sourceKey] ?? const <String>{};
    final placeholderMeta = <String, Map<String, String>>{
      for (final name in koPlaceholders) name: {'type': intNames.contains(name) ? 'int' : 'String'},
    };

    entries.add(
      _MigratedEntry(
        sourceKey: sourceKey,
        arbKey: arbKey,
        ko: escapeIcuMessage(ko, declaredSet),
        en: escapeIcuMessage(en, declaredSet),
        ja: escapeIcuMessage(ja, declaredSet),
        description: description,
        placeholders: placeholderMeta,
      ),
    );
  }

  if (checkUnusedOverrides) {
    final unused = overrides.keys.where((k) => !usedOverrides.contains(k)).toList()..sort();
    if (unused.isNotEmpty) {
      throw MigrationError('unused key override(s): ${unused.join(', ')}');
    }
  }

  entries.sort((a, b) => a.arbKey.compareTo(b.arbKey));
  jaFallbackKeys.sort();

  final koMap = <String, Object>{'@@locale': 'ko'};
  final enMap = <String, Object>{'@@locale': 'en'};
  final jaMap = <String, Object>{'@@locale': 'ja'};

  for (final entry in entries) {
    koMap[entry.arbKey] = entry.ko;
    final meta = <String, Object>{'description': entry.description};
    if (entry.placeholders.isNotEmpty) {
      meta['placeholders'] = entry.placeholders;
    }
    koMap['@${entry.arbKey}'] = meta;

    enMap[entry.arbKey] = entry.en;
    jaMap[entry.arbKey] = entry.ja;
  }

  const encoder = JsonEncoder.withIndent('  ');
  return MigrationResult(
    koArb: '${encoder.convert(koMap)}\n',
    enArb: '${encoder.convert(enMap)}\n',
    jaArb: '${encoder.convert(jaMap)}\n',
    entryCount: entries.length,
    jaFallbackKeys: jaFallbackKeys,
  );
}

String _requireNonEmptyString(Map<String, dynamic> entry, String field, String sourceKey) {
  final value = entry[field];
  if (value is! String || value.isEmpty) {
    throw MigrationError('missing or empty "$field" translation for "$sourceKey"');
  }
  return value;
}

bool _sameSet(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

class _MigratedEntry {
  _MigratedEntry({
    required this.sourceKey,
    required this.arbKey,
    required this.ko,
    required this.en,
    required this.ja,
    required this.description,
    required this.placeholders,
  });

  final String sourceKey;
  final String arbKey;
  final String ko;
  final String en;
  final String ja;
  final String description;
  final Map<String, Map<String, String>> placeholders;
}

/// Runs the CLI with [args]; returns an exit code (0 on success, 1 on migration error, 64 on usage error).
int run(
  List<String> args, {
  StringSink? out,
  StringSink? err,
  Map<String, String> overrides = defaultKeyOverrides,
  bool checkUnusedOverrides = true,
}) {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;

  String? inputPath;
  var outDir = defaultOutputDir;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--out-dir') {
      if (i + 1 >= args.length) {
        stderrSink.writeln('usage: dart run tool/i18n_migrate.dart <i18n-table.json> [--out-dir <dir>]');
        return 64;
      }
      outDir = args[++i];
    } else if (arg.startsWith('-')) {
      stderrSink.writeln('unknown option: $arg');
      stderrSink.writeln('usage: dart run tool/i18n_migrate.dart <i18n-table.json> [--out-dir <dir>]');
      return 64;
    } else if (inputPath == null) {
      inputPath = arg;
    } else {
      stderrSink.writeln('unexpected argument: $arg');
      stderrSink.writeln('usage: dart run tool/i18n_migrate.dart <i18n-table.json> [--out-dir <dir>]');
      return 64;
    }
  }

  if (inputPath == null) {
    stderrSink.writeln('usage: dart run tool/i18n_migrate.dart <i18n-table.json> [--out-dir <dir>]');
    return 64;
  }

  final String rawJson;
  try {
    rawJson = File(inputPath).readAsStringSync();
  } on FileSystemException catch (e) {
    stderrSink.writeln('i18n_migrate: cannot read "$inputPath": ${e.message}');
    return 64;
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(rawJson);
  } on FormatException catch (e) {
    stderrSink.writeln('i18n_migrate: invalid JSON in "$inputPath": ${e.message}');
    return 1;
  }
  if (decoded is! Map<String, dynamic>) {
    stderrSink.writeln('i18n_migrate: root JSON value must be an object');
    return 1;
  }

  final MigrationResult result;
  try {
    result = migrateTable(decoded, overrides: overrides, checkUnusedOverrides: checkUnusedOverrides);
  } on MigrationError catch (e) {
    stderrSink.writeln(e);
    return 1;
  }

  final dir = Directory(outDir)..createSync(recursive: true);
  final sep = Platform.pathSeparator;
  File('${dir.path}${sep}app_ko.arb').writeAsStringSync(result.koArb);
  File('${dir.path}${sep}app_en.arb').writeAsStringSync(result.enArb);
  File('${dir.path}${sep}app_ja.arb').writeAsStringSync(result.jaArb);

  stdoutSink.writeln('i18n_migrate: wrote ${result.entryCount} entries to ${dir.path}');
  if (result.jaFallbackKeys.isNotEmpty) {
    stdoutSink.writeln(
      'i18n_migrate: ${result.jaFallbackKeys.length} ja fallback key(s): ${result.jaFallbackKeys.join(', ')}',
    );
  }
  return 0;
}

void main(List<String> args) {
  exitCode = run(args);
}
