// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../check_arch.dart';
import 'support/check_arch_harness.dart';

void main() {
  group('sdk range', () {
    test('a member that asks for another SDK range than the root is a violation', () async {
      final tmp = await copyWorkspace();
      final pubspec = File(p.join(tmp.path, '$core/pubspec.yaml'));
      pubspec.writeAsStringSync(pubspec.readAsStringSync().replaceFirst('sdk: ^3.14.0', 'sdk: ^3.13.0'));
      final violations = await check(tmp.path, resolve: false);
      expect(violations.where((v) => v.rule == 'sdk').map((v) => v.path), ['$core/pubspec.yaml']);
    });

    test('the checkout agrees on one range', () async {
      expect((await violationsAfter({})).where((v) => v.rule == 'sdk'), isEmpty);
    });
  });

  group('zones', () {
    test('a folder under domain/ with no row in zoneMap is a violation', () async {
      final violations = await violationsAfter({'$domain/newzone/newzone.dart': 'const x = 1;'});
      final hits = violations.where((v) => v.rule == 'zone' && v.path == '$domain/newzone');
      expect(hits, hasLength(1));
    });

    test('every folder of domain/ in the checkout has a row', () async {
      final violations = await violationsAfter({});
      expect(violations.where((v) => v.rule == 'zone' && v.message.contains('no row in zoneMap')), isEmpty);
    });
  });

  group('layers', () {
    test('domain may not import application, by relative path or package uri', () async {
      expect(await rulesAfter({'$domain/payments/x.dart': "import '../../application/ports.dart';"}), {'layer'});
      expect(
        await rulesAfter({'$domain/payments/x.dart': "import 'package:ilchon_core/src/application/ports.dart';"}),
        {'layer'},
      );
    });

    test('a re-export does not hide application, however deep', () async {
      expect(
        await rulesAfter({
          '$application/ports.dart': '',
          '$domain/shared/via.dart': "export '../../application/ports.dart';",
          '$domain/shared/deeper.dart': "export 'via.dart';",
          '$domain/payments/x.dart': "import '../shared/deeper.dart';",
        }),
        {'layer'},
      );
    });

    test('a conditional import is read like any other', () async {
      expect(
        await rulesAfter({
          '$domain/payments/x.dart': "import 'dart:async' if (dart.library.io) '../../application/ports.dart';",
        }),
        {'layer'},
      );
    });

    test('application may use a zone only through its own file', () async {
      expect(await rulesAfter({'$application/use.dart': "import '../domain/matching/mint/disclosure.dart';"}), {
        'zone',
      });
      expect(await rulesAfter({'$application/use.dart': "import '../domain/matching/matching.dart';"}), isEmpty);
    });
  });

  group('zones', () {
    test('a zone off the map is refused, an allowed one only through its own file', () async {
      expect(await rulesAfter({'$domain/payments/x.dart': "import '../matching/matching.dart';"}), {'zone'});
      expect(await rulesAfter({'$domain/trade/trade.dart': "import '../matching/mint/disclosure.dart';"}), {'zone'});
      expect(await rulesAfter({'$domain/trade/trade.dart': "import '../matching/matching.dart';"}), isEmpty);
    });

    test('shared is open to every zone', () async {
      expect(await rulesAfter({'$domain/payments/x.dart': "import '../shared/lang.dart';"}), isEmpty);
    });

    test('what a zone file re-exports from its own zone comes with it', () async {
      const barrel = {
        '$domain/matching/matching.dart': "export 'mint/disclosure.dart';",
        '$domain/matching/mint/disclosure.dart': '',
      };
      expect(await rulesAfter({...barrel, '$domain/trade/trade.dart': "import '../matching/matching.dart';"}), isEmpty);
      expect(
        await rulesAfter({...barrel, '$application/use.dart': "import '../domain/matching/matching.dart';"}),
        isEmpty,
      );
    });

    test('a zone file that re-exports a zone its importer may not see is refused', () async {
      expect(
        await rulesAfter({
          '$domain/matching/matching.dart': "export '../recovery/recovery.dart';",
          '$domain/recovery/recovery.dart': '',
          '$domain/trade/trade.dart': "import '../matching/matching.dart';",
        }),
        {'zone'},
      );
    });
  });

  group('forbidden libraries', () {
    for (final lib in [
      'dart:io',
      'dart:js_interop',
      'dart:html',
      'dart:ffi',
      'package:web/web.dart',
      'package:flutter/widgets.dart',
    ]) {
      test('core may not import $lib', () async {
        expect(await rulesAfter({'$domain/payments/x.dart': "import '$lib';"}), contains('forbidden-lib'));
      });
    }

    test('nor export them, nor reach them through a conditional import or a re-export', () async {
      expect(await rulesAfter({'$domain/payments/x.dart': "export 'dart:io';"}), {'forbidden-lib'});
      expect(
        await rulesAfter({
          '$domain/payments/x.dart': "import 'dart:async' if (dart.library.js_interop) 'dart:js_interop';",
        }),
        {'forbidden-lib'},
      );
      expect(
        await rulesAfter({
          '$domain/shared/io.dart': "export 'dart:io';",
          '$domain/payments/x.dart': "import '../shared/io.dart';",
        }),
        {'forbidden-lib'},
      );
    });

    test('the testkit is pure too, and its tests', () async {
      expect(await rulesAfter({'packages/ilchon_testkit/lib/x.dart': "import 'dart:io';"}), {'forbidden-lib'});
      expect(await rulesAfter({'packages/ilchon_testkit/test/x.dart': "import 'dart:js_interop';"}), {'forbidden-lib'});
    });

    test('comments and strings never count', () async {
      expect(
        await rulesAfter({'$domain/payments/x.dart': "// import 'dart:io';\nconst s = \"import 'dart:html';\";"}),
        isEmpty,
      );
    });
  });
}
