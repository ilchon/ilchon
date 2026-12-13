import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

void main() {
  secureKvConformance(
    MemorySecureKv.new,
    test: test,
    expect: expect,
    expectFailure: (call, failure) =>
        expectLater(call(), throwsA(isA<StorageException>().having((e) => e.failure, 'failure', failure))),
  );
}
