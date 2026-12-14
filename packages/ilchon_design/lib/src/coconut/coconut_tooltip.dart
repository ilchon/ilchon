// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import 'bubble_clipper.dart';
import 'korean_line_break.dart';

/// Tooltip severity state determining its accent color and default icon.
enum CoconutTooltipState {
  info('info', Icons.info_outline),
  normal('normal', Icons.info_outline),
  success('success', Icons.check_circle_outline),
  warning('warning', Icons.warning_amber_rounded),
  error('error', Icons.error_outline);

  const CoconutTooltipState(this.code, this.iconData);

  final String code;
  final IconData iconData;

  factory CoconutTooltipState.getByCode(String code) {
    return CoconutTooltipState.values.firstWhere((value) => value.code == code);
  }
}

/// Tooltip presentation mode.
enum CoconutTooltipType { placement, fixed, fixedClosable }

/// Customizable tooltip supporting placement speech bubbles, fixed banners, and closable banners.
class CoconutToolTip extends StatefulWidget {
  const CoconutToolTip({
    super.key,
    required this.tooltipType,
    required this.richText,
    this.tooltipState = CoconutTooltipState.info,
    this.showIcon = true,
    this.icon,
    this.baseBackgroundColor = Colors.transparent,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius,
    this.onTapRemove,
    this.closeLabel,
    this.padding,
    this.isBubbleClipperSideLeft = true,
    this.isPlacementTooltipVisible = false,
    this.animateOnBuild = false,
    this.width,
    this.iconPosition = Offset.zero,
    this.iconSize = Size.zero,
    this.keepKoreanWordBreak = false,
  }) : assert(
         tooltipType != CoconutTooltipType.placement || (width != null && onTapRemove != null),
         'When using CoconutTooltipType.placement, width and onTapRemove must not be null.',
       );

  final CoconutTooltipType tooltipType;
  final CoconutTooltipState tooltipState;
  final RichText richText;
  final bool showIcon;
  final Widget? icon;
  final Color? baseBackgroundColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final double? borderRadius;
  final VoidCallback? onTapRemove;
  final String? closeLabel;
  final EdgeInsets? padding;
  final double? width;
  final Offset iconPosition;
  final Size iconSize;
  final bool isBubbleClipperSideLeft;
  final bool isPlacementTooltipVisible;
  final bool animateOnBuild;
  final bool keepKoreanWordBreak;

  @override
  State<CoconutToolTip> createState() => _CoconutToolTipState();
}

class _CoconutToolTipState extends State<CoconutToolTip> {
  bool _isVisibleAnimated = false;

  @override
  void initState() {
    super.initState();
    if (widget.tooltipType == CoconutTooltipType.placement && widget.isPlacementTooltipVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isPlacementTooltipVisible) {
          setState(() => _isVisibleAnimated = true);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant CoconutToolTip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlacementTooltipVisible != oldWidget.isPlacementTooltipVisible) {
      setState(() => _isVisibleAnimated = widget.isPlacementTooltipVisible);
    }
  }

  Widget _effectiveRichText() {
    final span = widget.keepKoreanWordBreak ? keepKoreanWordsInSpan(widget.richText.text) : widget.richText.text;
    return Text.rich(
      span,
      textAlign: widget.richText.textAlign,
      softWrap: widget.richText.softWrap,
      overflow: widget.richText.overflow,
      maxLines: widget.richText.maxLines,
      textScaler: widget.richText.textScaler == TextScaler.noScaling ? null : widget.richText.textScaler,
      textWidthBasis: widget.richText.textWidthBasis,
      textHeightBehavior: widget.richText.textHeightBehavior,
      locale: widget.richText.locale,
    );
  }

  (Color accent, Color softBackground) _stateColors(IlchonColorSet colors) => switch (widget.tooltipState) {
    CoconutTooltipState.info => (colors.info, colors.infoSoft),
    CoconutTooltipState.normal => (colors.textDim, colors.surfaceMuted),
    CoconutTooltipState.success => (colors.success, colors.successSoft),
    CoconutTooltipState.warning => (colors.warning, colors.warningSoft),
    CoconutTooltipState.error => (colors.danger, colors.dangerSoft),
  };

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final (accentColor, softBackground) = _stateColors(colors);
    final radius = widget.borderRadius ?? 16.0;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final richText = _effectiveRichText();

    switch (widget.tooltipType) {
      case CoconutTooltipType.placement:
        final padding = widget.padding ?? const EdgeInsets.only(top: 25, left: 18, right: 18, bottom: 10);
        final backgroundColor = widget.backgroundColor ?? colors.surfaceMuted;
        return Visibility(
          visible: widget.isPlacementTooltipVisible,
          child: AnimatedOpacity(
            opacity: !widget.animateOnBuild || reduceMotion ? 1.0 : (_isVisibleAnimated ? 1.0 : 0.0),
            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 1000),
            child: GestureDetector(
              onTap: widget.onTapRemove,
              child: ClipPath(
                clipper: widget.isBubbleClipperSideLeft ? LeftTriangleBubbleClipper() : RightTriangleBubbleClipper(),
                child: Container(
                  width: widget.width,
                  padding: padding,
                  color: backgroundColor,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Flexible(child: richText)],
                  ),
                ),
              ),
            ),
          ),
        );

      case CoconutTooltipType.fixed:
        final padding = widget.padding ?? const EdgeInsets.all(16);
        final borderColor = widget.borderColor ?? accentColor.withValues(alpha: 0.7);
        final backgroundColor = widget.backgroundColor ?? softBackground;
        final leadingIcon = widget.icon ?? Icon(widget.tooltipState.iconData, size: 18, color: accentColor);
        return Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: widget.baseBackgroundColor,
                  borderRadius: BorderRadius.circular(radius),
                ),
              ),
            ),
            Container(
              padding: padding,
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(width: 1, color: borderColor),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.showIcon) Padding(padding: const EdgeInsets.only(right: 8), child: leadingIcon),
                  Expanded(child: richText),
                ],
              ),
            ),
          ],
        );

      case CoconutTooltipType.fixedClosable:
        final padding = widget.padding ?? const EdgeInsets.fromLTRB(12, 12, 40, 12);
        final backgroundColor = widget.backgroundColor ?? colors.surfaceMuted;
        final borderColor = widget.borderColor ?? colors.surfaceMuted;
        return LayoutBuilder(
          builder: (context, constraints) {
            return Container(
              constraints: BoxConstraints(minHeight: 60, minWidth: widget.width ?? constraints.maxWidth),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(width: 1, color: borderColor),
              ),
              child: Stack(
                children: [
                  Padding(padding: padding, child: richText),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton(
                      iconSize: 16,
                      tooltip: widget.closeLabel ?? '닫기',
                      onPressed: widget.onTapRemove,
                      icon: Icon(Icons.close, size: 16, color: colors.text),
                    ),
                  ),
                ],
              ),
            );
          },
        );
    }
  }
}
