/// Checks that public names in the application ports do not spell transport or crypto words.
///
/// Run `dart run tool/check_port_words.dart [--root directory]`.
/// The default root is `packages/ilchon_core/lib/src/application/ports`.
/// Each violation is `relative-path:line word name`. The last line is
/// `scanned N files, N violations`. Exit 1 when any violation is found.
/// Exit 2 when the root is missing, is not a directory, or contains no Dart files.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;

const String _defaultRoot = 'packages/ilchon_core/lib/src/application/ports';

/// First match wins. `relayEpoch` is `epoch`, not `relay`.
const List<String> _forbiddenWords = [
  'epoch',
  'mls',
  'marmot',
  'mdk',
  'commit',
  'welcome',
  'keypackage',
  'fanout',
  'relay',
];

/// A public name that contains a forbidden word.
final class PortWordViolation {
  /// A violation of [word] in [name] at [line] of [path].
  const PortWordViolation(this.path, this.line, this.word, this.name);

  /// Path relative to the scanned root.
  final String path;

  /// 1-based line of [name].
  final int line;

  /// The forbidden word, spelled as in the forbidden list.
  final String word;

  /// The declared name, in its source spelling.
  final String name;

  /// The line printed for this violation.
  String get message => '$path:$line $word $name';

  @override
  String toString() => message;
}

/// Violations in [source], labeled with [path].
///
/// [path] is stored on each violation and is not read from disk.
List<PortWordViolation> scanSource(String source, String path) {
  final unit = parseString(content: source, path: path, throwIfDiagnostics: false).unit;
  final visitor = _PortWordVisitor(path, unit);
  unit.accept(visitor);
  return visitor.violations;
}

void main(List<String> arguments) {
  exitCode = _run(arguments);
}

int _run(List<String> arguments) {
  final root = _rootFrom(arguments);
  if (root == null) return 2;

  final directory = Directory(root);
  if (!directory.existsSync()) {
    stderr.writeln(File(root).existsSync() ? 'root is not a directory: $root' : 'root does not exist: $root');
    stdout.writeln('scanned 0 files, 0 violations');
    return 2;
  }

  final rootPath = p.normalize(directory.absolute.path);
  final files = <({String path, File file})>[
    for (final entity in directory.listSync(recursive: true, followLinks: false))
      if (entity is File && p.extension(entity.path) == '.dart')
        (path: p.relative(p.normalize(entity.absolute.path), from: rootPath), file: entity),
  ]..sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    stderr.writeln('no Dart files under $root');
    stdout.writeln('scanned 0 files, 0 violations');
    return 2;
  }

  final found = <PortWordViolation>[];
  for (final (:path, :file) in files) {
    final String source;
    try {
      source = file.readAsStringSync();
    } on FileSystemException catch (error) {
      stderr.writeln('cannot read ${file.path}: $error');
      return 2;
    }
    found.addAll(scanSource(source, path));
  }
  for (final violation in found) {
    stdout.writeln(violation.message);
  }
  stdout.writeln('scanned ${files.length} files, ${found.length} violations');
  return found.isEmpty ? 0 : 1;
}

/// The root argument, or null when the arguments are not usable.
String? _rootFrom(List<String> arguments) {
  String? root;
  var index = 0;
  while (index < arguments.length) {
    final argument = arguments[index];
    if (argument != '--root') {
      stderr.writeln('unknown argument: $argument');
      return null;
    }
    if (index + 1 >= arguments.length || arguments[index + 1].isEmpty || arguments[index + 1].startsWith('--')) {
      stderr.writeln('missing value for --root');
      return null;
    }
    root = arguments[index + 1];
    index += 2;
  }
  return root ?? _defaultRoot;
}

String? _forbiddenWord(String name) {
  final lower = name.toLowerCase();
  for (final word in _forbiddenWords) {
    if (lower.contains(word)) return word;
  }
  return null;
}

bool _isPrivate(String name) => name.startsWith('_');

final class _PortWordVisitor extends RecursiveAstVisitor<void> {
  _PortWordVisitor(this.path, this._unit);

  final String path;
  final CompilationUnit _unit;
  final List<PortWordViolation> violations = [];

  void _record(String name, int offset, {required bool allowRelay}) {
    if (_isPrivate(name)) return;
    final word = _forbiddenWord(name);
    if (word == null) return;
    // Direct members of class NetworkStatus, and its constructor parameters, may say relay.
    if (allowRelay && word == 'relay') return;
    final line = _unit.lineInfo.getLocation(offset).lineNumber;
    violations.add(PortWordViolation(path, line, word, name));
  }

