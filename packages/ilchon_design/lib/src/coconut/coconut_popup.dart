// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import 'korean_line_break.dart';

/// Structured modal popup body designed for declarative overlays such as `DialogPage`.
class CoconutPopup extends StatefulWidget {
  const CoconutPopup({
    super.key,
    required this.title,
    required this.description,
    required this.onTapRight,
    this.languageCode = 'ko',
    this.leftButtonText,
    this.rightButtonText,
    this.centerTitle = true,
    this.centerDescription = true,
    this.useFixedFontSize = false,
    this.keepKoreanWordBreak = false,
    this.onTapLeft,
    this.body,
    this.backgroundColor,
    this.titleColor,
    this.descriptionColor,
    this.leftButtonColor,
    this.rightButtonColor,
    this.titleTextStyle,
    this.descriptionTextStyle,
    this.descriptionSpan,
    this.leftButtonTextStyle,
    this.rightButtonTextStyle,
    this.titlePadding,
    this.descriptionPadding,
  });

  final String title;
  final String description;
  final InlineSpan? descriptionSpan;
  final VoidCallback onTapRight;
  final VoidCallback? onTapLeft;
  final String? leftButtonText;
  final String? rightButtonText;
  final bool centerTitle;
  final bool centerDescription;
  final bool useFixedFontSize;
  final bool keepKoreanWordBreak;
  final Widget? body;
  final Color? backgroundColor;
  final Color? titleColor;
  final Color? descriptionColor;
  final Color? leftButtonColor;
  final Color? rightButtonColor;
  final TextStyle? titleTextStyle;
  final TextStyle? descriptionTextStyle;
  final TextStyle? leftButtonTextStyle;
  final TextStyle? rightButtonTextStyle;
  final EdgeInsets? titlePadding;
  final EdgeInsets? descriptionPadding;
  final String languageCode;

  @override
  State<CoconutPopup> createState() => _CoconutPopupState();
}

class _CoconutPopupState extends State<CoconutPopup> {
  bool _isLeftButtonPressing = false;
  bool _isRightButtonPressing = false;

  String _getLeftButtonText() {
    if (widget.leftButtonText != null) return widget.leftButtonText!;
    return switch (widget.languageCode) {
      'ko' || 'kr' => '취소',
      'ja' || 'jp' => 'キャンセル',
      _ => 'Cancel',
    };
  }

  String _getRightButtonText() {
    if (widget.rightButtonText != null) return widget.rightButtonText!;
    return switch (widget.languageCode) {
      'ko' || 'kr' => '확인',
      'ja' || 'jp' => '確認',
      _ => 'OK',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final titleText = widget.keepKoreanWordBreak ? keepKoreanWords(widget.title) : widget.title;
    final descriptionText = widget.keepKoreanWordBreak ? keepKoreanWords(widget.description) : widget.description;
    final titleColor = widget.titleColor ?? colors.text;
    final descriptionColor = widget.descriptionColor ?? colors.textDim;
    final descriptionStyle = (widget.descriptionTextStyle ?? theme.text.body1).copyWith(color: descriptionColor);
    final titleStyle = (widget.titleTextStyle ?? theme.text.heading4).copyWith(
      color: titleColor,
      fontWeight: theme.typography.weightBold,
    );

    final content = Container(
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? colors.sheet,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
      ),
      child: IntrinsicHeight(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: widget.titlePadding ?? const EdgeInsets.only(top: 24, left: 24, right: 24, bottom: 12),
              child: Semantics(
                header: true,
                child: Text(
                  titleText,
                  semanticsLabel: widget.title,
                  style: titleStyle,
                  textAlign: widget.centerTitle ? TextAlign.center : null,
                ),
              ),
            ),
            Container(
              alignment: Alignment.topCenter,
              padding: widget.descriptionPadding ?? const EdgeInsets.only(left: 24, right: 24, top: 12, bottom: 12),
              constraints: const BoxConstraints(minHeight: 66),
              child: widget.descriptionSpan != null
                  ? RichText(
                      text: TextSpan(
                        style: descriptionStyle,
                        children: [
                          widget.keepKoreanWordBreak
                              ? keepKoreanWordsInSpan(widget.descriptionSpan!)
                              : widget.descriptionSpan!,
                        ],
                      ),
                      textAlign: widget.centerDescription ? TextAlign.center : TextAlign.start,
                      textScaler: widget.useFixedFontSize ? TextScaler.noScaling : MediaQuery.textScalerOf(context),
                    )
                  : Text(
                      descriptionText,
                      semanticsLabel: widget.description,
                      textAlign: widget.centerDescription ? TextAlign.center : null,
                      style: descriptionStyle,
                    ),
            ),
            if (widget.body case final body?) Padding(padding: const EdgeInsets.only(bottom: 12), child: body),
            Row(
              children: [
                if (widget.onTapLeft != null)
                  Expanded(
                    child: _PopupActionButton(
                      label: _getLeftButtonText(),
                      pressing: _isLeftButtonPressing,
                      textColor: widget.leftButtonColor ?? colors.text,
                      pressHighlightColor: colors.text.withValues(alpha: 0.2),
                      style:
                          widget.leftButtonTextStyle ??
                          theme.text.body1.copyWith(fontWeight: theme.typography.weightBold),
                      onPressChanged: (pressing) => setState(() => _isLeftButtonPressing = pressing),
                      onTap: widget.onTapLeft!,
                    ),
                  ),
                Expanded(
                  child: _PopupActionButton(
                    label: _getRightButtonText(),
                    pressing: _isRightButtonPressing,
                    textColor: widget.rightButtonColor ?? colors.text,
                    pressHighlightColor: colors.text.withValues(alpha: 0.2),
                    style:
                        widget.rightButtonTextStyle ??
                        theme.text.body1.copyWith(fontWeight: theme.typography.weightBold),
                    onPressChanged: (pressing) => setState(() => _isRightButtonPressing = pressing),
                    onTap: widget.onTapRight,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (!widget.useFixedFontSize) return content;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: content,
    );
  }
}

class _PopupActionButton extends StatelessWidget {
  const _PopupActionButton({
    required this.label,
    required this.pressing,
    required this.textColor,
    required this.pressHighlightColor,
    required this.style,
    required this.onPressChanged,
    required this.onTap,
  });

  final String label;
  final bool pressing;
  final Color textColor;
  final Color pressHighlightColor;
  final TextStyle style;
  final ValueChanged<bool> onPressChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            onPressChanged(false);
            onTap();
          },
          onTapCancel: () => onPressChanged(false),
          onTapDown: (_) => onPressChanged(true),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            color: pressing ? pressHighlightColor : Colors.transparent,
            alignment: Alignment.center,
            child: Text(label, style: style.copyWith(color: textColor)),
          ),
        ),
      ),
    );
  }
}
