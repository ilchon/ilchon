@Tags(['web', 'zone-pending-vec-rates'])
library;

import 'package:ilchon_core/src/domain/rates/rates.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/vector_runner.dart';
import '../vectors/rates.g.dart';

void main() {
  final file = VectorFile.parse(ratesVectors);
  final ports = <String, Port>{
    'parseRate': Port((a) => parseRate(RateSource.values.byName(a.text('source')), a.text('body'))),
  };

  tearDownAll(() {
    final excused = ports.values.fold(0, (sum, port) => sum + port.excused);
    // ignore: avoid_print
    print('checked ${file.caseCount} cases, excused $excused');
  });

  checkVectors(ratesVectors, ports, pending: true);
}
