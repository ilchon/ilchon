// Ported from noncelab/coconut_wallet (MIT License, Copyright 2024 Nonce Lab, Inc.).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../components/ilchon_icon.dart';
import '../components/ilchon_toast.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Rounded surface container that copies its text to the clipboard when tapped.
class CoconutCopyTextContainer extends StatefulWidget {
  const CoconutCopyTextContainer({
    super.key,
    required this.text,
    this.copyText,
    this.middleText,
    this.suffixText,
    this.suffixTextStyle,
    this.toastMsg,
    this.textAlign,
    this.textStyle,
    this.textRichText,
    this.showButton = true,
    this.padding,
    this.borderRadius = 24.0,
    this.backgroundColor,
    this.onCopy,
    this.semanticLabel,
  });

  final String text;
  final String? copyText;
  final String? middleText;
  final String? suffixText;
  final TextStyle? suffixTextStyle;
  final String? toastMsg;
  final TextAlign? textAlign;
  final TextStyle? textStyle;
  final RichText? textRichText;
  final bool showButton;
  final EdgeInsets? padding;
  final double borderRadius;
  final Color? backgroundColor;
  final FutureOr<void> Function(String value)? onCopy;
  final String? semanticLabel;

  @override
  State<CoconutCopyTextContainer> createState() => _CoconutCopyTextContainerState();
}

class _CoconutCopyTextContainerState extends State<CoconutCopyTextContainer> {
  bool _isPressing = false;
  bool _showFocus = false;

  Future<void> _copy() async {
    if (_isPressing) {
      setState(() => _isPressing = false);
    }
    final payload = widget.copyText ?? widget.text;
    if (widget.onCopy != null) {
      await widget.onCopy!(payload);
      return;
    }
    await Clipboard.setData(ClipboardData(text: payload));
    if (mounted && widget.toastMsg != null && widget.toastMsg!.isNotEmpty) {
      showIlchonToast(context, widget.toastMsg!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final foregroundColor = _isPressing ? colors.text.withValues(alpha: 0.5) : colors.text;
    final baseStyle = widget.textStyle ?? theme.text.body1Numeric;

    return Semantics(
      container: true,
      button: true,
      label: widget.semanticLabel ?? widget.text,
      onTap: () => unawaited(_copy()),
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (value) => setState(() => _showFocus = value),
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                unawaited(_copy());
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(_copy()),
            onTapDown: (_) => setState(() => _isPressing = true),
            onTapCancel: () => setState(() => _isPressing = false),
            child: Container(
              constraints: const BoxConstraints(minHeight: IlchonSize.controlMd),
              width: double.infinity,
              padding: widget.padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              foregroundDecoration: _showFocus
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                      border: Border.all(color: colors.text, width: 2),
                    )
                  : null,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                color: widget.backgroundColor ?? colors.surface,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: widget.textRichText != null
                            ? RichText(text: widget.textRichText!.text)
                            : Text(
                                widget.text,
                                textAlign: widget.textAlign ?? TextAlign.start,
                                style: baseStyle.copyWith(color: foregroundColor),
                              ),
                      ),
                      if (widget.middleText != null) ...[
                        const SizedBox(width: 16),
                        Text(widget.middleText!, style: theme.text.body2Numeric.copyWith(color: colors.textFaint)),
                        const SizedBox(width: 8),
                      ] else ...[
                        const SizedBox(width: 16),
                      ],
                      if (widget.showButton)
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: colors.surfaceMuted),
                          child: IlchonIcon(IlchonIconKind.copy, size: 16, color: foregroundColor),
                        ),
                    ],
                  ),
                  if (widget.suffixText != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.suffixText!,
                      style: widget.suffixTextStyle ?? theme.text.body2.copyWith(color: colors.textFaint),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
