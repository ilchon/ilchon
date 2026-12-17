import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_web/adapters/session_conformance_error.dart';
import 'package:ilchon_web/adapters/session_messaging.dart';

void main() {
  final stack = StackTrace.fromString('original Dart stack');

  test('conformance errors keep the runtime type, text and original stack', () {
    const error = FormatException('invalid response');
    final details = describeConformanceError(error, stack);
    expect(details.message, 'FormatException: FormatException: invalid response');
    expect(details.stack, 'original Dart stack');
  });

  test('conformance session errors identify the mapped failure', () {
    const error = SessionMessagingFailure(NetFailure.storageFull);
    final details = describeConformanceError(error, stack);
    expect(details.message, 'SessionMessagingFailure: $error (storageFull)');
    expect(details.stack, 'original Dart stack');
  });
}
