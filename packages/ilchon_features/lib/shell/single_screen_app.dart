import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/app_localizations.dart';
import '../navigation/ilchon_route_parser.dart';
import 'theme_controller.dart';

/// An app that shows one screen under the design theme and nothing else: the shape of every screen that
/// stands in place of the app.
final class SingleScreenApp extends StatelessWidget {
  const SingleScreenApp({
    super.key,
    required this.pageKey,
    required this.child,
    this.themeController,
    this.locale,
  });

  final String pageKey;
  final Widget child;

  /// The appearance the person chose; null draws the light default.
  final IlchonThemeController? themeController;

  /// The language to show; null follows the device and falls back to Korean.
  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    final themeController = this.themeController;
    if (themeController == null) return _app(IlchonAppearance.light);
    return ValueListenableBuilder<IlchonAppearance>(
      valueListenable: themeController,
      builder: (context, appearance, _) => _app(appearance),
    );
  }

  Widget _app(IlchonAppearance appearance) => IlchonApp.router(
    routerDelegate: _SingleScreenDelegate(pageKey, child),
    routeInformationParser: const IlchonRouteParser(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: locale,
    themeMode: appearance == IlchonAppearance.dark ? IlchonThemeMode.dark : IlchonThemeMode.light,
  );
}

final class _SingleScreenDelegate extends RouterDelegate<String> with ChangeNotifier {
  _SingleScreenDelegate(this.pageKey, this.child);

  final String pageKey;
  final Widget child;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [ScreenPage<void>(key: ValueKey(pageKey), closeLabel: '', child: child)],
    onDidRemovePage: (_) {},
  );

  @override
  Future<void> setNewRoutePath(String configuration) async {}

  @override
  Future<bool> popRoute() async => false;
}
