library;

import 'package:material_ui/material_ui.dart';

import '../tokens/tokens.g.dart';

/// The appearance mode chosen by the user; light is the default.
enum IlchonThemeMode { light, dark }

/// Resolved text styles for a locale typography set, including tabular numeric variants.
final class IlchonTextStyles {
  const IlchonTextStyles({
    required this.heading1,
    required this.heading2,
    required this.heading3,
    required this.heading4,
    required this.body1,
    required this.body2,
    required this.body3,
    required this.caption,
    required this.heading1Numeric,
    required this.heading2Numeric,
    required this.heading3Numeric,
    required this.heading4Numeric,
    required this.body1Numeric,
    required this.body2Numeric,
    required this.body3Numeric,
    required this.captionNumeric,
  });

  /// Builds all text roles and their tabular-figure numeric counterparts from [type].
  factory IlchonTextStyles.fromType(IlchonTypeSet type) {
    TextStyle base({
      required double size,
      required double height,
      required FontWeight weight,
      required double tracking,
    }) => TextStyle(
      fontFamily: type.familyText,
      fontSize: size,
      height: height,
      fontWeight: weight,
      letterSpacing: size * tracking,
    );

    TextStyle numeric(TextStyle style) =>
        style.copyWith(fontFamily: type.familyNumber, fontFeatures: const [FontFeature.tabularFigures()]);

    final heading1 = base(
      size: IlchonTypeSize.typeSize32,
      height: type.lineTight,
      weight: type.weightBold,
      tracking: type.trackingHeading,
    );
    final heading2 = base(
      size: IlchonTypeSize.typeSize28,
      height: type.lineTight,
      weight: type.weightBold,
      tracking: type.trackingHeading,
    );
    final heading3 = base(
      size: IlchonTypeSize.typeSize21,
      height: type.lineBody,
      weight: type.weightBold,
      tracking: type.trackingHeading,
    );
    final heading4 = base(
      size: IlchonTypeSize.typeSize18,
      height: type.lineBody,
      weight: type.weightBold,
      tracking: type.trackingHeading,
    );
    final body1 = base(
      size: IlchonTypeSize.typeSize16,
      height: type.lineBody,
      weight: type.weightRegular,
      tracking: type.trackingBody,
    );
    final body2 = base(
      size: IlchonTypeSize.typeSize14,
      height: type.lineBody,
      weight: type.weightRegular,
      tracking: type.trackingBody,
    );
    final body3 = base(
      size: IlchonTypeSize.typeSize12,
      height: type.lineBody,
      weight: type.weightRegular,
      tracking: type.trackingBody,
    );
    final caption = base(
      size: IlchonTypeSize.typeSize11,
      height: type.lineBody,
      weight: type.weightRegular,
      tracking: type.trackingBody,
    );

    return IlchonTextStyles(
      heading1: heading1,
      heading2: heading2,
      heading3: heading3,
      heading4: heading4,
      body1: body1,
      body2: body2,
      body3: body3,
      caption: caption,
      heading1Numeric: numeric(heading1),
      heading2Numeric: numeric(heading2),
      heading3Numeric: numeric(heading3),
      heading4Numeric: numeric(heading4),
      body1Numeric: numeric(body1),
      body2Numeric: numeric(body2),
      body3Numeric: numeric(body3),
      captionNumeric: numeric(caption),
    );
  }

  final TextStyle heading1;
  final TextStyle heading2;
  final TextStyle heading3;
  final TextStyle heading4;
  final TextStyle body1;
  final TextStyle body2;
  final TextStyle body3;
  final TextStyle caption;

