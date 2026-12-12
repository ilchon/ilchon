import 'package:flutter/widgets.dart';

/// Fails loudly when a route is pushed without going through a [Page], that is, imperatively.
final class PageOnlyNavigatorObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings is! Page<dynamic>) {
      throw FlutterError(
        'A route was pushed imperatively (${route.settings.name ?? route.runtimeType}). '
        'Every screen, sheet and dialog must be a Page built by the router delegate.',
      );
    }
  }
}
