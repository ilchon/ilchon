@Tags(['web', 'zone-pending-vec-shared'])
library;

import 'package:ilchon_core/src/domain/shared/web_text.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/vector_runner.dart';
import '../vectors/shared.g.dart';

String _hex(List<int> bytes) => [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

void main() {
  test('ECMAScript whitespace trims and splits while keeping excluded characters', () {
    const space =
        '\t\n\v\f\r \u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a'
        '\u2028\u2029\u202f\u205f\u3000\ufeff';
    const text = '\u0085\u180e\u200b';
    const mixed = '$space${text}a${space}b$text$space';
    expect(trimWhitespace(mixed), '${text}a${space}b$text');
    expect(trimWhitespace(space), '');
    expect(trimWhitespace(''), '');
    expect(splitAtWhitespace(mixed), ['', '${text}a', 'b$text', '']);
    expect(splitAtWhitespace(mixed, keepSeparators: true), ['', space, '${text}a', space, 'b$text', space, '']);
  });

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
