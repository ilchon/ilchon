// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

void main() {
  group('arch:nav', () {
    const cases = {
      'imperative': [4, 5, 6, 7, 8, 9],
      'popscope': [5, 6],
      'cupertino': [4, 5, 6, 10],
    };
    for (final MapEntry(key: name, value: lines) in cases.entries) {
      test('rejects $name', () async {
        final fixture = 'nav_$name.dart';
        final source = File('tool/test/fixtures/arch/$fixture.txt').readAsStringSync();
        final path = 'packages/ilchon_features/lib/$fixture';
        final violations = await violationsAfter({path: source}, resolve: true);
        final hits = violations.where((v) => v.path == path && v.rule == 'arch:nav-$name');
        expect(hits.map((v) => v.line).toSet(), unorderedEquals(lines));
      });
    }
  });
}