  final TextStyle heading1Numeric;
  final TextStyle heading2Numeric;
  final TextStyle heading3Numeric;
  final TextStyle heading4Numeric;
  final TextStyle body1Numeric;
  final TextStyle body2Numeric;
  final TextStyle body3Numeric;
  final TextStyle captionNumeric;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IlchonTextStyles &&
          heading1 == other.heading1 &&
          heading2 == other.heading2 &&
          heading3 == other.heading3 &&
          heading4 == other.heading4 &&
          body1 == other.body1 &&
          body2 == other.body2 &&
          body3 == other.body3 &&
          caption == other.caption &&
          heading1Numeric == other.heading1Numeric &&
          heading2Numeric == other.heading2Numeric &&
          heading3Numeric == other.heading3Numeric &&
          heading4Numeric == other.heading4Numeric &&
          body1Numeric == other.body1Numeric &&
          body2Numeric == other.body2Numeric &&
          body3Numeric == other.body3Numeric &&
          captionNumeric == other.captionNumeric;

  @override
  int get hashCode => Object.hash(
    heading1,
    heading2,
    heading3,
    heading4,
    body1,
    body2,
    body3,
    caption,
    heading1Numeric,
    heading2Numeric,
    heading3Numeric,
    heading4Numeric,
    body1Numeric,
    body2Numeric,
    body3Numeric,
    captionNumeric,
  );
}

/// Semantic color tokens attached to [IlchonTheme].
final class IlchonColorSet {
  const IlchonColorSet.light()
    : brightness = Brightness.light,
      bg = IlchonColors.bg,
      homeBg = IlchonColors.homeBg,
      homeSurface = IlchonColors.homeSurface,
      surface = IlchonColors.surface,
      surface2 = IlchonColors.surface2,
      surfaceMuted = IlchonColors.surfaceMuted,
      sheet = IlchonColors.sheet,
      sheetHandle = IlchonColors.sheetHandle,
      inputSurface = IlchonColors.inputSurface,
      border = IlchonColors.border,
      borderSubtle = IlchonColors.borderSubtle,
      borderStrong = IlchonColors.borderStrong,
      divider = IlchonColors.divider,
      text = IlchonColors.text,
      textDim = IlchonColors.textDim,
      textFaint = IlchonColors.textFaint,
      primary = IlchonColors.primary,
      onPrimary = IlchonColors.onPrimary,
      primaryPressed = IlchonColors.primaryPressed,
      primarySolidPressed = IlchonColors.primarySolidPressed,
      primarySoft = IlchonColors.primarySoft,
      brand = IlchonColors.brand,
      accent = IlchonColors.accent,
      accentSoft = IlchonColors.accentSoft,
      danger = IlchonColors.danger,
      dangerText = IlchonColors.dangerText,
      dangerSoft = IlchonColors.dangerSoft,
      onDanger = IlchonColors.onDanger,
      dangerPressed = IlchonColors.dangerPressed,
      success = IlchonColors.success,
      successSoft = IlchonColors.successSoft,
      warning = IlchonColors.warning,
      warningSoft = IlchonColors.warningSoft,
      info = IlchonColors.info,
      infoSoft = IlchonColors.infoSoft,
      disabledBg = IlchonColors.disabledBg,
      disabledText = IlchonColors.disabledText,
      pressedOverlay = IlchonColors.pressedOverlay,
      backdrop = IlchonColors.backdrop,
      shadow = IlchonColors.shadow,
      segmentedBg = IlchonColors.segmentedBg,
      segmentedSelected = IlchonColors.segmentedSelected,
      segmentedSelectedText = IlchonColors.segmentedSelectedText,
      segmentedText = IlchonColors.segmentedText,
      switchOnTrack = IlchonColors.switchOnTrack,
      switchOnThumb = IlchonColors.switchOnThumb,
      switchOffTrack = IlchonColors.switchOffTrack,
      switchOffThumb = IlchonColors.switchOffThumb,
      toastBg = IlchonColors.toastBg,
      toastText = IlchonColors.toastText,
      toastBorder = IlchonColors.toastBorder;

