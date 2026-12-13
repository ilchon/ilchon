import 'package:flutter/widgets.dart';

import 'route_table.dart';

/// Builds the content of one root tab.
typedef RootBuilder = Widget Function(BuildContext context, NavTab tab);

/// The screens the router can show: one root builder and one builder per layer.
/// A layer without a builder shows an empty placeholder until its screen exists.
final class ScreenTable {
  const ScreenTable({required this.root, this.layers = const {}, this.ownAppBarLayers = const {}});

  final RootBuilder root;
  final Map<LayerKind, WidgetBuilder> layers;

  /// Full-screen layers that draw their own top bar with a way back, so the page adds no close row above it.
  final Set<LayerKind> ownAppBarLayers;

  Widget buildLayer(BuildContext context, LayerKind kind) {
    final builder = layers[kind];
    return builder == null ? const SizedBox.shrink() : builder(context);
  }
}
