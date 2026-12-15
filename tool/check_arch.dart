/// Checks the dependency rules of the Dart workspace (`tool/arch_rules.dart`).
///
///   dart run tool/check_arch.dart [--manifests-only] [<workspace root>]
///
/// Prints one line per violation, `path:line rule message`, and exits 1 if there is any.
///
/// Imports, exports and parts are read from the syntax tree of each file, so comments and strings never
/// match. What a file can see is followed through `export` chains and conditional imports, so
/// re-exporting a forbidden library does not hide it. Forbidden identifiers (`DateTime.now`, ...) need
/// the resolved tree and are looked up in `ilchon_core/lib/src`; real clocks and real-time waits in the
/// folders `arch_rules.dart` names.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:path/path.dart' as p;

import 'arch_rules.dart';
import 'check_arch_manifests.dart' show Violation, Workspace, WorkspaceMember, checkManifests, reportViolations;

export 'check_arch_manifests.dart' show Violation;

Future<void> main(List<String> args) async {
  final clock = Stopwatch()..start();
  final manifestsOnly = args.firstOrNull == '--manifests-only';
  final rootArg = manifestsOnly ? args.skip(1).firstOrNull : args.firstOrNull;
  final root = p.normalize(p.absolute(rootArg ?? '.'));
  final violations = manifestsOnly ? checkManifests(Workspace.load(root)) : await check(root);
  reportViolations(violations, clock);
}

/// Runs every rule over the workspace at [root]. [resolve] false skips the rules that need the resolved tree.
Future<List<Violation>> check(String root, {bool resolve = true}) async {
  final workspace = Workspace.load(p.normalize(p.absolute(root)));
  final out = checkManifests(workspace).toList();
  for (final member in workspace.members) {
    out.addAll(_checkFiles(workspace, member));
    out.addAll(_checkWaitUntilImports(workspace, member));
  }
  if (resolve) {
    out.addAll(await _checkResolved(workspace));
  }
  return out;
}

/// Folders directly under a member that hold tool output, not source. Nowhere else is a folder skipped:
/// a `build/` or `.hidden/` folder inside `lib/` is scanned like any other.
const _outputFolders = {'build', '.dart_tool'};

/// The folder of [member] that is scanned: `tool/` for the root, the whole folder for every other member.
String _scannedFolder(WorkspaceMember member) => member.isRoot ? p.join(member.dir, 'tool') : member.dir;

