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

final class _IlchonShrinkButtonState extends State<IlchonShrinkButton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: IlchonMotion.durationPress);
  late final CurvedAnimation _curve = CurvedAnimation(parent: _controller, curve: IlchonMotion.easingInOut);
  late Animation<double> _scale = Tween<double>(begin: 1.0, end: widget.shrinkScale).animate(_curve);

  @override
  void didUpdateWidget(IlchonShrinkButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shrinkScale != oldWidget.shrinkScale) {
      _scale = Tween<double>(begin: 1.0, end: widget.shrinkScale).animate(_curve);
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleHighlight(bool pressed) {
    if (pressed && MediaQuery.maybeDisableAnimationsOf(context) != true) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final radius = BorderRadius.circular(widget.borderRadius);
    final hasLabel = widget.semanticLabel != null;
    final onLongPress = widget.onPressed == null ? null : widget.onLongPress;
    final child = ScaleTransition(
      scale: MediaQuery.maybeDisableAnimationsOf(context) == true ? const AlwaysStoppedAnimation(1.0) : _scale,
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
              onHighlightChanged: _handleHighlight,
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
