// Ported from noncelab/coconut_wallet (MIT License, Copyright 2024 Nonce Lab, Inc.).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';

/// Interactive surface that shrinks briefly on press and shows an alpha-blended overlay and focus ring.
class CoconutShrinkAnimationButton extends StatefulWidget {
  const CoconutShrinkAnimationButton({
    super.key,
    this.child,
    this.childBuilder,
    required this.onPressed,
    this.onLongPress,
    this.pressedOverlayColor,
    this.pressedOverlayOpacity,
    this.defaultColor,
    this.disabledColor,
    this.borderRadius = 24.0,
    this.borderWidth = 2.0,
    this.border,
    this.borderGradient,
    this.animationEndValue = 0.97,
    this.isActive = true,
    this.shrinkContentOnly = false,
    this.semanticLabel,
  }) : assert(child != null || childBuilder != null, 'Either child or childBuilder must be provided.');

  final Widget? child;
  final Widget Function(BuildContext context, bool isPressed)? childBuilder;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final Color? pressedOverlayColor;
  final double? pressedOverlayOpacity;
  final Color? defaultColor;
  final Color? disabledColor;
  final double borderRadius;
  final double borderWidth;
  final Border? border;
  final Gradient? borderGradient;
  final double? animationEndValue;
  final bool isActive;
  final bool shrinkContentOnly;
  final String? semanticLabel;

  @override
  State<CoconutShrinkAnimationButton> createState() => _CoconutShrinkAnimationButtonState();
}

class _CoconutShrinkAnimationButtonState extends State<CoconutShrinkAnimationButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;
  bool _isPressed = false;
  bool _showFocus = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 100));
    _animation = Tween<double>(
      begin: 1.0,
      end: widget.animationEndValue ?? 0.97,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details, bool reduceMotion) {
    if (!widget.isActive) return;
    setState(() => _isPressed = true);
    if (!reduceMotion) {
      unawaited(_controller.forward());
    }
  }

  void _onTapUp(TapUpDetails details, bool reduceMotion) {
    if (!widget.isActive) return;
    if (!reduceMotion) {
      unawaited(_controller.reverse());
    }
    setState(() => _isPressed = false);
  }

  void _activate() {
    if (widget.isActive) widget.onPressed();
  }

  void _onTapCancel() {
    if (!widget.isActive) return;
    _controller.value = 0;
    setState(() => _isPressed = false);
  }

  void _onLongPress() {
    if (!widget.isActive || widget.onLongPress == null) return;
    widget.onLongPress!();
  }

  @override
  void didUpdateWidget(covariant CoconutShrinkAnimationButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animationEndValue != widget.animationEndValue) {
      _animation = Tween<double>(
        begin: 1.0,
        end: widget.animationEndValue ?? 0.97,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    }
    if (!widget.isActive && oldWidget.isActive) {
      _isPressed = false;
      unawaited(_controller.reverse());
    }
  }

  double _clampOpacity(double value) => value.clamp(0.0, 1.0);

  double _resolveOverlayOpacity(Color color) {
    if (widget.pressedOverlayOpacity != null) {
      return _clampOpacity(widget.pressedOverlayOpacity!);
    }
    if (color.a > 0 && color.a < 1) {
      return color.a;
    }
    return 0.12;
  }

  double _contrast(Color foreground, Color background) {
    final a = foreground.computeLuminance() + 0.05;
    final b = background.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final isDark = colors.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final overlayColor = (widget.pressedOverlayColor ?? const Color(0xFF141318)).withValues(alpha: 1.0);
    final overlayOpacity =
        widget.pressedOverlayOpacity ??
        (widget.pressedOverlayColor == null
            ? (isDark ? 0.5 : 0.12)
            : _resolveOverlayOpacity(widget.pressedOverlayColor!));
    final defaultColor = widget.defaultColor ?? colors.surface;
    final disabledColor = widget.disabledColor ?? colors.surface;

    final Color baseColor = widget.isActive ? defaultColor : disabledColor;
    final backgroundColor = widget.isActive && _isPressed
        ? Color.alphaBlend(overlayColor.withValues(alpha: overlayOpacity), baseColor)
        : baseColor;
    final focusSurface = Color.alphaBlend(backgroundColor, colors.surface);
    final contrastCandidate = isDark ? colors.bg : Colors.white;
    final focusColor = _contrast(colors.text, focusSurface) >= _contrast(contrastCandidate, focusSurface)
        ? colors.text
        : contrastCandidate;
    final bool useGradientBorder = widget.borderGradient != null;
    final child = widget.childBuilder != null ? widget.childBuilder!(context, _isPressed) : widget.child!;
    final scaleWidget = reduceMotion ? child : ScaleTransition(scale: _animation, child: child);

    final background = Container(
      foregroundDecoration: _showFocus && widget.isActive
          ? BoxDecoration(
              border: Border.all(color: focusColor, width: 3),
              borderRadius: BorderRadius.circular(widget.borderRadius + 2),
            )
          : null,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.borderRadius + 2),
        gradient: useGradientBorder ? widget.borderGradient : null,
        border: useGradientBorder ? null : widget.border ?? Border.all(color: Colors.transparent),
      ),
      child: AnimatedContainer(
        margin: EdgeInsets.all(useGradientBorder ? widget.borderWidth : 0),
        duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 100),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: backgroundColor, borderRadius: BorderRadius.circular(widget.borderRadius)),
        child: widget.shrinkContentOnly ? scaleWidget : child,
      ),
    );

    final detectorChild = widget.shrinkContentOnly || reduceMotion
        ? background
        : ScaleTransition(scale: _animation, child: background);

    return Semantics(
      button: true,
      enabled: widget.isActive,
      label: widget.semanticLabel,
      onTap: widget.isActive ? _activate : null,
      onLongPress: widget.isActive && widget.onLongPress != null ? _onLongPress : null,
      child: FocusableActionDetector(
        enabled: widget.isActive,
        mouseCursor: widget.isActive ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _showFocus = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          excludeFromSemantics: widget.semanticLabel != null,
          onTap: widget.isActive ? _activate : null,
          onTapDown: widget.isActive ? (d) => _onTapDown(d, reduceMotion) : null,
          onTapUp: widget.isActive ? (d) => _onTapUp(d, reduceMotion) : null,
          onTapCancel: widget.isActive ? _onTapCancel : null,
          onLongPress: widget.isActive && widget.onLongPress != null ? _onLongPress : null,
          child: widget.semanticLabel != null ? ExcludeSemantics(child: detectorChild) : detectorChild,
        ),
      ),
    );
  }
}