  void _recordParameters(FormalParameterList list, {required bool allowRelay}) {
    for (final parameter in list.parameters) {
      final name = parameter.name;
      if (name == null || _isPrivate(name.lexeme)) continue;
      _record(name.lexeme, name.offset, allowRelay: allowRelay);
      final suffix = parameter.functionTypedSuffix;
      if (suffix != null) _recordParameters(suffix.formalParameters, allowRelay: allowRelay);
    }
  }

  /// Class, mixin, enum, and extension type members are checked. Extension members are not.
  bool _isCheckedMember(AstNode node) {
    for (AstNode? current = node.parent; current != null; current = current.parent) {
      if (current is ClassDeclaration ||
          current is MixinDeclaration ||
          current is EnumDeclaration ||
          current is ExtensionTypeDeclaration) {
        return true;
      }
      if (current is ExtensionDeclaration || current is CompilationUnit) return false;
    }
    return false;
  }

  bool _allowsRelay(AstNode node) {
    for (AstNode? current = node.parent; current != null; current = current.parent) {
      if (current is ClassDeclaration) return current.namePart.typeName.lexeme == 'NetworkStatus';
      if (current is MixinDeclaration ||
          current is EnumDeclaration ||
          current is ExtensionTypeDeclaration ||
          current is ExtensionDeclaration ||
          current is CompilationUnit) {
        return false;
      }
    }
    return false;
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final name = node.namePart.typeName;
    _record(name.lexeme, name.offset, allowRelay: false);
    super.visitClassDeclaration(node);
  }

  @override
  void visitClassTypeAlias(ClassTypeAlias node) {
    _record(node.name.lexeme, node.name.offset, allowRelay: false);
    super.visitClassTypeAlias(node);
  }

  @override
  void visitMixinDeclaration(MixinDeclaration node) {
    _record(node.name.lexeme, node.name.offset, allowRelay: false);
    super.visitMixinDeclaration(node);
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    final name = node.namePart.typeName;
    _record(name.lexeme, name.offset, allowRelay: false);
    super.visitEnumDeclaration(node);
  }

  @override
  void visitExtensionTypeDeclaration(ExtensionTypeDeclaration node) {
    final name = node.namePart.typeName;
    _record(name.lexeme, name.offset, allowRelay: false);
    super.visitExtensionTypeDeclaration(node);
  }

  @override
  void visitGenericTypeAlias(GenericTypeAlias node) {
    _record(node.name.lexeme, node.name.offset, allowRelay: false);
    super.visitGenericTypeAlias(node);
  }

  @override
  void visitFunctionTypeAlias(FunctionTypeAlias node) {
    _record(node.name.lexeme, node.name.offset, allowRelay: false);
    super.visitFunctionTypeAlias(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (node.parent is CompilationUnit) {
      _record(node.name.lexeme, node.name.offset, allowRelay: false);
      if (!_isPrivate(node.name.lexeme)) {
        final parameters = node.functionExpression.parameters;
        if (parameters != null) _recordParameters(parameters, allowRelay: false);
      }
    }
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    for (final variable in node.variables.variables) {
      _record(variable.name.lexeme, variable.name.offset, allowRelay: false);
    }
    super.visitTopLevelVariableDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (_isCheckedMember(node)) {
      _record(node.name.lexeme, node.name.offset, allowRelay: _allowsRelay(node));
      if (!_isPrivate(node.name.lexeme)) {
        final parameters = node.parameters;
        if (parameters != null) _recordParameters(parameters, allowRelay: false);
      }
    }
    super.visitMethodDeclaration(node);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (_isCheckedMember(node)) {
      final allowRelay = _allowsRelay(node);
      for (final variable in node.fields.variables) {
        _record(variable.name.lexeme, variable.name.offset, allowRelay: allowRelay);
      }
    }
    super.visitFieldDeclaration(node);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    if (_isCheckedMember(node)) {
      final name = node.name;
      if (name != null) _record(name.lexeme, name.offset, allowRelay: false);
      if (name == null || !_isPrivate(name.lexeme)) {
        _recordParameters(node.parameters, allowRelay: _allowsRelay(node));
      }
    }
    super.visitConstructorDeclaration(node);
  }

  @override
  void visitPrimaryConstructorDeclaration(PrimaryConstructorDeclaration node) {
    if (_isCheckedMember(node)) {
      final name = node.constructorName?.name;
      if (name != null) _record(name.lexeme, name.offset, allowRelay: false);
      if (name == null || !_isPrivate(name.lexeme)) {
        _recordParameters(node.formalParameters, allowRelay: _allowsRelay(node));
      }
    }
    super.visitPrimaryConstructorDeclaration(node);
  }

  @override
  void visitEnumConstantDeclaration(EnumConstantDeclaration node) {
    _record(node.name.lexeme, node.name.offset, allowRelay: false);
    super.visitEnumConstantDeclaration(node);
  }
}
