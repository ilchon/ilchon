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
    this.locale = const Locale('ko'),
    this.themeMode = IlchonThemeMode.light,
  });

  final RouterDelegate<Object> routerDelegate;
  final RouteInformationParser<Object> routeInformationParser;
  final RouteInformationProvider? routeInformationProvider;
  final Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates;
  final Iterable<Locale> supportedLocales;

  /// Wraps the router's output, inside the theme and localizations but outside the router's Navigator.
  final TransitionBuilder? builder;
  final Locale locale;
  final IlchonThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      theme: IlchonTheme.themeData(locale: locale, brightness: Brightness.light),
      darkTheme: IlchonTheme.themeData(locale: locale, brightness: Brightness.dark),
      themeMode: themeMode == IlchonThemeMode.dark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      // The Material widgets read their strings from material_ui's own localizations, not the Flutter SDK's.
      localizationsDelegates: [...GlobalMaterialLocalizations.delegates, ...localizationsDelegates],
      supportedLocales: supportedLocales,
      routerDelegate: routerDelegate,
      routeInformationParser: routeInformationParser,
      routeInformationProvider: routeInformationProvider,
      // Toasts are snack bars, and a snack bar only shows inside a Scaffold; layers are plain Material.
      builder: (context, child) => Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: builder?.call(context, child) ?? child,
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
