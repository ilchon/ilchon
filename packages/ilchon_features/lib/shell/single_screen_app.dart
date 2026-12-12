import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/app_localizations.dart';
import '../navigation/ilchon_route_parser.dart';

/// An app that shows one screen under the design theme and nothing else: the shape of every screen that
/// stands in place of the app.
final class SingleScreenApp extends StatelessWidget {
  const SingleScreenApp({super.key, required this.pageKey, required this.child});

  final String pageKey;
  final Widget child;

  @override
  Widget build(BuildContext context) => IlchonApp.router(
    routerDelegate: _SingleScreenDelegate(pageKey, child),
    routeInformationParser: const IlchonRouteParser(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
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
