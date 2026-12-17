import 'dart:io';

import 'package:test/test.dart';

import '../check_port_words.dart';

void expectOne(String source, String name, String word) {
  final hits = scanSource(source, 'sample.dart').where((hit) => hit.name == name).toList();
  expect(hits, hasLength(1), reason: 'hits for $name in $source: $hits');
  expect(hits.single.word, word, reason: source);
  expect(hits.single.path, 'sample.dart');
}

void main() {
  group('scanSource', () {
    final cases = <(String, String, String, String)>[
      ('class name', 'class MlsGroup {}', 'MlsGroup', 'mls'),
      ('mixin name', 'mixin MarmotBox {}', 'MarmotBox', 'marmot'),
      ('enum name', 'enum CommitKind { idle }', 'CommitKind', 'commit'),
      ('extension type name', 'extension type KeyPackageRef(int id) {}', 'KeyPackageRef', 'keypackage'),
      ('typedef name', 'typedef MdkToken = String;', 'MdkToken', 'mdk'),
      ('top-level function', 'void commitAll() {}', 'commitAll', 'commit'),
      ('top-level variable', 'final int fanout = 0;', 'fanout', 'fanout'),
      ('top-level getter', 'int get welcomeCount => 0;', 'welcomeCount', 'welcome'),
      ('top-level setter', 'set relayCount(int value) {}', 'relayCount', 'relay'),
      ('method name', 'class Box { void onWelcome() {} }', 'onWelcome', 'welcome'),
      ('field name', 'class Box { final int epoch = 0; }', 'epoch', 'epoch'),
      ('member getter', 'class Box { int get mlsGroup => 0; }', 'mlsGroup', 'mls'),
      ('member setter', 'class Box { set marmot(int value) {} }', 'marmot', 'marmot'),
      ('constructor name', 'class Box { Box.welcome(); }', 'welcome', 'welcome'),
      ('named parameter', 'void send({required String relayUrl}) {}', 'relayUrl', 'relay'),
      ('positional parameter', 'void send(String keyPackage) {}', 'keyPackage', 'keypackage'),
      ('optional positional parameter', 'void send([String? marmot]) {}', 'marmot', 'marmot'),
      ('this parameter', 'class Box { Box(this.fanout); }', 'fanout', 'fanout'),
      ('super parameter', 'class Child extends Base { Child(super.epoch); }', 'epoch', 'epoch'),
      ('enum value', 'enum Kind { marmot }', 'marmot', 'marmot'),
      ('extension type parameter', 'extension type Id(String relay) {}', 'relay', 'relay'),
      ('mixin field', 'mixin Box { final int epoch = 0; }', 'epoch', 'epoch'),
    ];
    for (final (kind, source, name, word) in cases) {
      test(kind, () => expectOne(source, name, word));
    }

    test('reports the line of the name', () {
      final hits = scanSource('class Box {\n  void onWelcome() {}\n}\n', 'ports/box.dart');
      expect(hits.single.message, 'ports/box.dart:2 welcome onWelcome');
    });

    test('uses the first matching forbidden word', () {
      expectOne('class RelayEpoch {}', 'RelayEpoch', 'epoch');
    });

    test('ignores private names, comments, strings, local variables, and import paths', () {
      const source = '''
import 'package:relay/relay.dart';
export 'relay.dart';

/// relay in a comment
final int _epoch = 0;

void _commitAll(String relayUrl) {}

class Box {
  final String _relayCache = 'mdk and welcome';
  void _send(String relayUrl) {}
  void ok() {
    final relay = 'commit';
    void onWelcome() {}
    relay;
    onWelcome();
  }
}
''';
      expect(scanSource(source, 'sample.dart'), isEmpty);
    });

    test('NetworkStatus allows relay on direct members and constructor parameters', () {
      const source = '''
class NetworkStatus {
  NetworkStatus({required this.relayCount, required this.epochCount});
  NetworkStatus.welcome();
  final int relayCount;
  final int epochCount;
  int get relaySeen => relayCount;
  void relay() {}
  void open({required String relayUrl}) {}
}

class Link {
  final int relayCount = 0;
}
''';
      expect(scanSource(source, 'status.dart').map((hit) => '${hit.word} ${hit.name}').toList(), [
        'epoch epochCount',
        'welcome welcome',
        'epoch epochCount',
        'relay relayUrl',
        'relay relayCount',
      ]);
    });

    test('relayCount in another class is a violation', () {
      expectOne('class Link { final int relayCount = 0; }', 'relayCount', 'relay');
    });

    test('a mixin named NetworkStatus does not allow relay', () {
      expectOne('mixin NetworkStatus { final int relayCount = 0; }', 'relayCount', 'relay');
    });

    test('the class name itself is not covered by the NetworkStatus exception', () {
      expectOne('class NetworkStatusRelay {}', 'NetworkStatusRelay', 'relay');
    });

    test('a public name inside a private class is checked', () {
      expectOne('class _Box { void relay() {} }', 'relay', 'relay');
    });

    test('parameters of a private constructor are ignored', () {
      expect(scanSource('class Box { Box._(String relayUrl); }', 'sample.dart'), isEmpty);
    });

    test('bad fixture source has a relay violation', () {
      final source = File('tool/test/fixtures/port_words/bad/relay_param.dart').readAsStringSync();
      final hits = scanSource(source, 'relay_param.dart');
      expect(hits.map((hit) => hit.name), ['relayUrl']);
      expect(hits.single.word, 'relay');
    });

    test('good fixture source has no violations', () {
      final source = File('tool/test/fixtures/port_words/good/network_status.dart').readAsStringSync();
      expect(scanSource(source, 'network_status.dart'), isEmpty);
    });
  });

  group('command', () {
    // Compile the analyzer dependency once, but keep separate processes for
    // each command's exit code, stdout and stderr.
    late String kernel;
    setUpAll(() async {
      final tmp = await Directory.systemTemp.createTemp('port_words');
      addTearDown(() => tmp.delete(recursive: true));
      kernel = '${tmp.path}/check_port_words.dill';
      final result = await Process.run(Platform.resolvedExecutable, [
        'compile',
        'kernel',
        'tool/check_port_words.dart',
        '-o',
        kernel,
      ]);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    });

    Future<ProcessResult> runChecker(List<String> args) => Process.run(Platform.resolvedExecutable, [kernel, ...args]);

    test('checks the application ports', () async {
      final result = await runChecker(const []);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      final output = result.stdout as String;
      expect(output, contains('scanned '));
      expect(output, isNot(contains('scanned 0 files')));
      expect(output.trimRight().split('\n').last, matches(RegExp(r'^scanned [1-9]\d* files, 0 violations$')));
    });

    test('bad fixture exits 1', () async {
      final result = await runChecker(const ['--root', 'tool/test/fixtures/port_words/bad']);
      expect(result.exitCode, 1, reason: '${result.stdout}\n${result.stderr}');
      final output = result.stdout as String;
      expect(output, contains('violations'));
      expect(output, contains('relay'));
    });

    test('good fixture exits 0', () async {
      final result = await runChecker(const ['--root', 'tool/test/fixtures/port_words/good']);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect((result.stdout as String).trimRight().split('\n').last, 'scanned 1 files, 0 violations');
    });

    test('missing root exits 2', () async {
      final result = await runChecker(const ['--root', 'tool/test/fixtures/port_words/missing']);
      expect(result.exitCode, 2, reason: '${result.stdout}\n${result.stderr}');
      expect(result.stderr, isNotEmpty);
    });
  }, timeout: const Timeout(Duration(minutes: 2)));
}
