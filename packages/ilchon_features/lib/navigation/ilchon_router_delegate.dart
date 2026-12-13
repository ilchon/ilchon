import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import 'history_port.dart';
import 'nav_controller.dart';
import 'page_only_navigator_observer.dart';
import 'route_table.dart';
import 'screen_table.dart';

/// Draws the [NavController] state as Navigator pages and turns browser events into controller events.
///
/// History is reported by the controller through [HistoryPort], not through the Router, so
/// [currentConfiguration] stays null and the Router never writes to the address bar itself.
final class IlchonRouterDelegate extends RouterDelegate<String> with ChangeNotifier {
  IlchonRouterDelegate({required this.controller, required this.screens, required this.history}) {
    controller.addListener(notifyListeners);
  }

  final NavController controller;
  final ScreenTable screens;
  final HistoryPort history;

  @override
  String? get currentConfiguration => null;

  @override
  Future<void> setInitialRoutePath(String configuration) async {}

  @override
  Future<void> setNewRoutePath(String configuration) async {
    controller.onPopState(serial: history.serial, token: configuration.isEmpty ? null : configuration);
  }

  @override
  Future<bool> popRoute() async {
    final layers = controller.state.layers;
    if (layers.isEmpty) return false;
    controller.close(layers.last);
    return true;
  }

  @override
  void dispose() {
    controller.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final closeLabel = AppLocalizations.of(context)!.uiClose;
    final layers = state.layers;
    final pages = <Page<void>>[
      ScreenPage<void>(
        key: ValueKey('root-${state.tab.name}'),
        closeLabel: closeLabel,
        child: screens.root(context, state.tab),
      ),
      for (var i = 0; i < layers.length; i++) _pageOf(context, layers[i], closeLabel, isTop: i == layers.length - 1),
    ];
    return ChangeNotifierProvider<NavController>.value(
      value: controller,
      child: Navigator(
        pages: pages,
        onDidRemovePage: (_) {},
        observers: [if (!kReleaseMode) PageOnlyNavigatorObserver()],
      ),
    );
  }

  Page<void> _pageOf(BuildContext context, LayerKind kind, String closeLabel, {required bool isTop}) {
    final spec = specOfKind(kind);
    final key = ValueKey('layer-${spec.token}');
    final child = screens.buildLayer(context, kind);
    // Only the top layer can be closed, and the first setup screen has nothing to close to.
    final onClose = isTop && kind != LayerKind.setupStart ? () => controller.close(kind) : null;
    return switch (spec.presentation) {
      Presentation.screen => ScreenPage<void>(
        key: key,
        closeLabel: closeLabel,
        onClose: onClose,
        showCloseRow: !screens.ownAppBarLayers.contains(kind),
        child: child,
      ),
      Presentation.sheet => SheetPage<void>(key: key, closeLabel: closeLabel, onClose: onClose, child: child),
      Presentation.dialog => DialogPage<void>(
        key: key,
        closeLabel: closeLabel,
        onClose: onClose,
        barrierDismissible: kind != LayerKind.scamCheckDialog,
        child: child,
      ),
    };
  }
}
