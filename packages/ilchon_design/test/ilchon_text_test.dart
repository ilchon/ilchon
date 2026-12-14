import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('IlchonText keeps Korean words together while preserving clean semantics', (tester) async {
    final handle = tester.ensureSemantics();
    const copy = '직접 만나 QR을 찍고 거래를 시작하세요.';
    await tester.pumpWidget(
      MaterialApp(
        theme: IlchonTheme.themeData(brightness: Brightness.light),
        home: const Scaffold(body: IlchonText(copy)),
      ),
    );

    final widget = tester.widget<Text>(find.byType(Text));
    expect(widget.data, keepKoreanWords(copy));
    expect(widget.data, contains('\u2060'));
    expect(widget.semanticsLabel, copy);
    expect(find.bySemanticsLabel(copy), findsOneWidget);
    handle.dispose();
  });

  testWidgets('IlchonText leaves pure ASCII text unchanged', (tester) async {
    const copy = '0.2.0+1';
    await tester.pumpWidget(
      MaterialApp(
        theme: IlchonTheme.themeData(brightness: Brightness.light),
        home: const Scaffold(body: IlchonText(copy, semanticsLabel: 'Version 0.2.0+1')),
      ),
    );

    final widget = tester.widget<Text>(find.byType(Text));
    expect(widget.data, copy);
    expect(widget.semanticsLabel, 'Version 0.2.0+1');
  });
}
