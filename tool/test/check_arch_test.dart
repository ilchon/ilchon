// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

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

    test('exempts vendored coconut files from rule h while still enforcing forbidden-lib and nav rules', () async {
      final violations = await violationsAfter({
        '$design/coconut/sample.dart': '''
import 'package:material_ui/material_ui.dart';

final color = const Color(0xff123456);
final pad = const EdgeInsets.all(8);
final radius = BorderRadius.circular(12);
final duration = const Duration(milliseconds: 100);
final curve = Curves.easeInOut;
''',
        '$design/coconut/bad_io.dart': "import 'dart:io';\nFile? f;\n",
        '$design/coconut/bad_nav.dart': '''
import 'package:flutter/material.dart' as flutter;

void run(flutter.BuildContext context, flutter.Widget child) {
  flutter.Navigator.of(context).pop();
  flutter.showDialog<void>(context: context, builder: (_) => child);
  flutter.PopScope(canPop: false, child: child);
}
''',
      }, resolve: true);

      expect(violations.where((v) => v.rule == 'rule h' && v.path.startsWith('$design/coconut/')), isEmpty);
      expect(violations.where((v) => v.path == '$design/coconut/bad_io.dart' && v.rule == 'forbidden-lib'), isNotEmpty);
      expect(
        violations.where((v) => v.path == '$design/coconut/bad_nav.dart' && v.rule == 'arch:nav-imperative'),
        hasLength(2),
      );
      expect(
        violations.where((v) => v.path == '$design/coconut/bad_nav.dart' && v.rule == 'arch:nav-popscope'),
        hasLength(1),
      );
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
      'English decision number': 'Decision 299',
      'lower-case English decision number': 'decision #12',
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

    test('rejects a decision number in a file name', () async {
      const named = 'packages/ilchon_core/test/core/offer_sharing_d299_test.dart';
      final violations = await violationsAfter({named: 'void main() {}\n', 'tool/d12.dart': 'void main() {}\n'});
      final hits = violations.where((v) => v.rule == 'internal-id');
      expect({for (final v in hits) v.path}, {named, 'tool/d12.dart'});
      expect(hits.every((v) => v.message.contains('file name')), isTrue);
    });

    test('allows file names with ordinary numbers', () async {
      final violations = await violationsAfter({
        'tool/ed25519_probe.dart': 'void main() {}\n',
        'tool/sha256_probe.dart': 'void main() {}\n',
        'tool/d_pad.dart': 'void main() {}\n',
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

  group('semantics handle', () {
    const probe = 'packages/ilchon_design/test/probe_test.dart';

    test('rejects a hand-taken handle with a tear-down, the past mistake', () async {
      final violations = await violationsAfter({
        probe: '''
void main() {
  testWidgets('x', (tester) async {
    final handle = tester.ensureSemantics();
    addTearDown(handle.dispose);
  });
}
''',
      });
      final hits = violations.where((v) => v.rule == 'semantics-handle');
      expect({for (final v in hits) v.path}, {probe});
      expect(hits.map((v) => v.line), [3]);
      expect(hits.single.message, contains('delete the handle'));
    });

    test('allows a test body without one', () async {
      final violations = await violationsAfter({
        probe: '''
void main() {
  testWidgets('x', (tester) async {
    tester.getSemantics(find.text('a'));
  });
}
''',
      });
      expect(violations.where((v) => v.rule == 'semantics-handle'), isEmpty);
    });

    test('the repository itself has none', () async {
      expect((await violationsAfter({})).where((v) => v.rule == 'semantics-handle'), isEmpty);
    });
  });
}
