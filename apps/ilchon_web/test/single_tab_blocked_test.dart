import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/ilchon_features.dart';

void main() {
  // These tests read the Korean copy; the test device is en-US by default.
  setUp(() {
    final dispatcher = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    dispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(dispatcher.clearLocalesTestValue);
  });
  testWidgets('single-tab-blocked shows the existing notice and retries through reload', (tester) async {
    var reloads = 0;
    await tester.pumpWidget(SingleTabBlockedApp(onReload: () => reloads++));
    await tester.pumpAndSettle();
    expect(find.text('이미 다른 탭에서 열려 있어요.\n그 탭을 닫고 다시 시도해 주세요.'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('이미 다른 탭에서 열려 있어요.\n그 탭을 닫고 다시 시도해 주세요.')),
      matchesSemantics(
        isHeader: true,
        label: '이미 다른 탭에서 열려 있어요.\n그 탭을 닫고 다시 시도해 주세요.',
        textDirection: TextDirection.ltr,
      ),
    );
    await tester.tap(find.text('새로고침'));
    await tester.pump();
    expect(reloads, 1);
    semantics.dispose();
  });
}
