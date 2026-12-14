// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'dart:math' show pi;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';

/// Severity level for Coconut toast banners and floating toasts.
enum CoconutToastLevel {
  info,
  warning,
  error,
  success;

  Color borderColor(IlchonColorSet colors) => switch (this) {
    CoconutToastLevel.info => colors.border,
    CoconutToastLevel.warning => colors.warning,
    CoconutToastLevel.error => colors.danger,
    CoconutToastLevel.success => colors.success,
  };

  Gradient borderGradient(IlchonColorSet colors) =>
      LinearGradient(colors: [borderColor(colors), colors.surfaceMuted], transform: const GradientRotation(pi / 6));
}

/// Declarative Coconut-style top warning or status toast banner safe for host embedding.
class CoconutToastBanner extends StatefulWidget {
  const CoconutToastBanner({
    super.key,
    required this.text,
    this.level = CoconutToastLevel.info,
    this.isVisibleIcon = false,
    this.icon,
    this.iconSize = 16,
    this.iconRightPadding = 6,
    this.textStyle,
    this.backgroundColor,
    this.borderColor,
    this.borderGradient,
    this.textColor,
    this.borderWidth = 0.5,
    this.visible = true,
    this.onDismiss,
    this.margin,
    this.semanticLabel,
  });

  final String text;
  final CoconutToastLevel level;
  final bool isVisibleIcon;
  final Widget? icon;
  final double iconSize;
  final double iconRightPadding;
  final TextStyle? textStyle;
  final Color? backgroundColor;
  final Color? borderColor;
  final Gradient? borderGradient;
  final Color? textColor;
  final double borderWidth;
  final bool visible;
  final VoidCallback? onDismiss;
  final EdgeInsetsGeometry? margin;
  final String? semanticLabel;

  @override
  State<CoconutToastBanner> createState() => _CoconutToastBannerState();
}

class _CoconutToastBannerState extends State<CoconutToastBanner> {
  bool _dismissFiredInGesture = false;

  IconData _defaultIconData() => switch (widget.level) {
    CoconutToastLevel.info => Icons.info_outline,
    CoconutToastLevel.warning => Icons.warning_amber_rounded,
    CoconutToastLevel.error => Icons.error_outline,
    CoconutToastLevel.success => Icons.check_circle_outline,
  };

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final isDark = colors.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final accentColor =
        widget.borderColor ?? (widget.level == CoconutToastLevel.info ? colors.text : widget.level.borderColor(colors));
    final resolvedStyle = (widget.textStyle ?? theme.text.body2).copyWith(
      decoration: TextDecoration.none,
      color: widget.textColor ?? colors.text,
    );
    final lineHeight = (resolvedStyle.fontSize ?? 14) * (resolvedStyle.height ?? 1.4);

    final banner = GestureDetector(
      onVerticalDragStart: widget.onDismiss == null ? null : (_) => _dismissFiredInGesture = false,
      onVerticalDragUpdate: widget.onDismiss == null
          ? null
          : (details) {
              if (!_dismissFiredInGesture && (details.primaryDelta ?? 0) < -5) {
                _dismissFiredInGesture = true;
                widget.onDismiss!();
              }
            },
      onVerticalDragEnd: widget.onDismiss == null ? null : (_) => _dismissFiredInGesture = false,
      onVerticalDragCancel: widget.onDismiss == null ? null : () => _dismissFiredInGesture = false,
      child: Semantics(
        liveRegion: true,
        label: widget.semanticLabel ?? widget.text,
        child: Container(
          margin: widget.margin ?? const EdgeInsets.fromLTRB(12, 16, 12, 12),
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: widget.borderColor != null
                ? null
                : (widget.borderGradient ?? widget.level.borderGradient(colors)),
            color: widget.borderColor,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF141318).withValues(alpha: isDark ? 0.4 : 0.12),
                blurRadius: 16,
                spreadRadius: 0,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: EdgeInsets.all(widget.borderWidth),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 13),
            decoration: BoxDecoration(
              color: widget.backgroundColor ?? colors.surface,
              borderRadius: BorderRadius.circular(12 - widget.borderWidth),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.isVisibleIcon)
                  Container(
                    height: lineHeight,
                    padding: EdgeInsets.only(right: widget.iconRightPadding),
                    child: Center(
                      child: widget.icon ?? Icon(_defaultIconData(), size: widget.iconSize, color: accentColor),
                    ),
                  )
                else
                  SizedBox(height: widget.iconSize),
                Flexible(child: Text(widget.text, style: resolvedStyle)),
              ],
            ),
          ),
        ),
      ),
    );

    return AnimatedOpacity(
      opacity: widget.visible ? 1.0 : 0.0,
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: IgnorePointer(ignoring: !widget.visible, child: banner),
    );
  }
}