/// Dart files that belong to [member], without its tool output and the must-not-compile fixtures.
List<String> _dartFiles(WorkspaceMember member) {
  final base = _scannedFolder(member);
  if (!Directory(base).existsSync()) return const [];
  return [
    for (final f in Directory(base).listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart'))
        if (!_isOutput(member, base, f.path)) f.path,
  ]..sort();
}

bool _isOutput(WorkspaceMember member, String base, String file) {
  final parts = p.split(p.relative(file, from: base));
  if (_outputFolders.contains(parts.first)) return true;
  return !member.isRoot && p.isWithin(p.join(base, 'test', 'no_compile'), file);
}

// ---------------------------------------------------------------------------------------------
// Directives: the import graph

/// One import, export or part, with the line it is on. A conditional import or export gives one edge per uri.
class _Edge {
  _Edge(this.kind, this.uri, this.line);

  /// `import`, `export`, `part` or `part of`.
  final String kind;
  final String uri;
  final int line;
}

final Map<String, List<_Edge>> _edgeCache = {};

List<_Edge> _edgesOf(String file) => _edgeCache.putIfAbsent(file, () {
  final content = File(file).readAsStringSync();
  final unit = parseString(content: content, path: file, throwIfDiagnostics: false).unit;
  final edges = <_Edge>[];
  for (final d in unit.directives) {
    final line = unit.lineInfo.getLocation(d.offset).lineNumber;
    switch (d) {
      case ImportDirective():
        edges.add(_Edge('import', d.uri.stringValue ?? '', line));
        for (final c in d.configurations) {
          edges.add(_Edge('import', c.uri.stringValue ?? '', line));
        }
      case ExportDirective():
        edges.add(_Edge('export', d.uri.stringValue ?? '', line));
        for (final c in d.configurations) {
          edges.add(_Edge('export', c.uri.stringValue ?? '', line));
        }
      case PartDirective():
        edges.add(_Edge('part', d.uri.stringValue ?? '', line));
      case PartOfDirective():
        edges.add(_Edge('part of', d.uri?.stringValue ?? d.libraryName?.toSource() ?? '', line));
      default:
        break;
    }
  }
  return edges;
});

/// Where a uri points.
sealed class _Target {}

/// `dart:io`, `package:flutter`: a library outside the workspace, named by its first segment.
class _Outside extends _Target {
  _Outside(this.key);
  final String key;
}

/// A Dart file in the workspace.
class _Inside extends _Target {
  _Inside(this.file, this.member);
  final String file;
  final WorkspaceMember member;
}

/// A uri the checker refuses to follow (`file:`, `http:`, `data:`, a relative path out of the package).
class _Unfollowable extends _Target {
  _Unfollowable(this.why);
  final String why;
}

_Target _resolve(Workspace ws, WorkspaceMember from, String file, String uri) {
  final u = Uri.tryParse(uri);
  if (u == null) return _Unfollowable('not a uri: $uri');
  if (u.scheme == 'dart') return _Outside('dart:${u.path.split('/').first}');
  if (u.scheme == 'package') {
    final name = u.pathSegments.first;
    final other = ws.memberNamed(name);
    if (other == null) return _Outside('package:$name');
    return _Inside(p.joinAll([other.lib, ...u.pathSegments.skip(1)]), other);
  }
  if (u.hasScheme) return _Unfollowable('uri scheme ${u.scheme}: is not allowed');
  final target = p.normalize(p.join(p.dirname(file), uri));
  final base = from.isRoot ? p.join(from.dir, 'tool') : from.dir;
  if (!p.isWithin(base, target)) return _Unfollowable('$uri leaves the package folder');
  return _Inside(target, from);
}

/// What importing [target] puts in the importer's reach: the target itself and everything it re-exports,
/// followed through every `export` and every conditional `export`.
/// Each entry says where it came from ([_Reach.via]) so a message can name the re-exporting file.
class _Reach {
  _Reach(this.target, this.via);
  final _Target target;
  final String? via;
}

List<_Reach> _reach(Workspace ws, WorkspaceMember from, _Target start) {
  final out = <_Reach>[];
  final seen = <String>{};
  void visit(_Target t, String? via) {
    final key = switch (t) {
      _Outside(:final key) => key,
      _Inside(:final file) => file,
      _Unfollowable(:final why) => why,
    };
    if (!seen.add(key)) return;
    out.add(_Reach(t, via));
    if (t is _Inside && File(t.file).existsSync()) {
      for (final e in _edgesOf(t.file)) {
        if (e.kind == 'export') visit(_resolve(ws, t.member, t.file, e.uri), ws.rel(t.file));
      }
    }
  }

  visit(start, null);
  return out;
}

/// `lib/src/<layer>/<zone>/...` of ilchon_core, or null parts when [file] is not under `lib/src`.
({String? layer, String? zone, String relInZone}) _place(WorkspaceMember core, String file) {
  final parts = p.split(p.relative(file, from: p.join(core.lib, 'src')));
  if (parts.first == '..') return (layer: null, zone: null, relInZone: '');
  final layer = parts.length > 1 ? parts[0] : null;
  final zone = layer == 'domain' && parts.length > 2 ? parts[1] : null;
  return (layer: layer, zone: zone, relInZone: parts.skip(layer == 'domain' ? 2 : 1).join('/'));
}

/// Words of an identifier, split at `_` and at capitals (`HTMLParser` gives `HTML`, `Parser`), in lower case.
List<String> _words(String name) => [
  for (final m in RegExp(r'[A-Z]+(?![a-z])|[A-Z]?[a-z]+|\d+').allMatches(name)) m[0]!.toLowerCase(),
];

bool _hasWords(List<String> words, List<String> run) {
  for (var i = 0; i + run.length <= words.length; i++) {
    if (Iterable<int>.generate(run.length).every((j) => words[i + j] == run[j])) return true;
  }
  return false;
}

/// Names no file of the apps and packages may use: an unload handler, `Clipboard.getData`, the banned words.
/// Read from the token stream, so comments never match.
Iterable<Violation> _checkBannedNames(String file, String at) sync* {
  final unit = parseString(content: File(file).readAsStringSync(), path: file, throwIfDiagnostics: false).unit;
  final lines = unit.lineInfo;
  for (Token? t = unit.beginToken; t != null && !t.isEof; t = t.next) {
    final line = lines.getLocation(t.offset).lineNumber;
    if (t.type == TokenType.STRING) {
      final text = t.lexeme.replaceAll(RegExp('[\'"]'), '').toLowerCase();
      if (bannedEventNames.contains(text)) yield Violation(at, line, 'banned-name', 'no unload handler: event "$text"');
    } else if (t.isIdentifier || t.isKeyword) {
      final name = t.lexeme;
      if (bannedHandlerNames.contains(name.replaceAll('_', '').toLowerCase())) {
        yield Violation(at, line, 'banned-name', 'no unload handler: $name');
      }
      final words = _words(name);
      for (final run in bannedIdentifierWords) {
        if (_hasWords(words, run)) {
          yield Violation(at, line, 'banned-name', 'identifier $name contains the banned words ${run.join(' ')}');
        }
      }
      final next = t.next;
      final member = next?.next;
      if (next != null &&
          member != null &&
          next.type == TokenType.PERIOD &&
          bannedMemberUses.contains('$name.${member.lexeme}')) {
        yield Violation(at, line, 'banned-name', 'may not use $name.${member.lexeme}');
      }
    }
  }
}

final _internalIds = [for (final pattern in internalIdPatterns) RegExp(pattern)];

/// Comments (`//`, `///`, `/* */`) may not cite an internal tracking number: they are read in place, so they
/// say the reason or cite a public issue. Strings and identifiers are never read.
Iterable<Violation> _checkInternalIds(String file, String at) sync* {
  final unit = parseString(content: File(file).readAsStringSync(), path: file, throwIfDiagnostics: false).unit;
  final lines = unit.lineInfo;
  for (Token? t = unit.beginToken; t != null; t = t.isEof ? null : t.next) {
    for (Token? c = t.precedingComments; c != null; c = c.next) {
      for (final id in _internalIds) {
        for (final hit in id.allMatches(c.lexeme)) {
          // A block comment spans lines: report the line the match is on.
          final line = lines.getLocation(c.offset + hit.start).lineNumber;
          yield Violation(
            at,
            line,
            'internal-id',
            'comment cites an internal id (${hit[0]}): say the reason here, or cite a public issue (#N)',
          );
        }
      }
    }
  }
}

class _SemanticsHandleVisitor extends RecursiveAstVisitor<void> {
  final hits = <MethodInvocation>[];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target != null && node.methodName.name == semanticsHandleCall) hits.add(node);
    super.visitMethodInvocation(node);
  }
}

