library;

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_close_button.dart';

/// A centered dialog layer. The barrier and Escape end in [onClose]; the route never pops itself.
/// With [barrierDismissible] false only Escape and the close button close it.
final class DialogPage<T> extends Page<T> {
  DialogPage({
    required LocalKey super.key,
    required this.child,
    required this.closeLabel,
    this.onClose,
    this.barrierDismissible = true,
    super.name,
  }) : super(canPop: false, onPopInvoked: _forward(onClose));

  final Widget child;
  final String closeLabel;
  final VoidCallback? onClose;
  final bool barrierDismissible;

  static const double _scaleBegin = 0.95;
  static const double _scaleEnd = 1.0;

  static PopInvokedWithResultCallback<T> _forward<T>(VoidCallback? onClose) => (didPop, result) {
    if (!didPop) onClose?.call();
  };

  @override
  Route<T> createRoute(BuildContext context) {
    // The route outlives this page object, so content is read from the current page of the route.
    late final RawDialogRoute<T> route;
    CurvedAnimation? curved;
    route = RawDialogRoute<T>(
      settings: this,
      barrierDismissible: barrierDismissible,
      barrierColor: IlchonTheme.of(context).colors.backdrop,
      barrierLabel: closeLabel,
      transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : IlchonMotion.durationBase,
      pageBuilder: (context, animation, secondaryAnimation) {
        final page = route.settings as DialogPage<T>;
        final close = page.onClose;
        final body = Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.dialog),
            child: Semantics(
              role: SemanticsRole.dialog,
              scopesRoute: true,
              explicitChildNodes: true,
              child: Material(
                color: IlchonTheme.of(context).colors.sheet,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.dialog)),
                clipBehavior: Clip.antiAlias,
                child: IlchonLayerBody(closeLabel: page.closeLabel, onClose: close, child: page.child),
              ),
            ),
          ),
        );
        if (page.barrierDismissible || close == null) return body;
        // A route that ignores the barrier also ignores the default Escape action, so close on Escape here.
        return CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
          child: Focus(autofocus: true, child: body),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final motion = curved ??= CurvedAnimation(
          parent: animation,
          curve: IlchonMotion.easingOut,
          reverseCurve: IlchonMotion.easingIn,
        );
        return FadeTransition(
          opacity: motion,
          child: ScaleTransition(
            scale: Tween<double>(begin: _scaleBegin, end: _scaleEnd).animate(motion),
            child: child,
          ),
        );
      },
    );
    return route;
  }
}
