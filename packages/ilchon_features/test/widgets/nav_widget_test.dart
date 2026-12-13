import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/ilchon_features.dart';

import 'nav_harness.dart';

bool _isSetup(LayerKind kind) =>
    kind == LayerKind.setupStart ||
    kind == LayerKind.setupWords ||
    kind == LayerKind.setupRestore ||
    kind == LayerKind.setupLock;

void main() {
  testWidgets('NAVW-01 every non-root layer except setupStart has exactly one nav-close', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final spec in routeTable) {
      final harness = NavHarness(identity: !_isSetup(spec.kind));
      await tester.pumpWidget(harness.app);
      await tester.pumpAndSettle();
      if (_isSetup(spec.kind)) {
        // The setup flow starts on its first screen.
        expect(harness.controller.state.layers, [LayerKind.setupStart], reason: spec.token);
      }
      await harness.reach(tester, spec.kind);
      expect(harness.controller.state.layers.last, spec.kind, reason: spec.token);
      expect(
        find.bySemanticsIdentifier('nav-close'),
        spec.kind == LayerKind.setupStart ? findsNothing : findsOneWidget,
        reason: spec.token,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
    semantics.dispose();
  });

  Future<NavHarness> openSheet(WidgetTester tester) async {
    final harness = NavHarness();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();
    await harness.tapOpen(tester, LayerKind.offerSheet);
    expect(find.text('layer-offerSheet'), findsOneWidget);
    expect(harness.history.pushCalls, 1);
    return harness;
  }

  Future<void> expectClosedByBackOnce(WidgetTester tester, NavHarness harness) async {
    await tester.pumpAndSettle();
    expect(harness.history.backCalls, 1);
    expect(harness.controller.state.layers, isEmpty);
    expect(find.text('layer-offerSheet'), findsNothing);
  }

  testWidgets('NAVW-02 barrier tap, drag, Escape and the close button each end in one history back', (tester) async {
    final semantics = tester.ensureSemantics();

    var harness = await openSheet(tester);
    await tester.tapAt(const Offset(10, 10));
    await expectClosedByBackOnce(tester, harness);

    harness = await openSheet(tester);
    await tester.fling(find.text('layer-offerSheet'), const Offset(0, 400), 2000);
    await expectClosedByBackOnce(tester, harness);

    harness = await openSheet(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await expectClosedByBackOnce(tester, harness);

    harness = await openSheet(tester);
    await tester.tap(find.bySemanticsIdentifier('nav-close'));
    await expectClosedByBackOnce(tester, harness);

    semantics.dispose();
  });

  testWidgets('NAVW-03 closing the sending sheet does not cancel the send', (tester) async {
    final job = FakeSendJob();
    final harness = NavHarness(job: job);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(harness.app);
    await tester.pumpAndSettle();

    await harness.tapOpen(tester, LayerKind.room);
    await harness.tapOpen(tester, LayerKind.receiveSheet);
    expect(find.text('sending'), findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('nav-close'));
    await tester.pumpAndSettle();
    expect(harness.controller.state.layers, [LayerKind.room]);
    expect(find.text('sending'), findsNothing);
    expect(job.cancelCalls, 0);

    job.finish();
    await tester.pumpAndSettle();
    expect(job.cancelCalls, 0);
    expect(find.text('card-done'), findsOneWidget);
    semantics.dispose();
  });
}