/// A test takes no semantics handle: `testWidgets` already enables semantics and disposes it after the body.
Iterable<Violation> _checkSemanticsHandles(String file, String at) sync* {
  final unit = parseString(content: File(file).readAsStringSync(), path: file, throwIfDiagnostics: false).unit;
  final visitor = _SemanticsHandleVisitor();
  unit.accept(visitor);
  for (final node in visitor.hits) {
    yield Violation(
      at,
      unit.lineInfo.getLocation(node.offset).lineNumber,
      'semantics-handle',
      'testWidgets already enables semantics (semanticsEnabled: true); delete the handle',
    );
  }
}

final _internalIdFileName = RegExp(internalIdInFileName);

/// A file name is read in every test report and stack trace, so it names the behaviour, not a decision number.
Iterable<Violation> _checkInternalIdInFileName(String at) sync* {
  final hit = _internalIdFileName.firstMatch(p.basename(at));
  if (hit == null) return;
  yield Violation(
    at,
    1,
    'internal-id',
    'file name cites an internal id (${hit[0]!.replaceFirst('_', '')}): name the behaviour it checks instead',
  );
}

Iterable<Violation> _checkDesignTokens(String file, String path) {
  final unit = parseString(content: File(file).readAsStringSync(), path: file, throwIfDiagnostics: false).unit;
  final visitor = _DesignTokenVisitor();
  unit.accept(visitor);
  return [
    for (final (node, value) in visitor.violations)
      Violation(path, unit.lineInfo.getLocation(node.offset).lineNumber, 'rule h', 'use a design token for $value'),
  ];
}

num? _numberLiteral(Expression expression) => switch (expression) {
  IntegerLiteral(:final value) => value,
  DoubleLiteral(:final value) => value,
  ParenthesizedExpression(:final expression) => _numberLiteral(expression),
  PrefixExpression(:final operator, :final operand) when operator.lexeme == '-' => switch (_numberLiteral(operand)) {
    final num value => -value,
    null => null,
  },
  _ => null,
};

String? _lastIdentifier(Expression? expression) => switch (expression) {
  SimpleIdentifier(:final name) => name,
  PrefixedIdentifier(:final identifier) => identifier.name,
  PropertyAccess(:final propertyName) => propertyName.name,
  _ => null,
};

class _DesignTokenVisitor extends RecursiveAstVisitor<void> {
  final violations = <(AstNode, String)>[];

