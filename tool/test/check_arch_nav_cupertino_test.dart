// Allow for cold analyzer startup on shared runners.
@Timeout(Duration(minutes: 2))
library;

import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

void main() {
  group('arch:nav', () {
    test('rejects cupertino', () => expectNavViolations('cupertino', [4, 5, 6, 10]));
  });
}
