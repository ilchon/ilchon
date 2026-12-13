import 'dart:convert';
import 'dart:io';

const _rules = {
  'web:no-dev-markers': ['ilchon_test', 'nolock', 'NoLock', '__ilchonTest', 'ILCHON_BUILD=dev'],
  'web:no-test-relays': ['ILCHON_TEST_RELAYS', 'dev.test'],
};

// Latin-1 provides a one-to-one mapping from arbitrary binary bytes to code units.
final _patterns = {
  for (final rule in _rules.entries)
    rule.key: [
      for (final marker in rule.value) ...[
        marker,
        String.fromCharCodes(marker.codeUnits.expand((byte) => [byte, 0])),
        String.fromCharCodes(marker.codeUnits.expand((byte) => [0, byte])),
      ],
    ],
};

final _overlap = _patterns.values.expand((list) => list).map((s) => s.length).reduce((a, b) => a > b ? a : b) - 1;

Future<void> _scan(File file, Set<String> failed) async {
  var tail = '';
  await for (final bytes in file.openRead()) {
    final data = tail + latin1.decode(bytes);
    for (final rule in _patterns.entries) {
      if (!failed.contains(rule.key) && rule.value.any(data.contains)) {
        failed.add(rule.key);
        stderr.writeln('${rule.key}: ${file.path}');
      }
    }
    tail = data.length <= _overlap ? data : data.substring(data.length - _overlap);
  }
}

Future<void> main(List<String> args) async {
  if (args.length != 1 || args.single.isEmpty) {
    stderr.writeln('Usage: dart run tool/check_web_build.dart <web-output-directory>');
    exitCode = 2;
    return;
  }
  final failed = <String>{};
  var hasContent = false;
  try {
    await for (final entry in Directory(args.single).list(recursive: true, followLinks: false)) {
      if (entry is Directory) continue;
      if (entry is! File) {
        throw FileSystemException('Expected a regular file', entry.path);
      }
      if (await entry.length() > 0) hasContent = true;
      await _scan(entry, failed);
    }
    if (!hasContent) {
      throw FileSystemException('No web output to check', args.single);
    }
  } on FileSystemException catch (error) {
    stderr.writeln(error);
    exitCode = 2;
    return;
  }
  for (final rule in _rules.keys) {
    stdout.writeln("${failed.contains(rule) ? 'FAIL' : 'PASS'} $rule");
  }
  if (failed.isNotEmpty) exitCode = 1;
}
