// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

void main() {
  group('folders named like tool output', () {
    test('build/ or a hidden folder inside lib/ is read like any other folder', () async {
      expect(
        await rulesAfter({
          '$domain/payments/build/clock.dart': "import 'dart:io';",
          '$domain/payments/.hidden/app.dart': "import '../../../application/ports.dart';",
          '$application/ports.dart': '',
        }),
        {'forbidden-lib', 'layer'},
      );
    });

    test('only the tool output folders of a member are skipped', () async {
      expect(
        await rulesAfter({'$core/build/x.dart': "import 'dart:io';", '$core/.dart_tool/x.dart': "import 'dart:io';"}),
        isEmpty,
      );
    });
  });

  group('parts', () {
    test('part and part of are refused', () async {
      expect(await rulesAfter({'$domain/payments/x.dart': "part 'y.dart';"}), {'part'});
      expect(await rulesAfter({'$domain/payments/y.dart': "part of 'x.dart';"}), {'part'});
    });

    test('a part file cannot smuggle domain code into application rules', () async {
      expect(
        await rulesAfter({
          '$domain/payments/x.dart': "part '../../application/helper.dart';",
          '$application/helper.dart': "part of '../domain/payments/x.dart';\nfinal _t = DateTime.now();",
        }),
        {'part'},
      );
    });
  });

  group('layout and public surface', () {
    test('lib/src holds domain and application only', () async {
      expect(await rulesAfter({'$core/lib/src/infrastructure/x.dart': ''}), {'layout'});
      expect(await rulesAfter({'$core/lib/src/loose.dart': ''}), {'layout'});
    });

    test('lib/ holds the two entry files only', () async {
      expect(await rulesAfter({'$core/lib/extra.dart': ''}), {'surface'});
      expect(await rulesAfter({'$core/lib/more/extra.dart': ''}), {'surface'});
    });

    test('the entry file shows what it exports and exports only from src', () async {
      expect(await rulesAfter({'$core/lib/ilchon_core.dart': "export 'src/domain/payments/money.dart';"}), {'surface'});
      expect(await rulesAfter({'$core/lib/ilchon_core.dart': "export 'package:meta/meta.dart' show immutable;"}), {
        'surface',
      });
    });

    test('another package may not use lib/src of core', () async {
      expect(
        await rulesAfter({
          'packages/ilchon_testkit/lib/x.dart': "import 'package:ilchon_core/src/domain/payments/money.dart';",
        }),
        {'surface'},
      );
    });

    test('testing.dart belongs to the testkit and to tests', () async {
      expect(await rulesAfter({'$domain/payments/x.dart': "import '../../../testing.dart';"}), {'testing'});
      expect(await rulesAfter({'$core/lib/ilchon_core.dart': "export 'testing.dart' show testTicket;"}), {
        'testing',
        'surface',
      });
      expect(
        await rulesAfter({'packages/ilchon_testkit/lib/x.dart': "import 'package:ilchon_core/testing.dart';"}),
        isEmpty,
      );
      expect(await rulesAfter({'$core/test/x.dart': "import 'package:ilchon_core/testing.dart';"}), isEmpty);
    });

    test('production libraries cannot reach the core testing entry point', () async {
      const web = 'apps/ilchon_web/lib';
      const features = 'packages/ilchon_features/lib';
      const testkit = 'packages/ilchon_testkit/lib';
      final violations = await violationsAfter({
        '$web/testing_import.dart': "import 'package:ilchon_core/testing.dart';",
        '$features/testing_import.dart': "import 'package:ilchon_core/ilchon_core.dart' if (dart.library.js_interop) 'package:ilchon_core/testing.dart';",
        '$marmotHost/lib/testing_import.dart': "import '../test/testing_export.dart';",
        '$marmotHost/test/testing_export.dart': "export 'package:ilchon_testkit/testing_export.dart';",
        '$testkit/testing_export.dart': "export 'package:ilchon_core/testing.dart';",
      });
      expect(
        violations.where((v) => v.rule == 'testing').map((v) => v.path),
        unorderedEquals([
          '$web/testing_import.dart',
          '$features/testing_import.dart',
          '$marmotHost/lib/testing_import.dart',
        ]),
      );
    });

    test('a path out of the package or a foreign uri scheme is refused', () async {
      expect(
        await rulesAfter({
          '$domain/payments/x.dart': "import '../../../../../ilchon_testkit/lib/ilchon_testkit.dart';",
        }),
        {'uri'},
      );
      expect(await rulesAfter({'$domain/payments/x.dart': "import 'file:///tmp/x.dart';"}), {'uri'});
    });
  });

  group('packages', () {
    String pubspec(String name) => File('packages/$name/pubspec.yaml').readAsStringSync();
    String withDependency(String pubspec, String entry) => pubspec.contains('\ndependencies:\n')
        ? pubspec.replaceFirst('\ndependencies:\n', '\ndependencies:\n$entry\n')
        : '${pubspec}dependencies:\n$entry\n';

    test('a Flutter dependency, a new package, a git source or an override are refused', () async {
      final core = pubspec('ilchon_core');
      expect(
        await rulesAfter({'packages/ilchon_core/pubspec.yaml': withDependency(core, '  flutter:\n    sdk: flutter')}),
        isNotEmpty,
      );
      expect(await rulesAfter({'packages/ilchon_core/pubspec.yaml': withDependency(core, '  http: ^1.0.0')}), {
        'dependency',
      });
      expect(
        await rulesAfter({
          'packages/ilchon_core/pubspec.yaml': withDependency(core, '  meta:\n    git: https://example.com/meta.git'),
        }),
        {'dependency'},
      );
      expect(await rulesAfter({'packages/ilchon_core/pubspec.yaml': '${core}dependency_overrides:\n  meta: any\n'}), {
        'dependency',
      });
      expect(
        await rulesAfter({
          'packages/ilchon_core/pubspec.yaml': core.replaceFirst('sdk: ^3.14.0', 'sdk: ^3.14.0\n  flutter: ">=3.0.0"'),
        }),
        {'dependency'},
      );
      expect(
        await rulesAfter({
          'packages/ilchon_testkit/pubspec.yaml': withDependency(pubspec('ilchon_testkit'), '  ilchon_extra: any'),
        }),
        {'dependency'},
      );
      expect(
        await rulesAfter({
          'packages/ilchon_new/pubspec.yaml': 'name: ilchon_new\nresolution: workspace\nenvironment:\n  sdk: ^3.14.0\n',
        }),
        {'dependency'},
      );
    });

    test('core may not depend on a workspace member, the testkit may depend on core', () async {
      final core = pubspec('ilchon_core');
      expect(await rulesAfter({'packages/ilchon_core/pubspec.yaml': withDependency(core, '  ilchon_testkit: any')}), {
        'dependency',
      });
    });
  });
}
