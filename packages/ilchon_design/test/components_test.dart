import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child) => MaterialApp(
  theme: IlchonTheme.themeData(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('IlchonButton', () {
    testWidgets('calls onPressed on tap and exposes the label as a button', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(host(IlchonButton(label: '새로 시작하기', onPressed: () => taps++)));

      await tester.tap(find.byType(IlchonButton));
      expect(taps, 1);
      expect(
        tester.getSemantics(find.byType(IlchonButton)),
        matchesSemantics(
          label: '새로 시작하기',
          isButton: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasEnabledState: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('is disabled without a callback', (tester) async {
      await tester.pumpWidget(host(const IlchonButton(label: '다음', onPressed: null)));
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).enabled, isFalse);
    });

    testWidgets('loading disables taps, shows a spinner and keeps the label name', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(host(IlchonButton(label: '확인', loading: true, onPressed: () => taps++)));

      await tester.tap(find.byType(IlchonButton), warnIfMissed: false);
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('확인'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('every variant is at least the touch size from tokens', (tester) async {
      for (final variant in IlchonButtonVariant.values) {
        await tester.pumpWidget(host(IlchonButton(label: '확인', variant: variant, expand: false, onPressed: () {})));
        final size = tester.getSize(find.byType(IlchonButton));
        expect(size.height, greaterThanOrEqualTo(IlchonSize.touch), reason: '$variant height');
        expect(size.width, greaterThanOrEqualTo(IlchonSize.touch), reason: '$variant width');
      }
    });

    testWidgets('destructive primary uses the danger fill', (tester) async {
      await tester.pumpWidget(host(IlchonButton(label: '초기화', destructive: true, onPressed: () {})));
      final material = tester.widget<Material>(
        find.descendant(of: find.byType(FilledButton), matching: find.byType(Material)).first,
      );
      expect(material.color, IlchonColors.danger);
    });
  });

  group('IlchonTextField', () {
    testWidgets('pin kind obscures input, accepts digits only and honors maxLength', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        host(IlchonTextField(label: 'PIN', kind: IlchonTextFieldKind.pin, maxLength: 6, controller: controller)),
      );

      expect(tester.widget<EditableText>(find.byType(EditableText)).obscureText, isTrue);
      expect(tester.widget<TextField>(find.byType(TextField)).autofillHints, isNull);
      await tester.enterText(find.byType(TextField), '12ab3456789');
      expect(controller.text, '123456');
    });

    testWidgets('words kind is multi-line and turns off suggestions and autocorrect', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        host(IlchonTextField(label: '12단어', kind: IlchonTextFieldKind.words, controller: controller)),
      );

      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(tester.widget<TextField>(find.byType(TextField)).autofillHints, isNull);
      expect(editable.obscureText, isFalse);
      expect(editable.autocorrect, isFalse);
      expect(editable.enableSuggestions, isFalse);
      expect(editable.maxLines, isNull);
      await tester.enterText(find.byType(TextField), 'apple banana\ncherry');
      expect(controller.text, 'apple banana\ncherry');
    });

    testWidgets('reports changes, shows the error and names the field by its label', (tester) async {
      final handle = tester.ensureSemantics();
      String? changed;
      await tester.pumpWidget(
        host(IlchonTextField(label: '이름', errorText: '다시 입력해 주세요', onChanged: (v) => changed = v)),
      );

      await tester.enterText(find.byType(TextField), 'abc');
      expect(changed, 'abc');
      expect(find.text('다시 입력해 주세요'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('이름')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('is at least the input height from tokens', (tester) async {
      await tester.pumpWidget(host(const IlchonTextField(label: 'PIN')));
      expect(tester.getSize(find.byType(TextField)).height, greaterThanOrEqualTo(IlchonSize.input));
    });
  });

  group('IlchonAppBar', () {
    testWidgets('back button is named and calls onBack; title is a header', (tester) async {
      final handle = tester.ensureSemantics();
      var backs = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: IlchonTheme.themeData(),
          home: Scaffold(
            appBar: IlchonAppBar(title: '12단어', onBack: () => backs++, backLabel: '뒤로'),
          ),
        ),
      );

      await tester.tap(find.byTooltip('뒤로'));
      expect(backs, 1);
      final back = tester.getSemantics(find.byType(IconButton)).getSemanticsData();
      expect('${back.label} ${back.tooltip}', contains('뒤로'));
      expect(tester.getSemantics(find.text('12단어')).flagsCollection.isHeader, isTrue);
      expect(tester.getSize(find.byType(IlchonAppBar)).height, IlchonSize.appbar);
      handle.dispose();
    });

    testWidgets('a bar without title adds no header', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: IlchonTheme.themeData(),
          home: const Scaffold(appBar: IlchonAppBar()),
        ),
      );
      expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true), findsNothing);
      handle.dispose();
    });
  });

  group('IlchonConfirmDialog', () {
    Future<void> open(WidgetTester tester, void Function(bool) onResult, {bool destructive = false}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: IlchonTheme.themeData(),
          home: Builder(
            builder: (context) => Scaffold(
              body: IlchonButton(
                label: '열기',
                onPressed: () async => onResult(
                  await showIlchonConfirmDialog(
                    context,
                    title: '12단어를 적어 두셨나요?',
                    confirmLabel: '네',
                    cancelLabel: '아니요',
                    destructive: destructive,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    testWidgets('confirm resolves true', (tester) async {
      bool? result;
      await open(tester, (v) => result = v);
      expect(find.text('12단어를 적어 두셨나요?'), findsOneWidget);
      await tester.tap(find.text('네'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('cancel resolves false and the dialog closes', (tester) async {
      bool? result;
      await open(tester, (v) => result = v);
      await tester.tap(find.text('아니요'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(find.byType(IlchonConfirmDialog), findsNothing);
    });

    testWidgets('destructive confirm uses the danger color', (tester) async {
      await open(tester, (_) {}, destructive: true);
      final material = tester.widget<Material>(
        find.descendant(of: find.widgetWithText(FilledButton, '네'), matching: find.byType(Material)).first,
      );
      expect(material.color, IlchonColors.danger);
    });
  });

  group('IlchonSpinner, IlchonCard, IlchonListRow, IlchonIcon', () {
    testWidgets('spinner is silent without a label and named with one', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(const IlchonSpinner()));
      expect(find.bySemanticsLabel('불러오는 중'), findsNothing);
      await tester.pumpWidget(host(const IlchonSpinner(semanticLabel: '불러오는 중')));
      expect(find.bySemanticsLabel('불러오는 중'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('tappable card calls onTap and is a named button', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(host(IlchonCard(semanticLabel: '복구하기', onTap: () => taps++, child: const Text('복구'))));
      await tester.tap(find.byType(IlchonCard));
      expect(taps, 1);
      expect(find.bySemanticsLabel('복구하기'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('list row calls onTap, is at least the row height and merges title and subtitle', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        host(IlchonListRow(title: '민지', subtitle: '연결됨', trailing: const Text('오늘'), onTap: () => taps++)),
      );
      await tester.tap(find.byType(IlchonListRow));
      expect(taps, 1);
      expect(tester.getSize(find.byType(IlchonListRow)).height, greaterThanOrEqualTo(IlchonSize.row));
      expect(
        tester.getSemantics(find.byType(IlchonListRow)),
        matchesSemantics(label: '민지\n연결됨\n오늘', isFocusable: true, hasFocusAction: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('list row focus names and activates the offer separately from its trailing action', (tester) async {
      final handle = tester.ensureSemantics();
      var opened = 0;
      var bought = 0;
      await tester.pumpWidget(
        host(
          IlchonListRow(
            title: '민지 · 판매',
            subtitle: '₩100,000',
            trailing: IlchonButton(label: '구매', expand: false, onPressed: () => bought++),
            onTap: () => opened++,
            separateTrailingSemantics: true,
          ),
        ),
      );

      final row = find.bySemanticsLabel('민지 · 판매\n₩100,000');
      final trailing = find.bySemanticsLabel('구매');
      expect(row, findsOneWidget);
      expect(trailing, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final rowNode = tester.getSemantics(row);
      final trailingNode = tester.getSemantics(trailing);
      expect(
        rowNode,
        matchesSemantics(
          label: '민지 · 판매\n₩100,000',
          isFocused: true,
          isFocusable: true,
          hasFocusAction: true,
          hasTapAction: true,
        ),
      );
      expect(trailingNode.id, isNot(rowNode.id));
      expect(
        trailingNode,
        matchesSemantics(
          label: '구매',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          isFocusable: true,
          hasFocusAction: true,
          hasTapAction: true,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, 1);

      expect(rowNode.rect.size, tester.getSize(find.byType(IlchonListRow)));
      tester.semantics.tap(find.semantics.byLabel('민지 · 판매\n₩100,000'));
      expect(opened, 2);
      await tester.tap(find.byType(IlchonListRow));
      expect(opened, 3);
      await tester.tap(find.byType(IlchonButton));
      expect(bought, 1);
      expect(opened, 3);
      handle.dispose();
    });

    testWidgets('icon is decorative unless labelled', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(const IlchonIcon(IlchonIconKind.copy, semanticLabel: '복사')));
      expect(find.bySemanticsLabel('복사'), findsOneWidget);
      handle.dispose();
    });
  });

  group('showIlchonToast', () {
    testWidgets('shows the message with token colors and replaces the previous toast', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          theme: IlchonTheme.themeData(),
          home: Scaffold(
            body: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      showIlchonToast(context, '복사했어요');
      await tester.pump();
      await tester.pump(IlchonMotion.durationBase);
      expect(find.text('복사했어요'), findsOneWidget);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor, IlchonColors.toastBg);

      showIlchonToast(context, '연결되면 다시 해 주세요');
      await tester.pumpAndSettle();
      expect(find.text('연결되면 다시 해 주세요'), findsOneWidget);
      expect(find.text('복사했어요'), findsNothing);
    });
  });
}