  const IlchonColorSet.dark()
    : brightness = Brightness.dark,
      bg = IlchonColors.darkBg,
      homeBg = IlchonColors.darkHomeBg,
      homeSurface = IlchonColors.darkHomeSurface,
      surface = IlchonColors.darkSurface,
      surface2 = IlchonColors.darkSurface2,
      surfaceMuted = IlchonColors.darkSurfaceMuted,
      sheet = IlchonColors.darkSheet,
      sheetHandle = IlchonColors.darkSheetHandle,
      inputSurface = IlchonColors.darkInputSurface,
      border = IlchonColors.darkBorder,
      borderSubtle = IlchonColors.darkBorderSubtle,
      borderStrong = IlchonColors.darkBorderStrong,
      divider = IlchonColors.darkDivider,
      text = IlchonColors.darkText,
      textDim = IlchonColors.darkTextDim,
      textFaint = IlchonColors.darkTextFaint,
      primary = IlchonColors.darkPrimary,
      onPrimary = IlchonColors.darkOnPrimary,
      primaryPressed = IlchonColors.darkPrimaryPressed,
      primarySolidPressed = IlchonColors.darkPrimarySolidPressed,
      primarySoft = IlchonColors.darkPrimarySoft,
      brand = IlchonColors.darkBrand,
      accent = IlchonColors.darkAccent,
      accentSoft = IlchonColors.darkAccentSoft,
      danger = IlchonColors.darkDanger,
      dangerText = IlchonColors.darkDangerText,
      dangerSoft = IlchonColors.darkDangerSoft,
      onDanger = IlchonColors.darkOnDanger,
      dangerPressed = IlchonColors.darkDangerPressed,
      success = IlchonColors.darkSuccess,
      successSoft = IlchonColors.darkSuccessSoft,
      warning = IlchonColors.darkWarning,
      warningSoft = IlchonColors.darkWarningSoft,
      info = IlchonColors.darkInfo,
      infoSoft = IlchonColors.darkInfoSoft,
      disabledBg = IlchonColors.darkDisabledBg,
      disabledText = IlchonColors.darkDisabledText,
      pressedOverlay = IlchonColors.darkPressedOverlay,
      backdrop = IlchonColors.darkBackdrop,
      shadow = IlchonColors.darkShadow,
      segmentedBg = IlchonColors.darkSegmentedBg,
      segmentedSelected = IlchonColors.darkSegmentedSelected,
      segmentedSelectedText = IlchonColors.darkSegmentedSelectedText,
      segmentedText = IlchonColors.darkSegmentedText,
      switchOnTrack = IlchonColors.darkSwitchOnTrack,
      switchOnThumb = IlchonColors.darkSwitchOnThumb,
      switchOffTrack = IlchonColors.darkSwitchOffTrack,
      switchOffThumb = IlchonColors.darkSwitchOffThumb,
      toastBg = IlchonColors.darkToastBg,
      toastText = IlchonColors.darkToastText,
      toastBorder = IlchonColors.darkToastBorder;

  final Brightness brightness;
  final Color bg;
  final Color homeBg;
  final Color homeSurface;
  final Color surface;
  final Color surface2;
  final Color surfaceMuted;
  final Color sheet;
  final Color sheetHandle;
  final Color inputSurface;
  final Color border;
  final Color borderSubtle;
  final Color borderStrong;
  final Color divider;
  final Color text;
  final Color textDim;
  final Color textFaint;
  final Color primary;
  final Color onPrimary;
  final Color primaryPressed;
  final Color primarySolidPressed;
  final Color primarySoft;
  final Color brand;
  final Color accent;
  final Color accentSoft;
  final Color danger;
  final Color dangerText;
  final Color dangerSoft;
  final Color onDanger;
  final Color dangerPressed;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color info;
  final Color infoSoft;
  final Color disabledBg;
  final Color disabledText;
  final Color pressedOverlay;
  final Color backdrop;
  final Color shadow;
  final Color segmentedBg;
  final Color segmentedSelected;
  final Color segmentedSelectedText;
  final Color segmentedText;
  final Color switchOnTrack;
  final Color switchOnThumb;
  final Color switchOffTrack;
  final Color switchOffThumb;
  final Color toastBg;
  final Color toastText;
  final Color toastBorder;
}

