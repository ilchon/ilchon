library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_close_button.dart';

/// Fling speed (logical pixels per second) from which a downward drag counts as closing the sheet.
const double _dismissFlingVelocity = 700;

// RawDialogRoute otherwise uses the opening duration in both directions.
final class _SheetRoute<T> extends RawDialogRoute<T> {
  _SheetRoute({
    required super.settings,
    required super.barrierColor,
    required super.barrierLabel,
    required super.transitionDuration,
    required super.pageBuilder,
    required super.transitionBuilder,
  });

  @override
  Duration get reverseTransitionDuration =>
      transitionDuration == Duration.zero ? Duration.zero : const Duration(milliseconds: 160);
}

/// A bottom sheet layer. The barrier, a downward drag, Escape and the close button all end in [onClose];
/// the route never pops itself, so the browser history stays the single place that closes layers.
final class SheetPage<T> extends Page<T> {
  SheetPage({required LocalKey super.key, required this.child, required this.closeLabel, this.onClose, super.name})
    : super(canPop: false, onPopInvoked: _forward(onClose));

  final Widget child;
  final String closeLabel;
  final VoidCallback? onClose;

  static const double _none = 0;
  static const double _fullHeight = 1;

  static PopInvokedWithResultCallback<T> _forward<T>(VoidCallback? onClose) => (didPop, result) {
    if (!didPop) onClose?.call();
  };

  @override
  Route<T> createRoute(BuildContext context) {
    // The route outlives this page object, so content is read from the current page of the route.
    late final _SheetRoute<T> route;
    Animation<Offset>? position;
    route = _SheetRoute<T>(
      settings: this,
      barrierColor: IlchonTheme.of(context).colors.backdrop,
      barrierLabel: closeLabel,
      transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : IlchonMotion.durationBase,
      pageBuilder: (context, animation, secondaryAnimation) {
        final page = route.settings as SheetPage<T>;
        final colors = IlchonTheme.of(context).colors;
        // Lifts the sheet above the soft keyboard when no enclosing Scaffold has already consumed the inset.
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) > _dismissFlingVelocity) page.onClose?.call();
                },
                child: Material(
                  color: colors.sheet,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(IlchonRadius.sheet)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SafeArea(
                    top: false,
                    child: IlchonLayerBody(
                      closeLabel: page.closeLabel,
                      onClose: page.onClose,
                      header: Padding(
                        padding: const EdgeInsets.only(top: IlchonSpace.space12),
                        child: Center(
                          child: SizedBox(
                            width: IlchonSize.handleWidth,
                            height: IlchonSize.handleHeight,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.sheetHandle,
                                borderRadius: BorderRadius.circular(IlchonRadius.pill),
                              ),
                            ),
                          ),
                        ),
                      ),
                      child: page.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) => MediaQuery.disableAnimationsOf(context)
          ? child
          : SlideTransition(
              position: position ??= Tween<Offset>(begin: const Offset(_none, _fullHeight), end: Offset.zero).animate(
                CurvedAnimation(parent: animation, curve: IlchonMotion.easingOut, reverseCurve: IlchonMotion.easingIn),
              ),
              child: child,
            ),
    );
    return route;
  }
}
