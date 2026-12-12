@Tags(['web', 'zone-pending-vec-rates'])
library;

import 'package:ilchon_core/src/application/codecs/rates_codec.dart';
import 'package:test/test.dart';

import '../support/vector_runner.dart';
import '../vectors/rates.g.dart';

void main() {
  checkVectors(ratesVectors, {
    'parseRate': Port((a) => parseRate(RateSource.values.byName(a.text('source')), a.text('body'))),
  }, pending: true);
}
