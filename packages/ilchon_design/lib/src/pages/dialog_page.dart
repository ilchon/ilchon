library;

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

  static PopInvokedWithResultCallback<T> _forward<T>(VoidCallback? onClose) => (didPop, result) {
    if (!didPop) onClose?.call();
  };

  @override
  Route<T> createRoute(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    // The route outlives this page object, so content is read from the current page of the route.
    late final RawDialogRoute<T> route;
    route = RawDialogRoute<T>(
      settings: this,
      barrierDismissible: barrierDismissible,
      barrierColor: colors.backdrop,
      barrierLabel: closeLabel,
      transitionDuration: IlchonMotion.durationBase,
      pageBuilder: (context, animation, secondaryAnimation) {
        final page = route.settings as DialogPage<T>;
        final close = page.onClose;
        final body = Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.dialog),
            child: Material(
              color: colors.sheet,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.dialog)),
              clipBehavior: Clip.antiAlias,
              child: IlchonLayerBody(closeLabel: page.closeLabel, onClose: close, child: page.child),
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
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    return route;
  }
}
