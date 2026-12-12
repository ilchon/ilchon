library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';

/// The app shell: Material under the design theme, driven by a Router. Screens never navigate imperatively.
final class IlchonApp extends StatelessWidget {
  const IlchonApp.router({
    super.key,
    required this.routerDelegate,
    required this.routeInformationParser,
    required this.localizationsDelegates,
    required this.supportedLocales,
    this.routeInformationProvider,
    this.builder,
    this.locale,
    this.themeMode = IlchonThemeMode.light,
  });

  final RouterDelegate<Object> routerDelegate;
  final RouteInformationParser<Object> routeInformationParser;
  final RouteInformationProvider? routeInformationProvider;
  final Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates;
  final Iterable<Locale> supportedLocales;

  /// Wraps the router's output, inside the theme and localizations but outside the router's Navigator.
  final TransitionBuilder? builder;

  /// The language to show; when null the device or browser language is used if it is supported.
  final Locale? locale;
  final IlchonThemeMode themeMode;

  static const Locale _fallbackLocale = Locale('ko');

  Locale _resolveLocale(Locale? deviceLocale, Iterable<Locale> supported) {
    final languageCode = deviceLocale?.languageCode;
    for (final candidate in supported) {
      if (candidate.languageCode == languageCode) return candidate;
    }
    return _fallbackLocale;
  }

  @override
  Widget build(BuildContext context) {
    final themeLocale = locale ?? _fallbackLocale;
    return MaterialApp.router(
      theme: IlchonTheme.themeData(locale: themeLocale, brightness: Brightness.light),
      darkTheme: IlchonTheme.themeData(locale: themeLocale, brightness: Brightness.dark),
      themeMode: themeMode == IlchonThemeMode.dark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      localeResolutionCallback: _resolveLocale,
      // The Material widgets read their strings from material_ui's own localizations, not the Flutter SDK's.
      localizationsDelegates: [...GlobalMaterialLocalizations.delegates, ...localizationsDelegates],
      supportedLocales: supportedLocales,
      routerDelegate: routerDelegate,
      routeInformationParser: routeInformationParser,
      routeInformationProvider: routeInformationProvider,
      // Toasts are snack bars, and a snack bar only shows inside a Scaffold; layers are plain Material.
      // The Scaffold shrinks above the soft keyboard so bottom inputs and buttons stay visible.
      builder: (context, child) => Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: builder?.call(context, child) ?? child,
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
