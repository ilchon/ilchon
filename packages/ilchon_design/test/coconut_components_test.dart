import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:material_ui/material_ui.dart';

Widget _themed(Widget child, {Brightness brightness = Brightness.light, bool disableAnimations = false}) => MaterialApp(
  theme: IlchonTheme.themeData(brightness: brightness),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  group('keepKoreanWords', () {
    test('inserts word joiner inside Hangul words while preserving English and empty text', () {
      expect(keepKoreanWords(''), '');
      expect(keepKoreanWords('Bitcoin'), 'Bitcoin');
      expect(keepKoreanWords('비트코인 거래'), '비\u2060트\u2060코\u2060인 거\u2060래');
      expect(keepKoreanWords('1일촌'), '1\u2060일\u2060촌');
    });

    test('keepKoreanWordsInSpan updates nested TextSpans and preserves semanticsLabel', () {
      const span = TextSpan(
        text: '보내기 ',
        children: [TextSpan(text: '확인해요')],
      );
      final updated = keepKoreanWordsInSpan(span) as TextSpan;
      expect(updated.text, '보\u2060내\u2060기 ');
      expect(updated.semanticsLabel, '보내기 ');
      final child = updated.children!.single as TextSpan;
      expect(child.text, '확\u2060인\u2060해\u2060요');
      expect(child.semanticsLabel, '확인해요');
    });
  });

  group('Coconut animations', () {
    testWidgets('transition wrapper variants render, complete, and honor disableAnimations', (tester) async {
      final variants = <(String, Widget Function(VoidCallback onCompleted))>[
        ('fadeIn', (cb) => CoconutFadeInAnimation(onCompleted: cb, child: const Text('fadeIn'))),
        ('fadeOut', (cb) => CoconutFadeOutAnimation(onCompleted: cb, child: const Text('fadeOut'))),
        ('slideUp', (cb) => CoconutSlideUpAnimation(onCompleted: cb, child: const Text('slideUp'))),
        ('slideDown', (cb) => CoconutSlideDownAnimation(onCompleted: cb, child: const Text('slideDown'))),
        ('slideLeft', (cb) => CoconutSlideLeftAnimation(onCompleted: cb, child: const Text('slideLeft'))),
        ('slideRight', (cb) => CoconutSlideRightAnimation(onCompleted: cb, child: const Text('slideRight'))),
        ('scaleIn', (cb) => CoconutScaleInAnimation(onCompleted: cb, child: const Text('scaleIn'))),
        ('scaleOut', (cb) => CoconutScaleOutAnimation(onCompleted: cb, child: const Text('scaleOut'))),
        ('bounceIn', (cb) => CoconutBounceInAnimation(onCompleted: cb, child: const Text('bounceIn'))),
        ('bounceOut', (cb) => CoconutBounceOutAnimation(onCompleted: cb, child: const Text('bounceOut'))),
        ('zoomIn', (cb) => CoconutZoomInAnimation(onCompleted: cb, child: const Text('zoomIn'))),
        ('zoomOut', (cb) => CoconutZoomOutAnimation(onCompleted: cb, child: const Text('zoomOut'))),
      ];

      for (final (name, builder) in variants) {
        var completed = 0;
        await tester.pumpWidget(_themed(builder(() => completed++)));
        await tester.pumpAndSettle();
        expect(find.text(name), findsOneWidget, reason: '$name rendered');
        expect(completed, 1, reason: '$name completed');

        await tester.pumpWidget(const SizedBox.shrink());
        var reducedCompleted = 0;
        await tester.pumpWidget(_themed(builder(() => reducedCompleted++), disableAnimations: true));
        expect(find.text(name), findsOneWidget, reason: '$name reduced rendered');
        expect(reducedCompleted, 1, reason: '$name reduced completed');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('timer-based animations cancel delayed timers cleanly on dispose', (tester) async {
      const delay = Duration(milliseconds: 200);
      final widgets = [
        CoconutFadeInAnimation(delay: delay, child: const Text('a')),
        const CoconutShakeAnimation(autoStart: true, delay: delay, child: Text('b')),
        const CoconutCharacterFadeInAnimation(text: '일촌', delay: delay),
        const CoconutCharacterFadeOutAnimation(text: '일촌', delay: delay),
        const CoconutTypewriterAnimation(text: '일촌', delay: delay),
      ];

      for (final widget in widgets) {
        await tester.pumpWidget(_themed(widget));
        await tester.pumpWidget(const SizedBox.shrink());
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('CoconutShakeAnimation runs via GlobalKey and skips offset when animations are disabled', (
      tester,
    ) async {
      final key = GlobalKey<CoconutShakeAnimationState>();
      var completed = 0;
      await tester.pumpWidget(
        _themed(
          CoconutShakeAnimation(key: key, shakeOffset: 6, onCompleted: () => completed++, child: const Text('PIN')),
        ),
      );
      final initialDx = tester.getTopLeft(find.text('PIN')).dx;
      key.currentState!.shake();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(tester.getTopLeft(find.text('PIN')).dx, isNot(initialDx));
      await tester.pumpAndSettle();
      expect(completed, 1);

      final reducedKey = GlobalKey<CoconutShakeAnimationState>();
      var reducedCompleted = 0;
      await tester.pumpWidget(
        _themed(
          CoconutShakeAnimation(
            key: reducedKey,
            shakeOffset: 6,
            onCompleted: () => reducedCompleted++,
            child: const Text('PIN'),
          ),
          disableAnimations: true,
        ),
      );
      final reducedDx = tester.getTopLeft(find.text('PIN')).dx;
      reducedKey.currentState!.shake();
      await tester.pump();
      expect(tester.getTopLeft(find.text('PIN')).dx, reducedDx);
      expect(reducedCompleted, 1);
    });

    testWidgets('character fade and typewriter animations complete and jump cleanly when reduced', (tester) async {
      var charInDone = 0;
      await tester.pumpWidget(
        _themed(
          CoconutCharacterFadeInAnimation(
            text: '안녕',
            duration: const Duration(milliseconds: 200),
            onCompleted: () => charInDone++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(charInDone, 1);

      var charOutDone = 0;
      await tester.pumpWidget(
        _themed(
          CoconutCharacterFadeOutAnimation(
            text: '안녕',
            duration: const Duration(milliseconds: 200),
            onCompleted: () => charOutDone++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(charOutDone, 1);

      await tester.pumpWidget(_themed(const CoconutCharacterFadeInAnimation(text: '일촌 연결'), disableAnimations: true));
      expect(find.text('일촌 연결'), findsOneWidget);

      await tester.pumpWidget(_themed(const CoconutTypewriterAnimation(text: '비트코인'), disableAnimations: true));
      expect(find.text('비트코인'), findsOneWidget);

      await tester.pumpWidget(
        _themed(const CoconutTypewriterAnimation(text: 'P2P', duration: Duration(milliseconds: 200))),
      );
      await tester.pumpAndSettle();
      expect(find.text('P2P'), findsOneWidget);
    });
  });

  group('Coconut buttons and containers', () {
    testWidgets('CoconutShrinkAnimationButton handles taps, childBuilder, longPress and inactive state', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        var taps = 0;
        var longPresses = 0;
        await tester.pumpWidget(
          _themed(
            Center(
              child: CoconutShrinkAnimationButton(
                semanticLabel: '거래 카드',
                onPressed: () => taps++,
                onLongPress: () => longPresses++,
                childBuilder: (_, pressed) =>
                    Padding(padding: const EdgeInsets.all(16), child: Text(pressed ? '누름' : '대기')),
              ),
            ),
            brightness: brightness,
          ),
        );

        final press = await tester.startGesture(tester.getCenter(find.bySemanticsLabel('거래 카드')));
        await tester.pump(const Duration(milliseconds: 110));
        expect(find.text('누름'), findsOneWidget);
        await press.up();
        await tester.pumpAndSettle();
        expect(taps, 1, reason: '$brightness tap');
        expect(find.text('대기'), findsOneWidget);

        await tester.longPress(find.bySemanticsLabel('거래 카드'));
        await tester.pumpAndSettle();
        expect(longPresses, 1, reason: '$brightness longPress');

        await tester.pumpWidget(
          _themed(
            CoconutShrinkAnimationButton(
              semanticLabel: '비활성',
              isActive: false,
              onPressed: () => taps++,
              child: const Text('꺼짐'),
            ),
            brightness: brightness,
          ),
        );
        await tester.tap(find.text('꺼짐'), warnIfMissed: false);
        expect(taps, 1);
      }
      handle.dispose();
    });

    testWidgets('CoconutUnderlinedButton triggers onTap and blocks inactive taps', (tester) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        var taps = 0;
        await tester.pumpWidget(
          _themed(
            Center(
              child: CoconutUnderlinedButton(text: '자세히 보기', onTap: () => taps++),
            ),
            brightness: brightness,
          ),
        );
        await tester.tap(find.text('자세히 보기'));
        await tester.pump();
        expect(taps, 1, reason: '$brightness');

        await tester.pumpWidget(
          _themed(
            Center(
              child: CoconutUnderlinedButton(text: '자세히 보기', isActive: false, onTap: () => taps++),
            ),
            brightness: brightness,
          ),
        );
        await tester.tap(find.text('자세히 보기'), warnIfMissed: false);
        expect(taps, 1);
      }
      handle.dispose();
    });

    testWidgets('CoconutCopyTextContainer copies via onCopy or Clipboard with toast', (tester) async {
      String? copied;
      await tester.pumpWidget(
        _themed(
          Center(
            child: CoconutCopyTextContainer(text: 'bc1qexample', onCopy: (value) => copied = value),
          ),
        ),
      );
      await tester.tap(find.byType(CoconutCopyTextContainer));
      await tester.pump();
      expect(copied, 'bc1qexample');

      String? clipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpWidget(
        _themed(
          const Center(
            child: CoconutCopyTextContainer(text: 'lnbc100n1...', toastMsg: '복사했어요'),
          ),
        ),
      );
      await tester.tap(find.byType(CoconutCopyTextContainer));
      await tester.pump();
      await tester.pump(IlchonMotion.durationBase);
      expect(clipboardText, 'lnbc100n1...');
      expect(find.text('복사했어요'), findsOneWidget);
    });

    testWidgets('CoconutCopyTextContainer keeps its button semantics separate from enclosing group containers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        const groupKey = ValueKey('card-group');
        await tester.pumpWidget(
          _themed(
            Center(
              child: Semantics(
                key: groupKey,
                container: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('헤더'),
                    CoconutCopyTextContainer(text: '복사', onCopy: (_) {}),
                    CoconutUnderlinedButton(text: '공개키 보기', onTap: () {}),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final groupNode = tester.getSemantics(find.byKey(groupKey));
        expect(groupNode.flagsCollection.isButton, isFalse);
        expect(groupNode.label, isNot(contains('공개키 보기')));
        final copyNode = tester.getSemantics(find.bySemanticsLabel('복사'));
        expect(copyNode.flagsCollection.isButton, isTrue);
        final revealNode = tester.getSemantics(find.bySemanticsLabel('공개키 보기'));
        expect(revealNode.flagsCollection.isButton, isTrue);
      } finally {
        handle.dispose();
      }
    });
  });

  group('Coconut overlays and banners', () {
    testWidgets('CoconutToolTip renders fixed, fixedClosable and placement modes in light and dark', (tester) async {
      for (final brightness in Brightness.values) {
        var removed = 0;
        await tester.pumpWidget(
          _themed(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CoconutToolTip(
                  tooltipType: CoconutTooltipType.fixed,
                  tooltipState: CoconutTooltipState.warning,
                  richText: RichText(text: const TextSpan(text: '안내 문구')),
                ),
                CoconutToolTip(
                  tooltipType: CoconutTooltipType.fixedClosable,
                  onTapRemove: () => removed++,
                  richText: RichText(text: const TextSpan(text: '닫을 수 있음')),
                ),
                CoconutToolTip(
                  tooltipType: CoconutTooltipType.placement,
                  width: 220,
                  isPlacementTooltipVisible: true,
                  isBubbleClipperSideLeft: false,
                  onTapRemove: () => removed++,
                  richText: RichText(text: const TextSpan(text: '말풍선')),
                ),
              ],
            ),
            brightness: brightness,
          ),
        );
        await tester.pump();
        expect(find.byType(CoconutToolTip), findsNWidgets(3));
        expect(find.text('안내 문구'), findsOneWidget);
        expect(find.text('닫을 수 있음'), findsOneWidget);
        expect(find.text('말풍선'), findsOneWidget);
        await tester.tap(find.byTooltip('닫기'));
        expect(removed, 1, reason: '$brightness close button');
      }
    });

    testWidgets('CoconutPopup runs left and right callbacks cleanly in both themes', (tester) async {
      for (final brightness in Brightness.values) {
        var left = 0;
        var right = 0;
        await tester.pumpWidget(
          _themed(
            Center(
              child: CoconutPopup(
                title: '연결을 끊을까요?',
                description: '언제든 다시 연결할 수 있어요',
                leftButtonText: '취소',
                rightButtonText: '끊기',
                onTapLeft: () => left++,
                onTapRight: () => right++,
              ),
            ),
            brightness: brightness,
          ),
        );
        await tester.tap(find.text('취소'));
        await tester.tap(find.text('끊기'));
        expect(left, 1, reason: '$brightness left');
        expect(right, 1, reason: '$brightness right');
      }
    });

    testWidgets('CoconutBottomActionBarSlide and CoconutBottomActionBar respond to visibility and reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(
        _themed(
          Stack(
            children: [
              CoconutBottomActionBarSlide(
                isVisible: true,
                child: CoconutBottomActionBar(
                  child: IlchonButton(label: '보내기', onPressed: () {}),
                ),
              ),
            ],
          ),
          disableAnimations: true,
        ),
      );
      expect(find.text('보내기'), findsOneWidget);
      expect(tester.widget<AnimatedSlide>(find.byType(AnimatedSlide)).duration, Duration.zero);
    });

    testWidgets('CoconutToastBanner renders all severity levels and handles swipe dismiss', (tester) async {
      for (final brightness in Brightness.values) {
        for (final level in CoconutToastLevel.values) {
          var dismissed = 0;
          await tester.pumpWidget(
            _themed(
              CoconutToastBanner(
                text: '상태 메시지 ${level.name}',
                level: level,
                isVisibleIcon: true,
                onDismiss: () => dismissed++,
              ),
              brightness: brightness,
            ),
          );
          expect(find.text('상태 메시지 ${level.name}'), findsOneWidget);
          await tester.drag(find.byType(CoconutToastBanner), const Offset(0, -40));
          expect(dismissed, 1, reason: '$brightness ${level.name}');
        }
      }
    });
  });

  group('Synced Ilchon design extensions', () {
    testWidgets('IlchonAppBar supports blur, bottom close mode and customTitle', (tester) async {
      final appBar = IlchonAppBar(
        isBottom: true,
        hasBackdropFilter: true,
        onBack: () {},
        backLabel: '닫기',
        customTitle: const Text('커스텀 제목'),
      );
      expect(appBar.preferredSize.height, IlchonSize.touch + IlchonSpace.space2);
      await tester.pumpWidget(_themed(Scaffold(appBar: appBar)));
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.text('커스텀 제목'), findsOneWidget);
      expect(find.bySemanticsIdentifier(IlchonCloseButton.semanticsIdentifier), findsOneWidget);
    });

    testWidgets('IlchonFixedBottomBar lifts above keyboard when isVisibleAboveKeyboard is true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: IlchonTheme.themeData(),
          home: MediaQuery(
            data: const MediaQueryData(viewInsets: EdgeInsets.only(bottom: 240)),
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              body: Align(
                alignment: Alignment.bottomCenter,
                child: IlchonFixedBottomBar(
                  isVisibleAboveKeyboard: true,
                  child: IlchonButton(label: '확인', onPressed: () {}),
                ),
              ),
            ),
          ),
        ),
      );
      final buttonBottom = tester.getBottomLeft(find.byType(IlchonButton)).dy;
      final barBottom = tester.getBottomLeft(find.byType(IlchonFixedBottomBar)).dy;
      expect(barBottom - buttonBottom, greaterThanOrEqualTo(240));
    });

    testWidgets('IlchonChip supports rounded shape and showIlchonToast supports warning level with icon', (
      tester,
    ) async {
      late BuildContext context;
      var selected = false;
      await tester.pumpWidget(
        _themed(
          Builder(
            builder: (c) {
              context = c;
              return StatefulBuilder(
                builder: (_, setState) => Center(
                  child: IlchonChip(
                    label: '원화',
                    selected: selected,
                    shape: IlchonChipShape.rounded,
                    onTap: () => setState(() => selected = !selected),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('원화'));
      await tester.pumpAndSettle();
      expect(selected, isTrue);

      showIlchonToast(context, '연결을 확인해 주세요', level: CoconutToastLevel.warning, showIcon: true);
      await tester.pump();
      await tester.pump(IlchonMotion.durationBase);
      expect(find.text('연결을 확인해 주세요'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    });

    testWidgets('DialogPage animates with ScaleTransition and skips transition under reduced motion', (tester) async {
      Widget nav({required bool disableAnimations}) => MaterialApp(
        theme: IlchonTheme.themeData(),
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Navigator(
            onDidRemovePage: (_) {},
            pages: [
              ScreenPage<void>(key: const ValueKey('home'), closeLabel: '닫기', child: const SizedBox.shrink()),
              DialogPage<void>(key: const ValueKey('dialog'), closeLabel: '닫기', child: const Text('팝업 본문')),
            ],
          ),
        ),
      );

      await tester.pumpWidget(nav(disableAnimations: false));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(ScaleTransition), findsWidgets);
      expect(find.text('팝업 본문'), findsOneWidget);

      await tester.pumpWidget(nav(disableAnimations: true));
      await tester.pump();
      expect(find.text('팝업 본문'), findsOneWidget);
    });

    testWidgets('DialogPage exposes SemanticsRole.dialog for accessibility and web dialog queries', (tester) async {
      final handle = tester.ensureSemantics();
      addTearDown(handle.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: IlchonTheme.themeData(),
          home: Navigator(
            onDidRemovePage: (_) {},
            pages: [
              ScreenPage<void>(key: const ValueKey('home'), closeLabel: '닫기', child: const SizedBox.shrink()),
              DialogPage<void>(key: const ValueKey('dialog'), closeLabel: '닫기', child: const Text('매물을 내릴까요?')),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final dialogSemantics = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.role == SemanticsRole.dialog,
      );
      expect(dialogSemantics, findsOneWidget);
      expect(tester.getSemantics(dialogSemantics).role, SemanticsRole.dialog);
    });

    testWidgets('CoconutFadeInAnimation keeps focus and avoids duplicate completion on reduced motion toggle', (
      tester,
    ) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var completed = 0;

      Widget host({required bool disableAnimations}) => MaterialApp(
        theme: IlchonTheme.themeData(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
            child: Scaffold(
              body: CoconutFadeInAnimation(
                onCompleted: () => completed++,
                child: Focus(focusNode: focus, child: const SizedBox(width: 40, height: 20)),
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(host(disableAnimations: true));
      await tester.pump();
      focus.requestFocus();
      await tester.pump();
      expect(completed, 1);
      expect(focus.hasFocus, isTrue);

      await tester.pumpWidget(host(disableAnimations: false));
      await tester.pumpAndSettle();
      expect(completed, 1);
      expect(focus.hasFocus, isTrue);
    });

    testWidgets('CoconutShakeAnimation completes and resets offset when reduced motion activates mid-shake', (
      tester,
    ) async {
      final key = GlobalKey<CoconutShakeAnimationState>();
      var completed = 0;
      Widget host({required bool disableAnimations}) => _themed(
        CoconutShakeAnimation(key: key, shakeOffset: 8, onCompleted: () => completed++, child: const Text('PIN')),
        disableAnimations: disableAnimations,
      );

      await tester.pumpWidget(host(disableAnimations: false));
      final restDx = tester.getTopLeft(find.text('PIN')).dx;
      key.currentState!.shake();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(tester.getTopLeft(find.text('PIN')).dx, isNot(restDx));

      await tester.pumpWidget(host(disableAnimations: true));
      await tester.pump();
      expect(completed, 1);
      expect(tester.getTopLeft(find.text('PIN')).dx, restDx);

      await tester.pumpWidget(host(disableAnimations: false));
      await tester.pump();
      expect(tester.getTopLeft(find.text('PIN')).dx, restDx);
    });

    testWidgets('CoconutCopyTextContainer and CoconutUnderlinedButton accept Tab focus and Enter/Space activation', (
      tester,
    ) async {
      final copied = <String>[];
      var toggled = 0;
      await tester.pumpWidget(
        _themed(
          Column(
            children: [
              CoconutCopyTextContainer(text: 'npub1example', onCopy: copied.add),
              CoconutUnderlinedButton(text: '전체 보기', onTap: () => toggled++),
            ],
          ),
        ),
      );

      final copyNode = Focus.of(
        tester.element(
          find.descendant(of: find.byType(CoconutCopyTextContainer), matching: find.byType(GestureDetector)),
        ),
      );
      copyNode.requestFocus();
      await tester.pump();
      expect(copyNode.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(copied, ['npub1example']);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final underlineNode = Focus.of(
        tester.element(
          find.descendant(of: find.byType(CoconutUnderlinedButton), matching: find.byType(GestureDetector)),
        ),
      );
      expect(underlineNode.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(toggled, 1);
    });

    testWidgets(
      'CoconutTransitionAnimation exposes entrance semantics at frame 0 while hiding completed fade-out semantics',
      (tester) async {
        final handle = tester.ensureSemantics();

        await tester.pumpWidget(_themed(const CoconutSlideUpAnimation(child: Text('일촌 추가'))));
        expect(find.semantics.byLabel('일촌 추가'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(_themed(const CoconutFadeOutAnimation(child: Text('사라짐'))));
        await tester.pumpAndSettle();
        expect(find.semantics.byLabel('사라짐'), findsNothing);
        handle.dispose();
      },
    );

    testWidgets('CoconutPopup supports keyboard activation and ignores taps when disabled or loading', (tester) async {
      var leftTaps = 0;
      var rightTaps = 0;

      Widget buildPopup({bool leftEnabled = true, bool rightLoading = false}) => _themed(
        Center(
          child: CoconutPopup(
            title: '초기화할까요?',
            description: '이 작업은 되돌릴 수 없어요.',
            leftButtonText: '취소',
            rightButtonText: '삭제',
            leftButtonEnabled: leftEnabled,
            rightButtonEnabled: !rightLoading,
            rightButtonLoading: rightLoading,
            onTapLeft: () => leftTaps++,
            onTapRight: () => rightTaps++,
          ),
        ),
      );

      await tester.pumpWidget(buildPopup());

      final detectors = find.descendant(of: find.byType(CoconutPopup), matching: find.byType(GestureDetector));
      final leftNode = Focus.of(tester.element(detectors.at(0)));
      final rightNode = Focus.of(tester.element(detectors.at(1)));

      leftNode.requestFocus();
      await tester.pump();
      expect(leftNode.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(leftTaps, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(rightNode.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(rightTaps, 1);

      await tester.pumpWidget(buildPopup(leftEnabled: false, rightLoading: true));
      await tester.pump();

      expect(find.descendant(of: find.byType(CoconutPopup), matching: find.byType(IlchonSpinner)), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.tap(find.descendant(of: find.byType(CoconutPopup), matching: find.byType(IlchonSpinner)));
      await tester.pump();
      expect(leftTaps, 1);
      expect(rightTaps, 1);
    });
  });
}
