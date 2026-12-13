library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// A tappable surface that briefly scales down while pressed.
final class IlchonShrinkButton extends StatefulWidget {
  const IlchonShrinkButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPress,
    this.borderRadius = IlchonRadius.card,
    this.backgroundColor,
    this.pressedOverlayColor,
    this.border,
    this.padding,
    this.semanticLabel,
    this.shrinkScale = 0.97,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? pressedOverlayColor;
  final BoxBorder? border;
  final EdgeInsetsGeometry? padding;
  final String? semanticLabel;
  final double shrinkScale;

  @override
  State<IlchonShrinkButton> createState() => _IlchonShrinkButtonState();
}

final class _IlchonShrinkButtonState extends State<IlchonShrinkButton> {
  int? _pressedPointer;

  @override
  void didUpdateWidget(IlchonShrinkButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null) _pressedPointer = null;
  }

  void _release(PointerEvent event) {
    if (_pressedPointer == event.pointer) setState(() => _pressedPointer = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final radius = BorderRadius.circular(widget.borderRadius);
    final hasLabel = widget.semanticLabel != null;
    final onLongPress = widget.onPressed == null ? null : widget.onLongPress;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final child = Listener(
      onPointerDown: (event) {
        if (widget.onPressed != null && _pressedPointer == null && !reduceMotion) {
          setState(() => _pressedPointer = event.pointer);
        }
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedScale(
        scale: _pressedPointer != null && !reduceMotion ? widget.shrinkScale : 1,
        duration: _pressedPointer != null || reduceMotion ? Duration.zero : IlchonMotion.durationPress,
        curve: IlchonMotion.easingOut,
        child: ClipRRect(
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: DecoratedBox(
            decoration: BoxDecoration(color: widget.backgroundColor, borderRadius: radius, border: widget.border),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onPressed,
                onLongPress: onLongPress,
                borderRadius: radius,
                overlayColor: WidgetStateProperty.resolveWith(
                  (states) =>
                      states.contains(WidgetState.pressed) ? widget.pressedOverlayColor ?? colors.pressedOverlay : null,
                ),
                splashFactory: NoSplash.splashFactory,
                excludeFromSemantics: hasLabel,
                child: Padding(
                  padding: widget.padding ?? EdgeInsets.zero,
                  child: hasLabel ? ExcludeSemantics(child: widget.child) : widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return hasLabel
        ? Semantics(
            button: true,
            enabled: widget.onPressed != null,
            label: widget.semanticLabel,
            onTap: widget.onPressed,
            onLongPress: onLongPress,
            child: child,
          )
        : child;
  }
}
