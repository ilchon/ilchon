// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

void main() {
  group('arch:nav', () {
    test('rejects imperative', () => expectNavViolations('imperative', [4, 5, 6, 7, 8, 9]));
  });
}
