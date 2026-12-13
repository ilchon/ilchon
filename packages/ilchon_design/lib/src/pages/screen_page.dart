library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_close_button.dart';

/// A full-screen layer. Every way of leaving it goes through [onClose]; the route never pops itself.
final class ScreenPage<T> extends Page<T> {
  ScreenPage({
    required LocalKey super.key,
    required this.child,
    required this.closeLabel,
    this.onClose,
    this.showCloseRow = true,
    super.name,
  }) : super(canPop: false, onPopInvoked: _forward(onClose));

  final Widget child;
  final String closeLabel;

  /// Called when the router attempts to leave this screen or the close button is pressed.
  final VoidCallback? onClose;

  final bool showCloseRow;

  static PopInvokedWithResultCallback<T> _forward<T>(VoidCallback? onClose) => (didPop, result) {
    if (!didPop) onClose?.call();
  };

  @override
  Route<T> createRoute(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    CurvedAnimation? opacity;
    // The route outlives this page object, so content is read from the current page of the route.
    late final PageRouteBuilder<T> route;
    route = PageRouteBuilder<T>(
      settings: this,
      transitionDuration: reducedMotion ? Duration.zero : IlchonMotion.durationBase,
      reverseTransitionDuration: reducedMotion ? Duration.zero : const Duration(milliseconds: 160),
      pageBuilder: (context, animation, secondaryAnimation) {
        final page = route.settings as ScreenPage<T>;
        return Material(
          color: IlchonTheme.of(context).colors.bg,
          child: SafeArea(
            child: IlchonLayerBody(
              fill: true,
              closeLabel: page.closeLabel,
              onClose: page.showCloseRow ? page.onClose : null,
              child: page.child,
            ),
          ),
        );
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) => FadeTransition(
        opacity: opacity ??= CurvedAnimation(
          parent: animation,
          curve: IlchonMotion.easingOut,
          reverseCurve: IlchonMotion.easingIn,
        ),
        child: child,
      ),
    );
    return route;
  }
}