/// Design-system theme extension holding semantic colors and locale-appropriate typography.
final class IlchonTheme extends ThemeExtension<IlchonTheme> {
  const IlchonTheme({required this.typography, required this.colors, required this.text});

  /// Creates the theme for [locale] and [brightness], selecting [IlchonType.ja] only for `ja`.
  factory IlchonTheme.forLocale(Locale locale, {Brightness brightness = Brightness.light}) {
    final typography = typeForLocale(locale);
    return IlchonTheme(
      typography: typography,
      colors: brightness == Brightness.dark ? const IlchonColorSet.dark() : const IlchonColorSet.light(),
      text: IlchonTextStyles.fromType(typography),
    );
  }

  /// Maps `ja` to [IlchonType.ja] and every other locale (`ko`, `en`, ...) to [IlchonType.koEn].
  static IlchonTypeSet typeForLocale(Locale locale) => locale.languageCode == 'ja' ? IlchonType.ja : IlchonType.koEn;

  /// Reads the active [IlchonTheme] from [context], using the ambient locale and brightness when absent.
  static IlchonTheme of(BuildContext context) {
    final theme = Theme.of(context);
    final extension = theme.extension<IlchonTheme>();
    if (extension != null) return extension;
    return IlchonTheme.forLocale(
      Localizations.maybeLocaleOf(context) ?? const Locale('ko'),
      brightness: theme.brightness,
    );
  }

  /// Reads the attached [IlchonTheme] from [context], or null if none is installed.
  static IlchonTheme? maybeOf(BuildContext context) => Theme.of(context).extension<IlchonTheme>();

  /// Builds [ThemeData] with [IlchonTheme] attached as a [ThemeExtension].
  static ThemeData themeData({Locale locale = const Locale('ko'), Brightness brightness = Brightness.light}) {
    final theme = IlchonTheme.forLocale(locale, brightness: brightness);
    final colors = theme.colors;
    final text = theme.text;
    final createColorScheme = brightness == Brightness.dark ? ColorScheme.dark : ColorScheme.light;
    return ThemeData(
      brightness: brightness,
      scaffoldBackgroundColor: colors.bg,
      dividerColor: colors.divider,
      fontFamily: theme.typography.familyText,
      colorScheme: createColorScheme(
        brightness: brightness,
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        secondary: colors.accent,
        onSecondary: colors.bg,
        error: colors.danger,
        onError: colors.onDanger,
        surface: colors.bg,
        onSurface: colors.text,
        outline: colors.border,
        shadow: colors.shadow,
      ),
      textTheme: TextTheme(
        displaySmall: text.heading1,
        headlineMedium: text.heading2,
        headlineSmall: text.heading3,
        titleMedium: text.heading4,
        bodyLarge: text.body1,
        bodyMedium: text.body2,
        bodySmall: text.body3,
        labelSmall: text.caption,
      ),
      dividerTheme: DividerThemeData(color: colors.divider, thickness: IlchonStroke.regular),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.sheet,
        modalBarrierColor: colors.backdrop,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(IlchonRadius.sheet))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.sheet,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.dialog)),
      ),
      extensions: [theme],
    );
  }

  final IlchonTypeSet typography;
  final IlchonColorSet colors;
  final IlchonTextStyles text;

  @override
  IlchonTheme copyWith({IlchonTypeSet? typography, IlchonColorSet? colors, IlchonTextStyles? text}) {
    final nextTypography = typography ?? this.typography;
    return IlchonTheme(
      typography: nextTypography,
      colors: colors ?? this.colors,
      text: text ?? (typography != null ? IlchonTextStyles.fromType(nextTypography) : this.text),
    );
  }

  // Switch the semantic tokens at the midpoint without blending them.
  @override
  IlchonTheme lerp(covariant ThemeExtension<IlchonTheme>? other, double t) {
    if (other is! IlchonTheme) return this;
    return t < 0.5 ? this : other;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IlchonTheme && typography == other.typography && colors == other.colors && text == other.text;

  @override
  int get hashCode => Object.hash(typography, colors, text);
}
