import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_web/build_kind.dart';

void main() {
  test('BuildKind.parse defaults to deploy for an absent value', () {
    expect(BuildKind.parse(null), BuildKind.deploy);
  });

  test('BuildKind.parse accepts deploy', () {
    expect(BuildKind.parse('deploy'), BuildKind.deploy);
  });

  test('BuildKind.parse accepts test and dev', () {
    expect(BuildKind.parse('test'), BuildKind.test);
    expect(BuildKind.parse('dev'), BuildKind.dev);
  });

  test('BuildKind.parse defaults to deploy for unrecognized values', () {
    for (final value in ['', 'unknown', 'TEST', ' dev ']) {
      expect(BuildKind.parse(value), BuildKind.deploy);
    }
  });
}
