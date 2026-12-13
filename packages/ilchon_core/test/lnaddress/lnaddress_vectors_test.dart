@Tags(['web', 'zone-pending-vec-lnaddress'])
library;

import 'package:ilchon_core/src/application/codecs/lnurl_codec.dart';
import 'package:ilchon_core/src/domain/lnaddress/lnaddress.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/vector_runner.dart';
import '../vectors/lnaddress.g.dart';

void main() {
  final file = VectorFile.parse(lnaddressVectors);
  final ports = {
    'parseLnAddress': Port((a) => parseLnAddress(a.text('address'))),
    // 1.5 and NaN sats: the amount is a whole number here.
    'judgeLnurl': Port(
      (a) => _shape(
        judgeLnurl(
          a.text('address'),
          a.has('sats') ? a.whole('sats') : null,
          a.optionalText('first'),
          a.optionalText('second'),
          Instant(a.whole('now')),
        ),
      ),
      excused: 2,
    ),
  };
  tearDownAll(() {
    final excused = ports.values.fold(0, (sum, port) => sum + port.excused);
    // ignore: avoid_print
    print('checked ${file.caseCount} cases, excused $excused');
  });
  checkVectors(lnaddressVectors, ports, pending: true);
}

Map<String, Object?> _shape(LnurlJudgement judged) => {
  'requests': judged.requests,
  'invoice': ?judged.invoice,
  if (judged.failure case final failure?)
    'failure': <String, Object?>{
      'code': switch (failure.code) {
        LnurlFailureCode.badAddress => 'bad-address',
        final code => code.name,
      },
      'minSats': ?failure.minSats,
      'maxSats': ?failure.maxSats,
    },
};
