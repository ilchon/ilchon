import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child) => MaterialApp(
  theme: IlchonTheme.themeData(),
  home: Scaffold(body: Center(child: child)),
);

Widget themed(Widget child, {Brightness brightness = Brightness.light}) => MaterialApp(
  theme: IlchonTheme.themeData(brightness: brightness),
  home: Scaffold(body: child),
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
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.style!.backgroundColor!.resolve({WidgetState.disabled}), IlchonColors.primary);
      final opacity = find.ancestor(of: find.byType(FilledButton), matching: find.byType(Opacity));
      expect(tester.widget<Opacity>(opacity.first).opacity, 0.8);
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

    testWidgets('text kind stays one line with a done action by default', (tester) async {
      await tester.pumpWidget(host(const IlchonTextField(label: '이름')));

      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.maxLines, 1);
      expect(editable.keyboardType, TextInputType.text);
      expect(editable.textInputAction, TextInputAction.done);
    });

    testWidgets('text kind honors the requested lines and opens a multi-line keyboard', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(host(IlchonTextField(label: '메시지', minLines: 1, maxLines: 4, controller: controller)));

      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.minLines, 1);
      expect(editable.maxLines, 4);
      expect(editable.keyboardType, TextInputType.multiline);
      expect(editable.textInputAction, TextInputAction.newline);
      await tester.enterText(find.byType(TextField), 'first\nsecond');
      expect(controller.text, 'first\nsecond');
    });

    testWidgets('text kind keeps an explicit input action on a multi-line field', (tester) async {
      await tester.pumpWidget(
        host(const IlchonTextField(label: '메시지', maxLines: 4, textInputAction: TextInputAction.send)),
      );
      expect(tester.widget<EditableText>(find.byType(EditableText)).textInputAction, TextInputAction.send);
    });

    testWidgets('number kind asks for a digit keyboard, stays visible and can be cleared', (tester) async {
      final handle = tester.ensureSemantics();
      final controller = TextEditingController(text: '50000');
      await tester.pumpWidget(
        host(IlchonTextField(label: '금액', kind: IlchonTextFieldKind.number, controller: controller, clearLabel: '지우기')),
      );

      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.keyboardType, TextInputType.number);
      expect(editable.obscureText, isFalse);
      expect(editable.maxLines, 1);
      await tester.tap(find.byTooltip('지우기'));
      await tester.pump();
      expect(controller.text, isEmpty);
      handle.dispose();
    });

    testWidgets('decimal kind asks for a signed decimal keyboard and stays visible', (tester) async {
      final controller = TextEditingController(text: '-1.5');
      await tester.pumpWidget(
        host(IlchonTextField(label: '프리미엄', kind: IlchonTextFieldKind.decimal, controller: controller)),
      );

      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.keyboardType, const TextInputType.numberWithOptions(decimal: true, signed: true));
      expect(editable.obscureText, isFalse);
      expect(find.byTooltip('지우기'), findsOneWidget);
    });

    testWidgets('pin and words kinds show no clear button', (tester) async {
      for (final kind in [IlchonTextFieldKind.pin, IlchonTextFieldKind.words]) {
        await tester.pumpWidget(
          host(
            IlchonTextField(
              label: '입력',
              kind: kind,
              controller: TextEditingController(text: '1'),
            ),
          ),
        );
        expect(find.byTooltip('지우기'), findsNothing, reason: '$kind');
      }
    });
  });

  group('IlchonGroupRow semantics', () {
    testWidgets('reads the title together with the value and subtitle', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IlchonGroupRow(title: '받는 일촌', valueText: '3명', onTap: () {}),
              IlchonGroupRow(title: '테마', valueText: '어두운 테마', subtitle: '화면 스타일', onTap: () {}),
              IlchonGroupRow(title: '언어', valueText: '', onTap: () {}),
            ],
          ),
        ),
      );

      expect(find.bySemanticsLabel('받는 일촌, 3명'), findsOneWidget);
      expect(find.bySemanticsLabel('테마, 어두운 테마, 화면 스타일'), findsOneWidget);
      expect(find.bySemanticsLabel('언어'), findsOneWidget);
      expect(find.text('받는 일촌'), findsOneWidget);
      expect(find.text('3명'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an explicit semanticLabel wins', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(IlchonGroupRow(title: '테마', valueText: '라이트', semanticLabel: '테마 바꾸기', onTap: () {})),
      );
      expect(find.bySemanticsLabel('테마 바꾸기'), findsOneWidget);
      handle.dispose();
    });
  });

  group('reduced motion', () {
    Widget segmented({required bool disableAnimations}) => host(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
          child: IlchonSegmentedControl<String>(
            segments: const [
              IlchonSegment(value: 'light', label: '라이트'),
              IlchonSegment(value: 'dark', label: '다크'),
            ],
            selected: 'light',
            onChanged: (_) {},
          ),
        ),
      ),
    );

    testWidgets('the segmented thumb moves instantly when animations are turned off', (tester) async {
      await tester.pumpWidget(segmented(disableAnimations: true));
      expect(tester.widget<AnimatedAlign>(find.byType(AnimatedAlign)).duration, Duration.zero);

      await tester.pumpWidget(segmented(disableAnimations: false));
      expect(tester.widget<AnimatedAlign>(find.byType(AnimatedAlign)).duration, IlchonMotion.durationBase);
    });
  });

  group('IlchonApp.router locale', () {
    const supported = [Locale('ko'), Locale('en'), Locale('ja')];

    Future<Locale?> resolvedLocale(WidgetTester tester, {Locale? locale}) async {
      final delegate = _LocaleProbeDelegate();
      await tester.pumpWidget(
        IlchonApp.router(
          routerDelegate: delegate,
          routeInformationParser: const _UriParser(),
          localizationsDelegates: const [],
          supportedLocales: supported,
          locale: locale,
        ),
      );
      return delegate.locale;
    }

    testWidgets('follows a supported device language when no locale is given', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      expect(await resolvedLocale(tester), const Locale('ja'));
    });

    testWidgets('falls back to Korean for an unsupported device language', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      expect(await resolvedLocale(tester), const Locale('ko'));
    });

    testWidgets('an explicit locale overrides the device language', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      expect(await resolvedLocale(tester, locale: const Locale('en')), const Locale('en'));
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
          home: Scaffold(
            body: IlchonConfirmOverlay(
              dialog: IlchonConfirmDialog(
                title: '12단어를 적어 두셨나요?',
                confirmLabel: '네',
                cancelLabel: '아니요',
                destructive: destructive,
                onConfirm: () => onResult(true),
                onCancel: () => onResult(false),
              ),
              onDismiss: () => onResult(false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('confirm invokes onConfirm', (tester) async {
      bool? result;
      await open(tester, (v) => result = v);
      expect(find.text('12단어를 적어 두셨나요?'), findsOneWidget);
      await tester.tap(find.text('네'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('cancel invokes onCancel', (tester) async {
      bool? result;
      await open(tester, (v) => result = v);
      await tester.tap(find.text('아니요'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('destructive confirm uses the danger text color inside CoconutPopup', (tester) async {
      await open(tester, (_) {}, destructive: true);
      expect(find.byType(CoconutPopup), findsOneWidget);
      final confirmText = tester.widget<Text>(find.descendant(of: find.byType(CoconutPopup), matching: find.text('네')));
      expect(confirmText.style?.color, IlchonColors.dangerText);
    });

    testWidgets('overlay exposes SemanticsRole.dialog around confirm popup', (tester) async {
      final handle = tester.ensureSemantics();
      addTearDown(handle.dispose);
      await open(tester, (_) {});
      final dialogSemantics = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.role == SemanticsRole.dialog,
      );
      expect(dialogSemantics, findsOneWidget);
      expect(tester.getSemantics(dialogSemantics).role, SemanticsRole.dialog);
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

  group('IlchonPinPad', () {
    Widget pad({
      String pin = '',
      ValueChanged<String>? onDigit,
      VoidCallback? onDelete,
      VoidCallback? onClear,
      bool enabled = true,
      bool busy = false,
      String? busyLabel,
      int errorEpoch = 0,
      String? errorText,
    }) => IlchonPinPad(
      title: 'PIN을 입력해 주세요',
      pin: pin,
      onDigit: onDigit ?? (_) {},
      onDelete: onDelete ?? () {},
      onClear: onClear,
      enabled: enabled,
      busy: busy,
      busyLabel: busyLabel,
      errorEpoch: errorEpoch,
      errorText: errorText,
    );

    testWidgets('shows six boxes, every digit key and no platform text field', (tester) async {
      await tester.pumpWidget(themed(pad(pin: '12')));

      for (var box = 0; box < 6; box++) {
        expect(find.byKey(ValueKey('ilchon-pin-box-$box')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('ilchon-pin-box-6')), findsNothing);
      for (var digit = 0; digit <= 9; digit++) {
        expect(find.text('$digit'), findsOneWidget, reason: 'digit $digit');
      }
      expect(find.descendant(of: find.byType(IlchonPinPad), matching: find.byType(EditableText)), findsNothing);
      expect(find.descendant(of: find.byType(IlchonPinPad), matching: find.byType(TextField)), findsNothing);
    });

    testWidgets('digit, delete and clear keys call their callbacks', (tester) async {
      final handle = tester.ensureSemantics();
      final digits = <String>[];
      var deletes = 0;
      var clears = 0;
      await tester.pumpWidget(
        themed(pad(pin: '1', onDigit: digits.add, onDelete: () => deletes++, onClear: () => clears++)),
      );

      await tester.tap(find.text('7'));
      await tester.tap(find.text('0'));
      expect(digits, ['7', '0']);
      await tester.tap(find.bySemanticsLabel('지우기'));
      expect(deletes, 1);
      await tester.tap(find.text('전체 지우기'));
      expect(clears, 1);
      handle.dispose();
    });

    testWidgets('a key responds once on pointer down without waiting for release', (tester) async {
      final digits = <String>[];
      await tester.pumpWidget(themed(pad(onDigit: digits.add)));
      expect(
        find.descendant(of: find.byType(IlchonPinPad), matching: find.byType(SingleChildScrollView)),
        findsNothing,
      );
      final key = find.text('7');
      final scale = find.ancestor(of: key, matching: find.byType(AnimatedScale));
      final press = await tester.startGesture(tester.getCenter(key));
      expect(digits, ['7']);
      await tester.pump();
      expect(tester.widget<AnimatedScale>(scale).scale, 0.97);
      expect(tester.widget<AnimatedScale>(scale).duration, Duration.zero);
      await press.up();
      await tester.pump();
      expect(tester.widget<AnimatedScale>(scale).duration, IlchonMotion.durationPress);
      expect(digits, ['7']);
    });

    testWidgets('dragging a short pad scrolls without entering a digit', (tester) async {
      final digits = <String>[];
      await tester.pumpWidget(themed(SizedBox(height: 320, child: pad(onDigit: digits.add))));
      final key = find.text('1');
      final before = tester.getTopLeft(key);
      await tester.drag(key, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(key).dy, lessThan(before.dy));
      expect(digits, isEmpty);
      await tester.tap(key);
      expect(digits, ['1']);
    });

    testWidgets('repeated failures shake the boxes and reduced motion only marks the border', (tester) async {
      final box = find.byKey(const ValueKey('ilchon-pin-box-0'));
      Color border() => ((tester.widget<DecoratedBox>(box).decoration as BoxDecoration).border! as Border).top.color;
      await tester.pumpWidget(themed(MediaQuery(data: const MediaQueryData(), child: pad())));
      final before = tester.getTopLeft(box);
      for (final epoch in [1, 2, 3]) {
        final reduce = epoch == 3;
        await tester.pumpWidget(
          themed(
            MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: pad(errorEpoch: epoch),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 30));
        expect(border(), IlchonColors.danger);
        expect(tester.getTopLeft(box).dx, reduce ? before.dx : greaterThan(before.dx));
        await tester.pump(IlchonMotion.durationShake);
        expect(tester.getTopLeft(box), before);
        expect(border(), isNot(IlchonColors.danger));
      }
    });

    testWidgets('physical digit and Backspace keys reach the callbacks', (tester) async {
      final digits = <String>[];
      var deletes = 0;
      await tester.pumpWidget(themed(pad(pin: '1', onDigit: digits.add, onDelete: () => deletes++)));
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      expect(digits, ['5']);
      expect(deletes, 1);
    });

    testWidgets('busy and disabled pads ignore taps and keys', (tester) async {
      final handle = tester.ensureSemantics();
      for (final (enabled, busy) in [(false, false), (true, true)]) {
        final digits = <String>[];
        var deletes = 0;
        await tester.pumpWidget(
          themed(pad(pin: '12', enabled: enabled, busy: busy, onDigit: digits.add, onDelete: () => deletes++)),
        );
        await tester.pump();

        await tester.tap(find.text('3'), warnIfMissed: false);
        await tester.tap(find.bySemanticsLabel('지우기'), warnIfMissed: false);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        expect(digits, isEmpty, reason: 'enabled=$enabled busy=$busy');
        expect(deletes, 0, reason: 'enabled=$enabled busy=$busy');
      }
      handle.dispose();
    });

    testWidgets('the error slot keeps the keypad in place', (tester) async {
      await tester.pumpWidget(themed(pad()));
      final before = tester.getTopLeft(find.text('1'));
      await tester.pumpWidget(themed(pad(errorText: 'PIN이 맞지 않아요')));
      expect(find.text('PIN이 맞지 않아요'), findsOneWidget);
      expect(tester.getTopLeft(find.text('1')), before);
      await tester.pumpWidget(themed(pad(busy: true, busyLabel: '확인 중')));
      expect(find.byType(IlchonSpinner), findsOneWidget);
      expect(tester.getTopLeft(find.text('1')), before);
    });

    testWidgets('renders without overflow in dark theme and on a small phone', (tester) async {
      addTearDown(tester.view.reset);
      for (final size in [const Size(800, 600), const Size(320, 480)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          themed(
            pad(pin: '123', errorText: '다시 입력해 주세요', onClear: () {}),
            brightness: Brightness.dark,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size');
        expect(find.descendant(of: find.byType(IlchonPinPad), matching: find.byType(EditableText)), findsNothing);
      }
    });

    testWidgets('title stays an isolated header semantics node separate from subtitle, boxes and progress', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          themed(
            IlchonPinPad(
              title: 'PIN 6자리를 입력해 주세요',
              subtitle: '잠금을 풀어야 일촌을 볼 수 있어요',
              headerExtra: const Text('1 / 2'),
              pin: '',
              onDigit: (_) {},
              onDelete: () {},
            ),
          ),
        );

        final node = tester.getSemantics(find.text('PIN 6자리를 입력해 주세요'));
        expect(node, matchesSemantics(isHeader: true, label: 'PIN 6자리를 입력해 주세요'));
        expect(find.bySemanticsLabel('PIN 6자리를 입력해 주세요'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });
  });

  group('light and dark themes', () {
    testWidgets('segmented control slides its selection and keeps segment semantics', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        var selected = 'buy';
        await tester.pumpWidget(
          themed(
            StatefulBuilder(
              builder: (context, setState) => IlchonSegmentedControl<String>(
                segments: const [
                  IlchonSegment(value: 'buy', label: '구매'),
                  IlchonSegment(value: 'sell', label: '판매'),
                ],
                selected: selected,
                onChanged: (value) => setState(() => selected = value),
              ),
            ),
            brightness: brightness,
          ),
        );

        await tester.tap(find.text('판매'));
        await tester.pumpAndSettle();
        expect(selected, 'sell', reason: '$brightness');
        expect(tester.getSemantics(find.bySemanticsLabel('판매')).flagsCollection.isSelected, Tristate.isTrue);
        expect(tester.takeException(), isNull);
      }
      handle.dispose();
    });

    testWidgets('confirm dialog lays both actions side by side without overflow', (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          themed(
            IlchonConfirmDialog(
              title: '삭제할까요?',
              message: '되돌릴 수 없어요',
              confirmLabel: '삭제',
              cancelLabel: '취소',
              destructive: true,
              onConfirm: () {},
              onCancel: () {},
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$brightness');
        final cancel = tester.getCenter(find.text('취소'));
        final confirm = tester.getCenter(find.text('삭제'));
        expect(cancel.dy, confirm.dy);
        expect(cancel.dx, lessThan(confirm.dx));

        final confirmText = tester.widget<Text>(
          find.descendant(of: find.byType(CoconutPopup), matching: find.text('삭제')),
        );
        expect(
          confirmText.style?.color,
          brightness == Brightness.dark ? IlchonColors.darkDangerText : IlchonColors.dangerText,
        );
      }
    });

    testWidgets('IlchonTabBar highlights selected tab, keeps exclusive semantics, and shows badge counts', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        var selected = 1;
        await tester.pumpWidget(
          themed(
            StatefulBuilder(
              builder: (context, setState) => IlchonTabBar(
                items: const [
                  IlchonTabItem(icon: IlchonIconKind.person, label: '일촌'),
                  IlchonTabItem(icon: IlchonIconKind.swap, label: '매물'),
                  IlchonTabItem(icon: IlchonIconKind.chat, label: '채팅', badgeCount: 3),
                ],
                selectedIndex: selected,
                onSelected: (next) => setState(() => selected = next),
              ),
            ),
            brightness: brightness,
          ),
        );

        expect(tester.takeException(), isNull, reason: '$brightness');
        expect(find.text('일촌'), findsOneWidget);
        expect(find.text('매물'), findsOneWidget);
        expect(find.text('채팅'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(tester.getSemantics(find.bySemanticsLabel('매물')).flagsCollection.isSelected, Tristate.isTrue);

        await tester.tap(find.text('채팅'));
        await tester.pumpAndSettle();
        expect(selected, 2);
        expect(tester.getSemantics(find.bySemanticsLabel('채팅 3')).flagsCollection.isSelected, Tristate.isTrue);
      }
      handle.dispose();
    });
  });

  group('Coconut components', () {
    testWidgets('IlchonShrinkButton handles taps and semantics in both themes', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        var taps = 0;
        await tester.pumpWidget(
          themed(
            Center(
              child: IlchonShrinkButton(semanticLabel: '항목 선택', onPressed: () => taps++, child: const Text('내용')),
            ),
            brightness: brightness,
          ),
        );
        final press = await tester.startGesture(tester.getCenter(find.bySemanticsLabel('항목 선택')));
        await tester.pump();
        expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 0.97);
        expect(taps, 0);
        await press.up();
        await tester.pumpAndSettle();
        expect(taps, 1, reason: '$brightness');
        expect(tester.takeException(), isNull);
      }
      handle.dispose();
    });

    testWidgets('IlchonButtonGroup and IlchonGroupRow render dividers and handle taps in both themes', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        var taps = 0;
        await tester.pumpWidget(
          themed(
            Center(
              child: IlchonButtonGroup(
                children: [
                  IlchonGroupRow(
                    title: '테마',
                    subtitle: '화면 스타일',
                    valueText: '라이트',
                    showChevron: true,
                    onTap: () => taps++,
                  ),
                  const IlchonGroupRow(title: '데이터 삭제', description: '모든 정보를 지워요', destructive: true),
                ],
              ),
            ),
            brightness: brightness,
          ),
        );
        expect(find.text('테마'), findsOneWidget);
        expect(find.text('라이트'), findsOneWidget);
        expect(find.text('데이터 삭제'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('테마, 라이트, 화면 스타일'));
        await tester.pumpAndSettle();
        expect(taps, 1, reason: '$brightness');
        expect(tester.takeException(), isNull);
      }
      handle.dispose();
    });

    testWidgets('IlchonFixedBottomBar lays out subWidget above child in both themes', (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          themed(
            Align(
              alignment: Alignment.bottomCenter,
              child: IlchonFixedBottomBar(
                subWidget: const Text('보조 안내'),
                child: IlchonButton(label: '다음', onPressed: () {}),
              ),
            ),
            brightness: brightness,
          ),
        );
        expect(find.text('보조 안내'), findsOneWidget);
        expect(find.text('다음'), findsOneWidget);
        expect(tester.getCenter(find.text('보조 안내')).dy, lessThan(tester.getCenter(find.text('다음')).dy));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('IlchonFixedBottomBar excludes semantics, focus, and pointer when isVisible is false', (tester) async {
      final handle = tester.ensureSemantics();
      var pressed = 0;
      await tester.pumpWidget(
        themed(
          Align(
            alignment: Alignment.bottomCenter,
            child: IlchonFixedBottomBar(
              isVisible: false,
              child: IlchonButton(label: '숨김 버튼', onPressed: () => pressed++),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('숨김 버튼'), findsNothing);
      await tester.tap(find.text('숨김 버튼'), warnIfMissed: false);
      expect(pressed, 0);
      final focus = tester.widget<ExcludeFocus>(find.byType(ExcludeFocus).first);
      expect(focus.excluding, isTrue);
      handle.dispose();
    });

    testWidgets('IlchonAppBar supports centerTitle, subLabel, onBackAsClose and nav-close semantics', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        var closed = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: IlchonTheme.themeData(brightness: brightness),
            home: Scaffold(
              appBar: IlchonAppBar(
                title: '대화방',
                subLabel: '연결됨',
                centerTitle: true,
                onBackAsClose: true,
                onBack: () => closed++,
                backLabel: '닫기',
              ),
            ),
          ),
        );
        expect(find.text('대화방'), findsOneWidget);
        expect(find.text('연결됨'), findsOneWidget);
        expect(find.bySemanticsIdentifier(IlchonCloseButton.semanticsIdentifier), findsOneWidget);
        await tester.tap(find.bySemanticsIdentifier(IlchonCloseButton.semanticsIdentifier));
        await tester.pumpAndSettle();
        expect(closed, 1, reason: '$brightness');
        expect(tester.takeException(), isNull);
      }
      handle.dispose();
    });

    testWidgets('IlchonWordmark picks light/dark artwork and exposes header semantics', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          themed(
            const Center(
              child: IlchonWordmark(size: IlchonWordmarkSize.compact, semanticLabel: 'ilchon', header: true),
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        final image = tester.widget<Image>(find.byType(Image));
        final asset = image.image as AssetImage;
        expect(asset.package, 'ilchon_design');
        expect(
          asset.assetName,
          brightness == Brightness.dark
              ? 'assets/brand/ilchon-wordmark-inverse-1200.png'
              : 'assets/brand/ilchon-wordmark-1200.png',
        );
        final semantics = tester.getSemantics(find.bySemanticsLabel('ilchon'));
        expect(semantics.flagsCollection.isHeader, isTrue);
        expect(tester.takeException(), isNull);
      }
      handle.dispose();
    });

    testWidgets('IlchonBrandMark renders the candy symbol in both themes', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          themed(
            const Center(
              child: IlchonBrandMark(size: IlchonBrandMarkSize.md, semanticLabel: 'ilchon candy'),
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle();
        final image = tester.widget<Image>(find.byType(Image));
        final asset = image.image as AssetImage;
        expect(asset.package, 'ilchon_design');
        expect(asset.assetName, 'assets/brand/ilchon-mark-512.png');
        expect(tester.getSize(find.byType(IlchonBrandMark)), const Size.square(44));
        expect(find.bySemanticsLabel('ilchon candy'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      handle.dispose();
    });
  });

  group('IlchonScope', () {
    testWidgets('scopes theme and resolves locale inside a host MaterialApp without nesting another MaterialApp', (
      tester,
    ) async {
      const supported = [Locale('ko'), Locale('en'), Locale('ja')];
      IlchonTheme? capturedTheme;
      Locale? capturedLocale;

      Widget probe(Locale hostLocale, {Locale? scopeLocale, IlchonThemeMode mode = IlchonThemeMode.light}) =>
          MaterialApp(
            locale: hostLocale,
            supportedLocales: const [Locale('es', 'ES'), Locale('en', 'US'), Locale('ko')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: IlchonScope(
              localizationsDelegates: const [],
              supportedLocales: supported,
              locale: scopeLocale,
              themeMode: mode,
              child: Builder(
                builder: (context) {
                  capturedTheme = IlchonTheme.of(context);
                  capturedLocale = Localizations.localeOf(context);
                  return const SizedBox.shrink();
                },
              ),
            ),
          );

      await tester.pumpWidget(probe(const Locale('es', 'ES'), mode: IlchonThemeMode.dark));
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(capturedTheme?.colors.brightness, Brightness.dark);
      expect(capturedTheme?.colors.bg, IlchonColors.darkBg);
      expect(capturedLocale, const Locale('ko'));

      await tester.pumpWidget(probe(const Locale('en', 'US')));
      expect(capturedTheme?.colors.brightness, Brightness.light);
      expect(capturedLocale, const Locale('en'));

      await tester.pumpWidget(probe(const Locale('en', 'US'), scopeLocale: const Locale('ja')));
      expect(capturedLocale, const Locale('ja'));
    });
  });
}

final class _LocaleProbeDelegate extends RouterDelegate<Object> with ChangeNotifier {
  Locale? locale;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) {
      locale = Localizations.localeOf(context);
      return const SizedBox.shrink();
    },
  );

  @override
  Future<bool> popRoute() => SynchronousFuture(false);

  @override
  Future<void> setNewRoutePath(Object configuration) => SynchronousFuture(null);
}

final class _UriParser extends RouteInformationParser<Object> {
  const _UriParser();

  @override
  Future<Object> parseRouteInformation(RouteInformation routeInformation) => SynchronousFuture(routeInformation.uri);
}
