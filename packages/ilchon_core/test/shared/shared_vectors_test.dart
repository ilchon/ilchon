@Tags(['web', 'zone-pending-vec-shared'])
library;

import 'package:ilchon_core/src/domain/shared/web_text.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/vector_runner.dart';
import '../vectors/shared.g.dart';

String _hex(List<int> bytes) => [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

void main() {
  final file = VectorFile.parse(sharedVectors);
  final ports = {
    'jsNumberText': Port((a) => jsNumberText(a.number('n'))),
    'jsJsonString': Port((a) => jsJsonString(a.text('s'))),
    'webUtf8Encode': Port((a) => _hex(webUtf8Encode(a.text('s')))),
    'cutUtf16': Port((a) => cutUtf16(a.text('s'), a.whole('max'))),
  };

  tearDownAll(() {
    final excused = ports.values.fold(0, (sum, port) => sum + port.excused);
    // ignore: avoid_print
    print('checked ${file.caseCount} cases, excused $excused');
  });

  checkVectors(sharedVectors, ports, pending: true);
}
