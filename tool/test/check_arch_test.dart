// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../check_arch.dart';

/// What of the checkout a copy of the Dart workspace needs, with its resolved `.dart_tool`.
const workspaceEntries = [
  'pubspec.yaml',
  'pubspec.lock',
  'analysis_options.yaml',
  '.dart_tool',
  'apps',
  'packages',
  'tool',
];

/// A copy of the Dart workspace in a temporary folder, removed after the test.
Future<Directory> copyWorkspace() async {
  final tmp = Directory.systemTemp.createTempSync('check_arch');
  addTearDown(() => tmp.deleteSync(recursive: true));
  final copy = await Process.run('cp', ['-R', ...workspaceEntries, tmp.path]);
  expect(copy.exitCode, 0, reason: '${copy.stderr}');
  return tmp;
}

/// Copies the workspace, writes [plant] into the copy and returns what the check finds.
Future<List<Violation>> violationsAfter(Map<String, String> plant, {bool resolve = false}) async {
  final tmp = await copyWorkspace();
  for (final MapEntry(key: path, value: text) in plant.entries) {
    File(p.join(tmp.path, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }
  return check(tmp.path, resolve: resolve);
}

Future<Set<String>> rulesAfter(Map<String, String> plant, {bool resolve = false}) async => {
  for (final v in await violationsAfter(plant, resolve: resolve)) v.rule,
};

const core = 'packages/ilchon_core';
const domain = '$core/lib/src/domain';
const application = '$core/lib/src/application';
const marmotHost = 'packages/ilchon_marmot_host';

String hostPubspec({String dependencies = '', String devDependencies = ''}) =>
    '''
name: ilchon_marmot_host
publish_to: none
resolution: workspace
environment:
  sdk: ^3.14.0
dependencies:
  ilchon_core: any
  meta: any
  collection: any
$dependencies
dev_dependencies:
  ilchon_testkit: any
  test: any
  lints: any
$devDependencies
''';

void main() {
  group('ilchon_marmot_host boundary', () {
    test('allows only the specified runtime and development dependencies', () async {
      final allowed = await violationsAfter({
        '$marmotHost/pubspec.yaml': hostPubspec(),
        '$marmotHost/lib/host.dart': "import 'package:ilchon_core/ilchon_core.dart';\nimport 'package:meta/meta.dart';\nimport 'package:collection/collection.dart';",
        '$marmotHost/test/host_test.dart':
            "import 'package:ilchon_testkit/ilchon_testkit.dart';\nimport 'package:test/test.dart';\n",
      });
      expect(allowed.where((v) => v.rule == 'dependency' && v.path == '$marmotHost/pubspec.yaml'), isEmpty);

      final extra = await violationsAfter({'$marmotHost/pubspec.yaml': hostPubspec(dependencies: '  http: any')});
      expect(extra.where((v) => v.rule == 'dependency' && v.path == '$marmotHost/pubspec.yaml'), isNotEmpty);
    });

    test('host lib rejects IO directly, JS interop conditionally, and web through an export', () async {
      final violations = await violationsAfter({
        '$marmotHost/lib/direct.dart': "import 'dart:io';",
        '$marmotHost/lib/conditional.dart': "import 'dart:async' if (dart.library.js_interop) 'dart:js_interop';",
        '$marmotHost/lib/transitive.dart': "import 'package:ilchon_marmot_host/src/bridge.dart';",
        '$marmotHost/lib/src/bridge.dart': "export 'package:web/web.dart';",
      });
      final hits = violations.where((v) => v.rule == 'forbidden-lib' && v.path.startsWith('$marmotHost/lib/'));
      expect(hits.any((v) => v.message.contains('dart:io')), isTrue);
      expect(hits.any((v) => v.message.contains('dart:js_interop')), isTrue);
      expect(hits.any((v) => v.message.contains('package:web')), isTrue);
    });

    test('host library cannot import its workspace development dependency', () async {
      final violations = await violationsAfter({
        '$marmotHost/lib/leak.dart': "import 'package:ilchon_testkit/ilchon_testkit.dart';",
      });
      expect(violations.where((v) => v.path == '$marmotHost/lib/leak.dart' && v.rule == 'dependency'), isNotEmpty);
    });

    test('core package imports of host and mdk_web are dependency violations', () async {
      final violations = await violationsAfter({
        '$marmotHost/pubspec.yaml': hostPubspec(),
        'packages/ilchon_mdk_web/pubspec.yaml': '''
name: ilchon_mdk_web
resolution: workspace
environment:
  sdk: ^3.14.0
dependencies:
  ilchon_marmot_host: any
''',
        'packages/ilchon_mdk_web/lib/ilchon_mdk_web.dart': '',
        '$core/lib/src/domain/payments/direct.dart': "import 'package:ilchon_marmot_host/host.dart';",
        '$core/lib/src/domain/payments/indirect.dart': "import 'package:ilchon_mdk_web/ilchon_mdk_web.dart';",
      });
      final hits = violations.where((v) => v.rule == 'dependency' && v.path.startsWith('$core/lib/'));
      expect(hits.any((v) => v.message.contains('ilchon_marmot_host')), isTrue);
      expect(hits.any((v) => v.message.contains('ilchon_mdk_web')), isTrue);
    });
  });

  group('arch:nav', () {
    const cases = {
      'imperative': [4, 5, 6, 7, 8, 9],
      'popscope': [5, 6],
      'cupertino': [4, 5, 6, 10],
    };
    for (final MapEntry(key: name, value: lines) in cases.entries) {
      test('rejects $name', () async {
        final fixture = 'nav_$name.dart';
        final source = File('tool/test/fixtures/arch/$fixture.txt').readAsStringSync();
        final path = 'packages/ilchon_features/lib/$fixture';
        final violations = await violationsAfter({path: source}, resolve: true);
        final hits = violations.where((v) => v.path == path && v.rule == 'arch:nav-$name');
        expect(hits.map((v) => v.line).toSet(), unorderedEquals(lines));
      });
    }
  });

  group('rule h', () {
    const design = 'packages/ilchon_design/lib/src';
    const features = 'packages/ilchon_features/lib/src';
    const cases = {
      'color': 'Color',
      'edge_insets': 'EdgeInsets.symmetric',
      'border_radius': 'BorderRadius.circular',
      'duration': 'Duration',
      'font_size': 'fontSize',
      'cubic': 'Cubic',
      'curves': 'Curves.easeIn',
      'offset': 'Offset',
      'opacity': 'opacity',
    };
    for (final MapEntry(key: name, value: label) in cases.entries) {
      test('rejects $name in both packages', () async {
        final fixture = 'rule_h_$name.dart';
        final source = File('tool/test/fixtures/arch/$fixture.txt').readAsStringSync();
        final paths = {'$design/$fixture', '$features/$fixture'};
        final violations = await violationsAfter({for (final path in paths) path: source});
        final hits = violations.where((v) => v.rule == 'rule h' && paths.contains(v.path)).toList();
        expect(hits.map((v) => v.path), unorderedEquals(paths));
        for (final hit in hits) {
          expect(hit.line, 1);
          expect(hit.message, 'use a design token for $label');
        }
      });
    }

    test('allows token references, opacity bounds, linear curves and generated tokens', () async {
      final violations = await violationsAfter({
        '$design/allowed.dart': '''
            // Color(0xff123456)
            final text = 'EdgeInsets.all(8)';
            final a = EdgeInsets.all(spacing);
            final b = BorderRadius.circular(radius);
            final c = Offset(dx, dy);
            final d = Duration(seconds: 1);
            final e = TextStyle(fontSize: size);
            final f = Curves.linear;
            final g = Opacity(opacity: 0);
            final h = Opacity(opacity: 1.0);
            final i = Opacity(opacity: 0.5);
            ''',
        '$features/tokens.g.dart': 'final value = Color(0xff123456);',
        '$domain/color.dart': 'final value = Color(0xff123456);',
      });
      expect(violations.where((v) => v.rule == 'rule h'), isEmpty);
    });
  });

  group('banned names', () {
    const web = 'apps/ilchon_web/lib/banned.dart';
    const cases = {
      'unload event string': "void f(w) => w.addEventListener('unload', g);",
      'beforeunload event string': 'void f(w) => w.addEventListener("beforeunload", g);',
      'onbeforeunload property': 'void f(w) { w.onbeforeunload = g; }',
      'onUnload property': 'void f(w) { w.onUnload = g; }',
      'Clipboard.getData': "Future<void> f() async { await Clipboard.getData('text/plain'); }",
      'VerifiedMatch type': 'class VerifiedMatch {}',
      'verified match inside a name': 'final isVerifiedMatchOf = 1;',
      'snake case offer_disclosure': 'final offer_disclosure = 1;',
      'OfferDisclosure type': 'class OfferDisclosure {}',
    };
    for (final MapEntry(key: name, value: source) in cases.entries) {
      test('rejects $name', () async {
        final violations = await violationsAfter({web: source, '$domain/payments/banned.dart': source});
        final hits = violations.where((v) => v.rule == 'banned-name').map((v) => v.path).toSet();
        expect(hits, {web, '$domain/payments/banned.dart'});
      });
    }

    test('allows plain words, comments, other clipboard calls and unrelated strings', () async {
      final violations = await violationsAfter({
        web: '''
            // addEventListener('beforeunload'), Clipboard.getData, VerifiedMatch, OfferDisclosure
            /// A VerifiedMatch is a comment here.
            final a = 'pagehide';
            final b = 'unloaded now';
            final c = Clipboard.setData(data);
            final d = verifiedMatcher + matchVerified + offerDisclosed + discloseOffer;
            final e = Match(1) + Told(2);
            final f = unloadAsset;
            ''',
      });
      expect(violations.where((v) => v.rule == 'banned-name'), isEmpty);
    });
  });

  group('internal ids in comments', () {
    const pkg = '$domain/payments/ids.dart';
    const root = 'tool/ids_probe.dart';
    const ids = {
      'decision number': '결정 12',
      'decision number without space': '결정12',
      'open item': 'OD-7',
      'short open item': 'O-3',
      'check name': 'V-SYNC-A1',
    };
    for (final MapEntry(key: name, value: id) in ids.entries) {
      final shapes = {
        'line': '// see $id here\nfinal a = 1;',
        'doc': '/// see $id here\nfinal a = 1;',
        'block': '/* see $id here */\nfinal a = 1;',
        'trailing at end of file': 'final a = 1;\n// see $id',
      };
      for (final MapEntry(key: shape, value: source) in shapes.entries) {
        test('rejects $name in a $shape comment', () async {
          final violations = await violationsAfter({pkg: source, root: source});
          final hits = violations.where((v) => v.rule == 'internal-id');
          expect({for (final v in hits) v.path}, {pkg, root});
          expect(hits.every((v) => v.message.contains('($id)')), isTrue);
        });
      }
    }

    test('reports the line of the comment inside a block', () async {
      final violations = await violationsAfter({pkg: 'final a = 1;\n/* one\n   two O-3\n*/\n'});
      final hits = violations.where((v) => v.rule == 'internal-id');
      expect(hits.map((v) => v.line), [3]);
    });

    test('ignores the same text inside strings and identifiers', () async {
      final violations = await violationsAfter({
        pkg: "final a = '결정 12 OD-7 O-3 V-SYNC-A1';\nfinal OD = 1;\nfinal b = \"\"\"\n// O-3\n\"\"\";",
      });
      expect(violations.where((v) => v.rule == 'internal-id'), isEmpty);
    });

    test('allows public issue numbers and ordinary hyphenated words', () async {
      final violations = await violationsAfter({
        pkg: '// see #12\n// ISO-8601\n// UTF-8\n// V-shaped\n// RFC-3986\n// BIP-39 and SHA-256\nfinal a = 1;',
        root: '// see #12\n// ISO-8601\n// UTF-8\n// V-shaped\n// RFC-3986\nfinal a = 1;',
      });
      expect(violations.where((v) => v.rule == 'internal-id'), isEmpty);
    });

    test('skips generated files', () async {
      final violations = await violationsAfter({'$domain/payments/ids.g.dart': '// O-3 and OD-7\nfinal a = 1;'});
      expect(violations.where((v) => v.rule == 'internal-id'), isEmpty);
    });

    test('the repository itself has none', () async {
      expect((await violationsAfter({})).where((v) => v.rule == 'internal-id'), isEmpty);
    });
  });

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

    test('the same folders are searched for forbidden identifiers', () async {
      final found = await violationsAfter({
        '$domain/payments/build/clock.dart': 'final a = DateTime.now();',
      }, resolve: true);
      expect(
        {for (final v in found) '${p.basename(v.path)} ${v.rule}'},
        {'clock.dart identifier', 'clock.dart d-clock'},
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

  group('forbidden identifiers (resolved tree)', () {
    test('time, randomness, printing, timers and async in domain; clean look-alikes pass', () async {
      const bad = {
        'now': 'final a = DateTime.now();',
        'now_tearoff': 'final a = DateTime.now;',
        'random': "import 'dart:math';\nfinal a = Random();",
        'random_prefixed': "import 'dart:math' as m;\nfinal a = m.Random.secure();",
        'print': "void f() => print('x');",
        'timer': "import 'dart:async';\nfinal a = Timer;",
        'delayed': 'final a = Future.delayed;',
        'async': 'Future<void> f() async {}',
        'stopwatch': 'final s = Stopwatch();',
      };
      const clean = {
        'local_print': "void print(String s) {}\nvoid f() => print('x');",
        'comments_and_strings': "// DateTime.now()\nconst s = 'Random()';",
        'fixed_date': 'final a = DateTime(2026);',
      };
      final plant = {
        for (final MapEntry(:key, :value) in {...bad, ...clean}.entries) '$domain/payments/$key.dart': value,
        '$application/clock.dart': 'final a = DateTime.now();',
        '$application/asynchronous.dart': 'Future<void> f() async {}',
      };
      final found = await violationsAfter(plant, resolve: true);
      expect(found.where((v) => v.rule == 'identifier').map((v) => p.basename(v.path)).toSet(), {
        for (final k in bad.keys) '$k.dart',
        'clock.dart',
      });
    });
  });

  group('real time', () {
    const testkit = 'packages/ilchon_testkit';
    const waitUntil = '$testkit/lib/src/realtime/wait_until.dart';
    const fixtures = 'tool/test/fixtures/time';

    String fixture(String name) => File('$fixtures/$name.dart.txt').readAsStringSync();

    const clocks = {
      'DateTime.now': 'final a = DateTime.now();',
      'Timer': "import 'dart:async';\nvoid f() => Timer(Duration.zero, () {});",
      'Future.delayed': 'Future<void> f() => Future<void>.delayed(Duration.zero);',
      'Stopwatch': 'final a = Stopwatch();',
      'sleep': "import 'dart:io';\nvoid f() => sleep(Duration.zero);",
      'Zone.current.createTimer': "import 'dart:async';\nvoid f() => Zone.current.createTimer(Duration.zero, () {});",
    };
    const clockFolders = ['$testkit/lib', '$core/test', application];
    String clockFile(String folder, int i) => '$folder/clock_$i.dart';
    const waitUntilBody =
        "import 'dart:async';\nfinal a = DateTime.now();\nFuture<void> f() => Future<void>.delayed(Duration.zero);\n";
    const import = "import '../lib/src/realtime/wait_until.dart';";

    // A resolved check reads the whole workspace and takes tens of seconds on the check machine, so
    // every case is planted into one copy, checked once, and each test reads the rules found at its files.
    late Map<String, Set<String>> rulesAt;
    Set<String> at(String path) => rulesAt[path] ?? const {};

    setUpAll(() async {
      final violations = await violationsAfter({
        for (final (i, code) in clocks.values.indexed)
          for (final folder in clockFolders) clockFile(folder, i): code,
        '$testkit/lib/lookalike.dart': "// DateTime.now()\nconst s = 'Stopwatch()';\nfinal a = DateTime(2026);",
        'tool/clock.dart': clocks['DateTime.now']!,
        '$core/test/m2.dart': fixture('m2_future_delayed'),
        '$testkit/test/m3.dart': fixture('m3_stopwatch'),
        'tool/test/m4.dart': fixture('m4_run_async'),
        'apps/ilchon_app/test/m4.dart': fixture('m4_run_async'),
        'tool/test/periodic.dart': "import 'dart:async';\nvoid f() => Timer.periodic(Duration.zero, (_) {});",
        '$core/test/sleep.dart': clocks['sleep']!,
        '$testkit/test/now.dart': clocks['DateTime.now']!,
        'tool/stopwatch.dart': clocks['Stopwatch']!,
        '$testkit/lib/stopwatch.dart': clocks['Stopwatch']!,
        '$core/test/fake_clock.dart': "void f(dynamic tester) {}\nclass Clock { void runAsync() {} }\nvoid g() => Clock().runAsync();\n// Future.delayed\n",
        waitUntil: waitUntilBody,
        '$testkit/lib/src/realtime/other.dart': waitUntilBody,
        '$testkit/test/imports_wait_until.dart': import,
        '$testkit/lib/src/realtime/sibling.dart': "import 'wait_until.dart';",
        '$testkit/lib/exports_wait_until.dart': "export 'src/realtime/wait_until.dart';",
        '$testkit/integration_test/x.dart': import,
        '$testkit/test_realtime/x.dart': import,
        'apps/ilchon_app/test/test_realtime/periodic.dart':
            "import 'dart:async';\nvoid f() => Timer.periodic(Duration.zero, (_) {});",
      }, resolve: true);
      rulesAt = {};
      for (final v in violations) {
        (rulesAt[v.path] ??= {}).add(v.rule);
      }
    });

    for (final (i, name) in clocks.keys.indexed) {
      test('check_arch d-clock $name', () {
        for (final folder in clockFolders) {
          expect(at(clockFile(folder, i)), contains('d-clock'), reason: folder);
        }
      });
    }

    test('check_arch a real clock in application is also an identifier violation', () {
      expect(at(clockFile(application, 0)), {'identifier', 'd-clock'});
    });

    test('check_arch clock look-alikes and other folders pass', () {
      expect(at('$testkit/lib/lookalike.dart'), isNot(contains('d-clock')));
      expect(at('tool/clock.dart'), isNot(contains('d-clock')));
    });

    test('check_arch real-time M-2 Future.delayed', () {
      expect(at('$core/test/m2.dart'), contains('real-time'));
    });

    test('check_arch real-time M-3 Stopwatch', () {
      expect(at('$testkit/test/m3.dart'), contains('real-time'));
    });

    test('check_arch real-time M-4 WidgetTester.runAsync, matched by name', () {
      expect(at('tool/test/m4.dart'), contains('real-time'));
      expect(at('apps/ilchon_app/test/m4.dart'), contains('real-time'));
    });

    test('check_arch real-time Timer.periodic, sleep and DateTime.now in any test folder', () {
      expect(at('tool/test/periodic.dart'), contains('real-time'));
      expect(at('$core/test/sleep.dart'), contains('real-time'));
      expect(at('$testkit/test/now.dart'), contains('real-time'));
    });

    test('check_arch real-time skips a test_realtime folder inside test', () {
      expect(at('apps/ilchon_app/test/test_realtime/periodic.dart'), isNot(contains('real-time')));
    });

    test('check_arch real-time reads tests only, and a fake clock or a look-alike passes', () {
      expect(at('tool/stopwatch.dart'), isNot(contains('real-time')));
      expect(at('$testkit/lib/stopwatch.dart'), isNot(contains('real-time')));
      expect(at('$core/test/fake_clock.dart'), isNot(contains('real-time')));
    });

    test('check_arch real-time and d-clock excuse wait_until.dart alone', () {
      expect(at(waitUntil), isEmpty);
      expect(at('$testkit/lib/src/realtime/other.dart'), contains('d-clock'));
    });

    const waitUntilTest = 'wait_until.dart is imported from integration_test and test_realtime only';

    test('$waitUntilTest: test/ import is refused', () {
      expect(at('$testkit/test/imports_wait_until.dart'), contains('d-clock'));
    });

    test('$waitUntilTest: sibling import is refused', () {
      expect(at('$testkit/lib/src/realtime/sibling.dart'), contains('d-clock'));
    });

    test('$waitUntilTest: library export is refused', () {
      expect(at('$testkit/lib/exports_wait_until.dart'), contains('d-clock'));
    });

    test('$waitUntilTest: integration_test import is allowed', () {
      expect(at('$testkit/integration_test/x.dart'), isNot(contains('d-clock')));
    });

    test('$waitUntilTest: test_realtime import is allowed', () {
      expect(at('$testkit/test_realtime/x.dart'), isNot(contains('d-clock')));
    });
  });

  group('code that must not compile', () {
    // A ticket in the shape the matching zone uses: a final class whose constructor is private to its file.
    const ticket = '''
/// Proof that something was checked.
final class Ticket {
  const Ticket._();
}

/// The only way to get a [Ticket].
Ticket? issue({required bool checked}) => checked ? const Ticket._() : null;
''';
    const ticketFile = '$domain/matching/mint/ticket.dart';
    const ticketUri = 'package:ilchon_core/src/domain/matching/mint/ticket.dart';

    test('a fixture passes only when the analyzer reports its expected code', () async {
      final found = await violationsAfter({
        ticketFile: ticket,
        '$core/test/no_compile/forge_private_constructor.dart':
            "// expect: new_with_undefined_constructor\nimport '$ticketUri';\nfinal t = Ticket._();\n",
        '$core/test/no_compile/forge_by_implementing.dart':
            "// expect: invalid_use_of_type_outside_library\nimport '$ticketUri';\nclass Fake implements Ticket {}\n",
        '$core/test/no_compile/forge_by_extending.dart':
            "// expect: invalid_use_of_type_outside_library\nimport '$ticketUri';\nclass Fake extends Ticket {}\n",
        '$core/test/no_compile/ok.dart': '// expect: some_error\nvoid main() {}',
        '$core/test/no_compile/none.dart': 'void main() {}',
      }, resolve: true);
      expect(found.map((v) => '${p.basename(v.path)} ${v.rule}').toSet(), {
        'ok.dart must-not-compile',
        'none.dart must-not-compile',
      });
    });

    test('another library of the same package cannot build a ticket, even from inside lib/src', () async {
      final tmp = await copyWorkspace();
      File(p.join(tmp.path, ticketFile))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(ticket);
      final forge = File(p.join(tmp.path, '$domain/matching/forge.dart'))
        ..writeAsStringSync("import 'mint/ticket.dart';\nfinal forged = Ticket._();\n");
      final collection = AnalysisContextCollection(includedPaths: [forge.path]);
      final result = await collection.contextFor(forge.path).currentSession.getErrors(forge.path);
      await collection.dispose();
      expect(result, isA<ErrorsResult>());
      expect([
        for (final d in (result as ErrorsResult).diagnostics) d.diagnosticCode.lowerCaseName,
      ], contains('new_with_undefined_constructor'));
    });
  });
}
