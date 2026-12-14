import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('generated design tokens', () {
    test('representative color, space, motion, and typography values', () {
      expect(IlchonColors.text, const Color(0xFF141318));
      expect(IlchonColors.primary, const Color(0xFFDEFF58));
      expect(IlchonColors.primaryPressed, const Color(0x80DEFF58));
      expect(IlchonColors.danger, const Color(0xFFDA415C));
      expect(IlchonColors.dangerText, const Color(0xFFBF285F));
      expect(IlchonColors.segmentedSelected, const Color(0xFF303030));
      expect(IlchonColors.darkDangerPressed, const Color(0x80DA415C));
      expect(IlchonColors.darkDivider, const Color(0xFF303030));
      expect(IlchonSize.keypadRow, 62);
      expect(IlchonSpace.space16, 16);
      expect(IlchonMotion.durationBase, const Duration(milliseconds: 200));
      expect(IlchonMotion.easingOut, const Cubic(0.215, 0.61, 0.355, 1));
      expect(IlchonType.ja.lineBody, 1.6);
    });

    test('full table of 8 text styles for ko-en and ja', () {
      for (final (locale, typeSet) in [
        (const Locale('ko'), IlchonType.koEn),
        (const Locale('en'), IlchonType.koEn),
        (const Locale('ja'), IlchonType.ja),
      ]) {
        final text = IlchonTheme.forLocale(locale).text;
        final table = [
          ('heading1', text.heading1, 32.0, typeSet.lineTight, typeSet.weightBold, typeSet.trackingHeading),
          ('heading2', text.heading2, 28.0, typeSet.lineTight, typeSet.weightBold, typeSet.trackingHeading),
          ('heading3', text.heading3, 21.0, typeSet.lineBody, typeSet.weightBold, typeSet.trackingHeading),
          ('heading4', text.heading4, 18.0, typeSet.lineBody, typeSet.weightBold, typeSet.trackingHeading),
          ('body1', text.body1, 16.0, typeSet.lineBody, typeSet.weightRegular, typeSet.trackingBody),
          ('body2', text.body2, 14.0, typeSet.lineBody, typeSet.weightRegular, typeSet.trackingBody),
          ('body3', text.body3, 12.0, typeSet.lineBody, typeSet.weightRegular, typeSet.trackingBody),
          ('caption', text.caption, 11.0, typeSet.lineBody, typeSet.weightRegular, typeSet.trackingBody),
        ];

        for (final (name, style, size, height, weight, tracking) in table) {
          expect(style.fontFamily, typeSet.familyText, reason: '$locale $name family');
          expect(style.fontSize, size, reason: '$locale $name size');
          expect(style.height, height, reason: '$locale $name height');
          expect(style.fontWeight, weight, reason: '$locale $name weight');
          expect(style.letterSpacing, size * tracking, reason: '$locale $name letterSpacing');
        }

        expect(text.body1Numeric.fontFamily, typeSet.familyNumber);
        expect(text.body1Numeric.fontSize, 16.0);
        expect(text.body1Numeric.height, typeSet.lineBody);
        expect(text.body1Numeric.fontWeight, typeSet.weightRegular);
        expect(text.body1Numeric.fontFeatures, contains(const FontFeature.tabularFigures()));
      }
    });
  });

  group('IlchonTheme', () {
    test('dark palette uses Coconut Wallet colors', () {
      const colors = IlchonColorSet.dark();

      expect(colors.brightness, Brightness.dark);
      expect(colors.bg, const Color(0xFF141318));
      expect(colors.homeBg, const Color(0xFF141318));
      expect(colors.homeSurface, const Color(0xFF232323));
      expect(colors.primary, const Color(0xFFDEFF58));
      expect(colors.danger, const Color(0xFFDA415C));
      expect(colors.text, const Color(0xFFFFFFFF));
    });

    test('dark ThemeData uses and exposes the dark color set', () {
      final theme = IlchonTheme.themeData(brightness: Brightness.dark);
      const colors = IlchonColorSet.dark();

      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, colors.bg);
      expect(theme.dividerColor, colors.divider);
      expect(theme.extension<IlchonTheme>()?.colors, colors);
    });

    test('locale selection maps ja to IlchonType.ja and others to IlchonType.koEn', () {
      expect(IlchonTheme.forLocale(const Locale('ja')).typography, IlchonType.ja);
      expect(IlchonTheme.forLocale(const Locale('ko')).typography, IlchonType.koEn);
      expect(IlchonTheme.forLocale(const Locale('en')).typography, IlchonType.koEn);
    });

    test('lerp switches at t == 0.5 and keeps self when other is null', () {
      final ko = IlchonTheme.forLocale(const Locale('ko'));
      final ja = IlchonTheme.forLocale(const Locale('ja'));
      expect(ko.lerp(ja, 0.0), same(ko));
      expect(ko.lerp(ja, 0.49), same(ko));
      expect(ko.lerp(ja, 0.5), same(ja));
      expect(ko.lerp(ja, 1.0), same(ja));
      expect(ko.lerp(null, 0.8), same(ko));
    });

    testWidgets('IlchonTheme.of reads the locale type set from ThemeData', (tester) async {
      for (final (locale, expected) in [
        (const Locale('ja'), IlchonType.ja),
        (const Locale('ko'), IlchonType.koEn),
        (const Locale('en'), IlchonType.koEn),
      ]) {
        IlchonTheme? captured;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Theme(
              data: IlchonTheme.themeData(locale: locale),
              child: Builder(
                builder: (context) {
                  captured = IlchonTheme.of(context);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );
        expect(captured?.typography, expected, reason: 'locale $locale');
        expect(captured?.text.body1.fontFamily, expected.familyText, reason: 'locale $locale');
        expect(captured?.text.body1Numeric.fontFamily, expected.familyNumber, reason: 'locale $locale');
        expect(
          captured?.text.body1Numeric.fontFeatures,
          contains(const FontFeature.tabularFigures()),
          reason: 'locale $locale',
        );
      }
    });
  });
}
