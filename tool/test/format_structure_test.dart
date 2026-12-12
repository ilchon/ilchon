import 'dart:io';

import 'package:test/test.dart';

/// Names a move body may not use: time, randomness and every port.
const _alwaysForbidden = ['DateTime', 'Stopwatch', 'Random', 'Clock', 'Entropy', 'LockStore'];

/// Every `abstract interface class` under `packages/ilchon_core/lib/src/application/ports`, the ports a move must not
/// touch.
List<String> _portNames() {
  final names = <String>[];
  for (final file in Directory('packages/ilchon_core/lib/src/application/ports').listSync().whereType<File>()) {
    for (final m in RegExp(r'abstract interface class (\w+)').allMatches(file.readAsStringSync())) {
      names.add(m[1]!);
    }
  }
  return names;
}

/// The text of a function body that starts at [from], an expression after `=>` or a block.
String _bodyAt(String source, int from) {
  var i = from;
  while (source[i] == ' ' || source[i] == '\n') {
    i++;
  }
  if (source.startsWith('=>', i)) return source.substring(i, source.indexOf(';', i));
  var depth = 0;
  for (var j = i; j < source.length; j++) {
    if (source[j] == '{') depth++;
    if (source[j] == '}' && --depth == 0) return source.substring(i, j + 1);
  }
  return source.substring(i);
}

/// What is wrong with the moves declared in [source], one line each; empty when the structure holds.
List<String> structureProblems(String source) {
  final problems = <String>[];
  final forbidden = [..._alwaysForbidden, ..._portNames()];

  // Every `migrate<N>To<M>` declaration is a step of one, and its body is pure.
  final declaration = RegExp(r'Map<String, Uint8List\?> (migrate(\d+)To(\d+))\(');
  for (final m in declaration.allMatches(source)) {
    final name = m[1]!;
    final from = int.parse(m[2]!);
    final to = int.parse(m[3]!);
    // The one identity move that stands in before the first real one.
    final identity = from == 1 && to == 1;
    if (to != from + 1 && !identity) problems.add('$name is not N to N+1');
    final params = source.indexOf(')', m.end);
    final body = _bodyAt(source, params + 1);
    for (final word in forbidden) {
      if (RegExp('\\b$word\\b').hasMatch(body)) problems.add('$name uses $word');
    }
  }

  // The registry lists moves under the number they start from, with no gap.
  final registry = RegExp(r'Map<int, Migration> migrations = \{([^}]*)\};').firstMatch(source);
  if (registry == null) {
    problems.add('no registry');
  } else {
    final numbers = <int>[];
    for (final entry in registry[1]!.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty)) {
      final m = RegExp(r'^(\d+):\s*migrate(\d+)To(\d+)$').firstMatch(entry);
      if (m == null) {
        problems.add('registry entry "$entry" is not N: migrateNToN+1');
        continue;
      }
      final key = int.parse(m[1]!);
      numbers.add(key);
      if (int.parse(m[2]!) != key || int.parse(m[3]!) != key + 1) {
        problems.add('registry entry "$entry" is not N to N+1');
      }
    }
    for (var i = 1; i < numbers.length; i++) {
      if (numbers[i] != numbers[i - 1] + 1) {
        problems.add('registry numbers skip from ${numbers[i - 1]} to ${numbers[i]}');
      }
    }
  }
  return problems;
}

void main() {
  group('ST-NEW-9 the moves have the shape the contract asks for', () {
    test('the moves in the source are N to N+1 with consecutive numbers and pure bodies', () {
      final source = File('packages/ilchon_core/lib/src/application/storage/format.dart').readAsStringSync();

      expect(structureProblems(source), isEmpty);
    });

    test('the check finds a move that skips a number', () {
      expect(
        structureProblems('''
Map<int, Migration> migrations = {1: migrate1To3};
Map<String, Uint8List?> migrate1To3(Map<String, Uint8List?> input) => input;
'''),
        isNotEmpty,
      );
    });

    test('the check finds a registry with a gap', () {
      expect(
        structureProblems('''
Map<int, Migration> migrations = {1: migrate1To2, 3: migrate3To4};
Map<String, Uint8List?> migrate1To2(Map<String, Uint8List?> input) => input;
Map<String, Uint8List?> migrate3To4(Map<String, Uint8List?> input) => input;
'''),
        isNotEmpty,
      );
    });

    for (final word in ['DateTime', 'Random', 'Clock', 'Entropy', 'SecureKv', 'HttpPort']) {
      test('the check finds a move that uses $word', () {
        expect(
          structureProblems('''
Map<int, Migration> migrations = {1: migrate1To2};
Map<String, Uint8List?> migrate1To2(Map<String, Uint8List?> input) {
  final unused = $word;
  return input;
}
'''),
          contains('migrate1To2 uses $word'),
        );
      });
    }
  });
}
