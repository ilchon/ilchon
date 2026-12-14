// Ported from noncelab/coconut_wallet (MIT License, Copyright 2024 Nonce Lab, Inc.).
library;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';

/// Text action button rendered with an underline of matching width.
class CoconutUnderlinedButton extends StatefulWidget {
  const CoconutUnderlinedButton({
    super.key,
    required this.text,
    this.textStyle,
    this.lineWidth = 1,
    required this.onTap,
    this.padding,
    this.defaultColor,
    this.pressingColor,
    this.isActive = true,
  });

  final String text;
  final TextStyle? textStyle;
  final double lineWidth;
  final VoidCallback onTap;
  final EdgeInsetsGeometry? padding;
  final Color? defaultColor;
  final Color? pressingColor;
  final bool isActive;

  @override
  State<CoconutUnderlinedButton> createState() => _CoconutUnderlinedButtonState();
}

class _CoconutUnderlinedButtonState extends State<CoconutUnderlinedButton> {
  bool _isPressing = false;
  bool _showFocus = false;

  void _handleTap() {
    if (!widget.isActive) return;
    widget.onTap();
    if (_isPressing) {
      setState(() => _isPressing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final resolvedStyle = widget.textStyle ?? theme.text.body2.copyWith(fontWeight: theme.typography.weightBold);
    final baseColor = widget.defaultColor ?? colors.text;
    final color = !widget.isActive
        ? baseColor.withValues(alpha: 0.2)
        : _isPressing
        ? widget.pressingColor ?? baseColor.withValues(alpha: 0.5)
        : baseColor;

    final textPainter = TextPainter(
      text: TextSpan(text: widget.text, style: resolvedStyle),
      maxLines: 1,
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();

    return Semantics(
      container: true,
      button: true,
      enabled: widget.isActive,
      label: widget.text,
      onTap: widget.isActive ? _handleTap : null,
      child: ExcludeSemantics(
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
                _handleTap();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.isActive ? _handleTap : null,
            onTapDown: widget.isActive ? (_) => setState(() => _isPressing = true) : null,
            onTapCancel: widget.isActive ? () => setState(() => _isPressing = false) : null,
            child: Container(
              foregroundDecoration: _showFocus && widget.isActive
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: color, width: 2),
                    )
                  : null,
              padding: widget.padding ?? const EdgeInsets.all(4),
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.text,
                      textAlign: TextAlign.center,
                      softWrap: true,
                      style: resolvedStyle.copyWith(color: color),
                    ),
                    Container(width: textPainter.width + 4, height: widget.lineWidth, color: color),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