  void _call(AstNode node, String owner, String? member, ArgumentList arguments) {
    final forbidden = switch ((owner, member)) {
      ('Color' || 'Cubic', null) => true,
      ('EdgeInsets', _) ||
      ('BorderRadius', 'circular') ||
      ('Offset', _) => arguments.arguments.any((argument) => _numberLiteral(argument.argumentExpression) != null),
      ('Duration', null) => arguments.arguments.whereType<NamedArgument>().any(
        (argument) => argument.name.lexeme == 'milliseconds',
      ),
      _ => false,
    };
    if (forbidden) violations.add((node, member == null ? owner : '$owner.$member'));
  }

  void _curve(Expression? owner, SimpleIdentifier member, AstNode node) {
    if (_lastIdentifier(owner) == 'Curves' && member.name != 'linear') {
      violations.add((node, 'Curves.${member.name}'));
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final constructor = node.constructorName;
    final type = constructor.type.name.lexeme;
    final prefix = constructor.type.importPrefix?.name.lexeme;
    final name = constructor.name?.name;
    // The parser can represent an unresolved two-part constructor as a prefixed type.
    if (name == null && (prefix == 'EdgeInsets' || prefix == 'BorderRadius' || prefix == 'Offset')) {
      _call(node, prefix!, type, node.argumentList);
    } else {
      _call(node, type, name, node.argumentList);
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final member = node.methodName.name;
    final owner = _lastIdentifier(node.target);
    if (owner != null) _call(node, owner, member, node.argumentList);
    _call(node, member, null, node.argumentList);
    super.visitMethodInvocation(node);
  }

  @override
  void visitNamedArgument(NamedArgument node) {
    final number = _numberLiteral(node.argumentExpression);
    final name = node.name.lexeme;
    if (number != null && (name == 'fontSize' || (name == 'opacity' && (number < 0 || number > 1)))) {
      violations.add((node, name));
    }
    super.visitNamedArgument(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _curve(node.prefix, node.identifier, node);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _curve(node.target, node.propertyName, node);
    super.visitPropertyAccess(node);
  }
}

bool _isVendoredDesignFile(WorkspaceMember member, String file) =>
    member.name == 'ilchon_design' && p.isWithin(p.join(member.lib, 'src', vendoredDesignFolder), file);

Iterable<Violation> _checkFiles(Workspace ws, WorkspaceMember member) sync* {
  final rule = packageRules[member.name];
  if (rule == null) return;
  final core = member.name == 'ilchon_core';
  if (core) yield* _checkLayout(ws, member);

  for (final file in _dartFiles(member)) {
    final at = ws.rel(file);
    final inLib = p.isWithin(member.lib, file);
    if (!member.isRoot) yield* _checkBannedNames(file, at);
    if (!file.endsWith('.g.dart')) yield* _checkInternalIds(file, at);
    yield* _checkInternalIdInFileName(at);
    if (p.isWithin(p.join(_scannedFolder(member), 'test'), file)) yield* _checkSemanticsHandles(file, at);
    if (inLib &&
        designTokenPackages.contains(member.name) &&
        p.basename(file) != generatedDesignTokens &&
        !_isVendoredDesignFile(member, file)) {
      yield* _checkDesignTokens(file, at);
    }
    final allowedPackages = {member.name, ...rule.dependencies, if (!inLib) ...rule.devDependencies};
    for (final e in _edgesOf(file)) {
      if (e.kind == 'part' || e.kind == 'part of') {
        yield Violation(at, e.line, 'part', 'part files hide a file\'s real layer; use a library per file');
        continue;
      }
      final target = _resolve(ws, member, file, e.uri);
      if (target is _Unfollowable) {
        yield Violation(at, e.line, 'uri', target.why);
        continue;
      }
      for (final reach in _reach(ws, member, target)) {
        final through = reach.via == null ? '' : ' (re-exported by ${reach.via})';
        final what = switch (reach.target) {
          _Outside(:final key) => key,
          _Inside(:final file) => ws.rel(file),
          _Unfollowable(:final why) => why,
        };
        yield* _checkReach(
          ws,
          member,
          rule,
          file,
          at,
          e,
          inLib,
          allowedPackages,
          reach,
          what,
          through,
          isDirect: reach.via == null,
        );
        if (core && inLib) {
          yield* _checkLayers(ws, member, file, at, e, reach, what, through, isDirect: reach.via == null);
        }
      }
    }
  }
}

/// Rules that look at what is reachable, wherever the file is in a member.
Iterable<Violation> _checkReach(
  Workspace ws,
  WorkspaceMember member,
  PackageRule rule,
  String file,
  String at,
  _Edge e,
  bool inLib,
  Set<String> allowedPackages,
  _Reach reach,
  String what,
  String through, {
  required bool isDirect,
}) sync* {
  final target = reach.target;
  if (target is _Unfollowable) {
    yield Violation(at, e.line, 'uri', '${target.why}$through');
    return;
  }
  if ((rule.pure || (member.name == 'ilchon_marmot_host' && inLib)) &&
      target is _Outside &&
      forbiddenInPure.contains(target.key)) {
    yield Violation(at, e.line, 'forbidden-lib', '${member.name} may not reach ${target.key}$through');
  }
  if (member.name == 'ilchon_design' && inLib && target is _Outside && forbiddenInDesign.contains(target.key)) {
    yield Violation(at, e.line, 'forbidden-lib', '${member.name} may not reach ${target.key}$through');
  }
  if (target is _Outside && target.key.startsWith('package:') && isDirect) {
    final name = target.key.substring('package:'.length);
    if (!allowedPackages.contains(name)) {
      yield Violation(at, e.line, 'dependency', '${member.name} may not import $name here');
    }
  }
  final isCoreEntry = member.name == 'ilchon_core' && p.equals(file, p.join(member.lib, 'ilchon_core.dart'));
  if (isCoreEntry && e.kind == 'export' && isDirect && target is _Outside) {
    yield Violation(at, e.line, 'surface', 'ilchon_core.dart exports only files under lib/src');
  }
  if (target is _Inside) {
    final other = target.member;
    if (isDirect && other != member && !allowedPackages.contains(other.name)) {
      yield Violation(at, e.line, 'dependency', '${member.name} may not import ${other.name} here');
    }
    final otherSrc = p.join(other.lib, 'src');
    if (isDirect && other != member && p.isWithin(otherSrc, target.file)) {
      yield Violation(at, e.line, 'surface', 'package:${other.name}/src is private to ${other.name}');
    }
    if (inLib &&
        member.name != 'ilchon_testkit' &&
        other.name == 'ilchon_core' &&
        p.equals(target.file, p.join(other.lib, 'testing.dart'))) {
      yield Violation(at, e.line, 'testing', 'testing.dart is for ilchon_testkit and tests only$through');
    }
    if (isCoreEntry && e.kind == 'export' && isDirect) {
      if (!p.isWithin(p.join(member.lib, 'src'), target.file)) {
        yield Violation(at, e.line, 'surface', 'ilchon_core.dart exports only files under lib/src');
      }
    }
  }
}

/// `lib/` holds two files; `lib/src/` holds `domain/` and `application/`; the public file shows what it exports.
Iterable<Violation> _checkLayout(Workspace ws, WorkspaceMember core) sync* {
  final lib = Directory(core.lib);
  if (!lib.existsSync()) return;
  for (final f in lib.listSync()) {
    final name = p.basename(f.path);
    if (f is File && name.endsWith('.dart') && !coreEntryPoints.contains(name)) {
      yield Violation(ws.rel(f.path), 1, 'surface', 'only ${coreEntryPoints.join(' and ')} may sit directly in lib/');
    }
    if (f is Directory && name != 'src') {
      yield Violation(ws.rel(f.path), 1, 'surface', 'lib/ holds src/ and the entry files only');
    }
  }
  final src = Directory(p.join(core.lib, 'src'));
  if (src.existsSync()) {
    for (final f in src.listSync()) {
      final name = p.basename(f.path);
      if (f is Directory && coreLayers.contains(name)) continue;
      yield Violation(ws.rel(f.path), 1, 'layout', 'lib/src holds only ${coreLayers.join(' and ')}');
    }
  }
  final domainDir = Directory(p.join(core.lib, 'src', 'domain'));
  if (domainDir.existsSync()) {
    for (final f in domainDir.listSync().whereType<Directory>()) {
      final zone = p.basename(f.path);
      if (!zoneMap.containsKey(zone) && !openZones.contains(zone)) {
        yield Violation(ws.rel(f.path), 1, 'zone', 'zone $zone has no row in zoneMap (tool/arch_rules.dart)');
      }
    }
  }
  final entry = File(p.join(core.lib, 'ilchon_core.dart'));
  if (entry.existsSync()) {
    final unit = parseString(content: entry.readAsStringSync(), path: entry.path, throwIfDiagnostics: false).unit;
    for (final d in unit.directives.whereType<ExportDirective>()) {
      if (!d.combinators.any((c) => c is ShowCombinator)) {
        yield Violation(
          ws.rel(entry.path),
          unit.lineInfo.getLocation(d.offset).lineNumber,
          'surface',
          'every export of ilchon_core.dart names what it shows',
        );
      }
    }
  }
}

/// Layer and zone rules for imports and re-exports between files of ilchon_core.
Iterable<Violation> _checkLayers(
  Workspace ws,
  WorkspaceMember core,
  String file,
  String at,
  _Edge e,
  _Reach reach,
  String what,
  String through, {
  required bool isDirect,
}) sync* {
  final target = reach.target;
  if (target is! _Inside || target.member != core) return;
  final from = _place(core, file);
  final to = _place(core, target.file);
  if (from.layer == null || to.layer == null) return;

  if (from.layer == 'domain' && to.layer == 'application') {
    yield Violation(at, e.line, 'layer', 'domain may not reach application: $what$through');
    return;
  }
  if (from.layer == 'domain' && to.layer == 'domain' && from.zone != to.zone) {
    final z = to.zone;
    if (z == null || openZones.contains(z)) return;
    if (!(zoneMap[from.zone] ?? const {}).contains(z)) {
      yield Violation(at, e.line, 'zone', 'zone ${from.zone} may not use zone $z: $what$through');
    } else if (isDirect && to.relInZone != '$z.dart') {
      yield Violation(at, e.line, 'zone', 'zone ${from.zone} may use only $z/$z.dart of zone $z: $what$through');
    }
  }
  if (from.layer == 'application' && to.layer == 'domain') {
    final z = to.zone;
    if (z != null && !openZones.contains(z) && isDirect && to.relInZone != '$z.dart') {
      yield Violation(at, e.line, 'zone', 'application may use only $z/$z.dart of zone $z: $what$through');
    }
  }
}

// ---------------------------------------------------------------------------------------------
// Resolved tree checks: single shared AnalysisContextCollection across all rules

List<String> _minimalIncludedPaths(Iterable<String> rawPaths) {
  final normalized = {for (final path in rawPaths) p.normalize(p.absolute(path))}.toList()
    ..sort((a, b) {
      final len = a.length.compareTo(b.length);
      return len != 0 ? len : a.compareTo(b);
    });
  final out = <String>[];
  for (final candidate in normalized) {
    if (out.any((parent) => p.equals(parent, candidate) || p.isWithin(parent, candidate))) continue;
    out.add(candidate);
  }
  return out;
}

/// Runs identifier, real-time/clock, navigation, and must-not-compile checks under one context collection.
Future<List<Violation>> _checkResolved(Workspace ws) async {
  final identifierTargets = <(WorkspaceMember, String, List<String>)>[
    for (final member in ws.members.where((m) => m.name == 'ilchon_core'))
      if (Directory(p.join(member.lib, 'src')).existsSync())
        (
          member,
          p.join(member.lib, 'src'),
          _dartFiles(member).where((f) => p.isWithin(p.join(member.lib, 'src'), f)).toList(),
        ),
  ];

  final excused = p.join(ws.root, waitUntilPath);
  final clockFiles = <String>{
    for (final m in ws.members.where((m) => m.name == 'ilchon_core' || m.name == 'ilchon_testkit'))
      for (final folder in clockFolders) ..._dartFilesIn(p.join(m.dir, folder)),
  };
  final realTimeFiles = <String>{
    for (final parent in realTimeParents)
      if (Directory(p.join(ws.root, parent)).existsSync())
        for (final d in Directory(p.join(ws.root, parent)).listSync().whereType<Directory>())
          ..._dartFilesIn(p.join(d.path, 'test')),
    ..._dartFilesIn(p.join(ws.root, 'tool', 'test')),
  }..removeWhere((f) => p.split(p.relative(f, from: ws.root)).any(realTimeFolders.contains));
  final timeFiles = {...clockFiles, ...realTimeFiles}.where((f) => !p.equals(f, excused)).toList()..sort();

  final features = ws.memberNamed('ilchon_features');
  final design = ws.memberNamed('ilchon_design');
  final featureFiles = features == null ? const <String>[] : _dartFiles(features);
  final coconutDir = design == null ? null : p.join(design.lib, 'src', vendoredDesignFolder);
  final coconutFiles = coconutDir == null ? const <String>[] : _dartFilesIn(coconutDir);
  final navFiles = [...featureFiles, ...coconutFiles];

  final mustNotCompileFiles = [
    for (final m in ws.members.where((m) => !m.isRoot))
      if (Directory(p.join(m.dir, 'test', 'no_compile')).existsSync())
        for (final f in Directory(p.join(m.dir, 'test', 'no_compile')).listSync())
          if (f is File && f.path.endsWith('.dart')) f.path,
  ]..sort();

  final includedPaths = _minimalIncludedPaths([
    for (final (_, src, files) in identifierTargets)
      if (files.isNotEmpty) src,
    ...timeFiles,
    if (featureFiles.isNotEmpty && features != null) features.dir,
    if (coconutFiles.isNotEmpty && coconutDir != null) coconutDir,
    ...mustNotCompileFiles,
  ]);
  if (includedPaths.isEmpty) return const [];

  final out = <Violation>[];
  final collection = AnalysisContextCollection(includedPaths: includedPaths);
  final resolvedCache = <String, ResolvedUnitResult?>{};

  Future<ResolvedUnitResult?> resolvedUnit(String file) async {
    final key = p.normalize(p.absolute(file));
    if (resolvedCache.containsKey(key)) return resolvedCache[key];
    final result = await collection.contextFor(key).currentSession.getResolvedUnit(key);
    return resolvedCache[key] = result is ResolvedUnitResult ? result : null;
  }

  try {
    for (final (member, _, files) in identifierTargets) {
      for (final file in files) {
        final layer = _place(member, file).layer;
        final banned = switch (layer) {
          'domain' => forbiddenInDomain,
          'application' => forbiddenInApplication,
          _ => const <String>{},
        };
        final result = await resolvedUnit(file);
        if (result == null) continue;
        final at = ws.rel(file);
        result.unit.accept(
          _ForbiddenUse(banned, layer == 'domain', false, (offset, what) {
            out.add(
              Violation(at, result.lineInfo.getLocation(offset).lineNumber, 'identifier', '$layer may not use $what'),
            );
          }),
        );
      }
    }

    if (timeFiles.isNotEmpty) {
      final timeOut = <String, Violation>{};
      for (final file in timeFiles) {
        final result = await resolvedUnit(file);
        if (result == null) continue;
        final at = ws.rel(file);
        for (final (rule, wanted, banned, runAsync) in [
          ('d-clock', clockFiles, forbiddenClockIdentifiers, false),
          ('real-time', realTimeFiles, forbiddenRealTimeIdentifiers, true),
        ]) {
          if (!wanted.contains(file)) continue;
          result.unit.accept(
            _ForbiddenUse(banned, false, runAsync, (offset, what) {
              final v = Violation(at, result.lineInfo.getLocation(offset).lineNumber, rule, 'may not use $what');
              timeOut[v.toString()] = v;
            }),
          );
        }
      }
      out.addAll(timeOut.values);
    }

    if (navFiles.isNotEmpty) {
      final navOut = <String, Violation>{};
      for (final file in navFiles) {
        final result = await resolvedUnit(file);
        if (result == null) continue;
        result.unit.accept(
          _NavigationUse((offset, rule, message) {
            final violation = Violation(ws.rel(file), result.lineInfo.getLocation(offset).lineNumber, rule, message);
            navOut[violation.toString()] = violation;
          }),
        );
      }
      out.addAll(navOut.values);
    }

    for (final file in mustNotCompileFiles) {
      final key = p.normalize(p.absolute(file));
      final at = ws.rel(file);
      final want = RegExp(r'^// expect: (\w+)').firstMatch(File(file).readAsStringSync())?.group(1);
      final result = await collection.contextFor(key).currentSession.getErrors(key);
      final got = result is ErrorsResult
          ? {for (final d in result.diagnostics) d.diagnosticCode.lowerCaseName}
          : <String>{};
      if (want == null) {
        out.add(Violation(at, 1, 'must-not-compile', 'the first line must be "// expect: <error code>"'));
      } else if (!got.contains(want)) {
        out.add(
          Violation(
            at,
            1,
            'must-not-compile',
            'expected $want, the analyzer reported ${got.isEmpty ? 'nothing' : got.join(', ')}',
          ),
        );
      }
    }
  } finally {
    await collection.dispose();
  }
  return out;
}

abstract class _ResolvedUse extends RecursiveAstVisitor<void> {
  void _element(Element? element, int offset);

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    _element(node.element, node.offset);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitNamedType(NamedType node) {
    _element(node.element, node.offset);
    super.visitNamedType(node);
  }

  @override
  void visitConstructorName(ConstructorName node) {
    _element(node.element, node.offset);
    super.visitConstructorName(node);
  }
}

class _ForbiddenUse extends _ResolvedUse {
  _ForbiddenUse(this.banned, this.noAsync, this.matchRunAsync, this.report);

  final Set<String> banned;
  final bool noAsync;

  /// Also report `WidgetTester.runAsync`, by name.
  final bool matchRunAsync;
  final void Function(int offset, String what) report;

  @override
  void _element(Element? e, int offset) {
    if (e == null) return;
    if (matchRunAsync && e.name == 'runAsync' && e.enclosingElement?.name == 'WidgetTester') {
      report(offset, realTimeRunAsync);
    }
    final lib = e.library?.uri.toString() ?? '';
    final owner = e.enclosingElement;
    final keys = {'$lib::${e.name}', if (owner is InterfaceElement) '$lib::${owner.name}.${e.name}'};
    for (final k in keys) {
      if (banned.contains(k)) report(offset, k.split('::').last);
    }
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    super.visitSimpleIdentifier(node);
    if (matchRunAsync && node.name == 'runAsync' && node.element == null && _isMemberAccess(node)) {
      report(node.offset, realTimeRunAsync);
    }
  }

  static bool _isMemberAccess(SimpleIdentifier node) => switch (node.parent) {
    MethodInvocation(:final target, :final methodName) => target != null && methodName == node,
    PrefixedIdentifier(:final identifier) => identifier == node,
    PropertyAccess(:final propertyName) => propertyName == node,
    _ => false,
  };

  @override
  void visitBlockFunctionBody(BlockFunctionBody node) {
    if (noAsync && node.isAsynchronous) report(node.offset, 'async functions');
    super.visitBlockFunctionBody(node);
  }

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) {
    if (noAsync && node.isAsynchronous) report(node.offset, 'async functions');
    super.visitExpressionFunctionBody(node);
  }
}

class _NavigationUse extends _ResolvedUse {
  _NavigationUse(this.report);

  final void Function(int offset, String rule, String message) report;

  @override
  void _element(Element? element, int offset) {
    final library = element?.library?.uri.toString();
    if (element == null || library == null) return;
    final owner = element.enclosingElement;
    final name = switch (element) {
      ConstructorElement() => owner?.name,
      _ when owner is InterfaceElement => '${owner.name}.${element.name}',
      _ => element.name,
    };
    if (library.startsWith(goRouterLibraryPrefix)) {
      report(offset, 'arch:nav-imperative', 'may not use go_router symbol $name');
    }
    for (final entry in navigationIdentifiers.entries) {
      if (entry.value[library]?.contains(name) ?? false) {
        report(offset, entry.key, 'may not use $name');
      }
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final owner = node.constructorName.element?.enclosingElement;
    final library = owner?.library.uri.toString();
    if (owner != null && library != null) {
      final arguments = node.argumentList.arguments.whereType<NamedArgument>();
      if ('$library::${owner.name}' == popScopeIdentifier &&
          arguments.any((arg) => arg.name.lexeme == 'canPop' && _isFalse(arg.argumentExpression))) {
        report(node.offset, 'arch:nav-popscope', 'PopScope may not set canPop to false');
      }
      if ((navigationRouteTypes[library]?.contains(owner.name) ?? false) &&
          !arguments.any((arg) => arg.name.lexeme == 'settings' && _isPage(arg.argumentExpression.staticType))) {
        report(node.offset, 'arch:nav-imperative', 'may not create ${owner.name} without Page settings');
      }
    }
    super.visitInstanceCreationExpression(node);
  }

  static bool _isFalse(Expression expression) => switch (expression.unParenthesized) {
    BooleanLiteral(value: false) => true,
    Identifier(element: VariableElement variable) => variable.computeConstantValue()?.toBoolValue() == false,
    _ => false,
  };

  static bool _isPage(DartType? type) =>
      type is InterfaceType &&
      [type, ...type.allSupertypes].any(
        (candidate) =>
            candidate.element.name == 'Page' && candidate.element.library.uri.toString() == flutterNavigatorLibrary,
      );
}

// ---------------------------------------------------------------------------------------------
// Real time: clocks in core and testkit, waiting in tests

/// Dart files of [dir], recursively; none when it does not exist.
List<String> _dartFilesIn(String dir) => !Directory(dir).existsSync()
    ? const []
    : [
        for (final f in Directory(dir).listSync(recursive: true))
          if (f is File && f.path.endsWith('.dart') && !p.split(p.relative(f.path, from: dir)).contains('.dart_tool'))
            f.path,
      ];

/// `wait_until.dart` is imported, or re-exported, only from `integration_test/` and `test_realtime/` folders.
Iterable<Violation> _checkWaitUntilImports(Workspace ws, WorkspaceMember member) sync* {
  final target = p.join(ws.root, waitUntilPath);
  for (final file in _dartFiles(member)) {
    if (p.split(p.relative(file, from: ws.root)).any(realTimeFolders.contains)) continue;
    for (final e in _edgesOf(file)) {
      if (e.kind == 'part' || e.kind == 'part of') continue;
      final t = _resolve(ws, member, file, e.uri);
      if (t is _Unfollowable) continue;
      if (_reach(ws, member, t).any((r) => r.target is _Inside && p.equals((r.target as _Inside).file, target))) {
        yield Violation(
          ws.rel(file),
          e.line,
          'd-clock',
          'wait_until.dart may be used only from integration_test/ and test_realtime/',
        );
      }
    }
  }
}
