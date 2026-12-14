library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

enum IlchonTextFieldKind {
  /// Free text: one line unless the caller asks for more lines.
  text,

  /// Obscured digits only, for PIN entry.
  pin,

  /// Multi-line entry for pasting or typing recovery words: no autocorrect, no suggestions.
  words,

  /// Plain digits, such as an amount in whole units; shown in the clear.
  number,

  /// A signed decimal number, such as a premium percentage; shown in the clear.
  decimal,
}

/// Text input wrapping the platform text field; [label] is its accessible name.
final class IlchonTextField extends StatelessWidget {
  const IlchonTextField({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.kind = IlchonTextFieldKind.text,
    this.hintText,
    this.errorText,
    this.maxLength,
    this.minLines,
    this.maxLines,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.scrollPadding = const EdgeInsets.all(IlchonSpace.space20),
    this.clearLabel = '지우기',
  });

  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final IlchonTextFieldKind kind;
  final String? hintText;
  final String? errorText;
  final int? maxLength;
  final int? minLines;
  final int? maxLines;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final EdgeInsets scrollPadding;

  /// Accessible name of the clear button shown in text and number fields that have a [controller] and content.
  final String clearLabel;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller;
    if (controller == null) return _field(context, null);
    final clearable = enabled && kind != IlchonTextFieldKind.pin && kind != IlchonTextFieldKind.words;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => _field(
        context,
        !clearable || value.text.isEmpty
            ? null
            : IconButton(
                tooltip: clearLabel,
                constraints: const BoxConstraints(minWidth: IlchonSize.touch, minHeight: IlchonSize.touch),
                icon: Icon(
                  Icons.cancel_rounded,
                  size: IlchonSpace.space20,
                  color: IlchonTheme.of(context).colors.textFaint,
                ),
                onPressed: () {
                  controller.clear();
                  onChanged?.call('');
                },
              ),
      ),
    );
  }

  Widget _field(BuildContext context, Widget? suffixIcon) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final isPin = kind == IlchonTextFieldKind.pin;
    final isWords = kind == IlchonTextFieldKind.words;
    final effectiveMinLines = isPin ? 1 : (isWords ? (minLines ?? 3) : (minLines ?? 1));
    final effectiveMaxLines = isPin ? 1 : (isWords ? maxLines : (maxLines ?? effectiveMinLines));
    final isMultiline = !isPin && (effectiveMaxLines == null || effectiveMaxLines > 1);

    OutlineInputBorder border(Color color, [double width = IlchonStroke.regular]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(IlchonRadius.md),
      borderSide: BorderSide(color: color, width: width),
    );

    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      autofocus: autofocus,
      obscureText: isPin,
      obscuringCharacter: '●',
      enableSuggestions: !isPin && !isWords,
      autocorrect: !isPin && !isWords,
      enableIMEPersonalizedLearning: !isPin && !isWords,
      autofillHints: null,
      keyboardType: switch (kind) {
        IlchonTextFieldKind.pin || IlchonTextFieldKind.number => TextInputType.number,
        IlchonTextFieldKind.decimal => const TextInputType.numberWithOptions(decimal: true, signed: true),
        _ when isMultiline => TextInputType.multiline,
        _ => TextInputType.text,
      },
      textInputAction: textInputAction ?? (isMultiline ? TextInputAction.newline : TextInputAction.done),
      scrollPadding: scrollPadding,
      inputFormatters: [
        if (isPin) FilteringTextInputFormatter.digitsOnly,
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
      ],
      minLines: effectiveMinLines,
      maxLines: effectiveMaxLines,
      style: (isPin ? theme.text.heading3Numeric : theme.text.body1).copyWith(color: colors.text),
      cursorColor: colors.text,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        errorText: errorText,
        filled: true,
        fillColor: enabled ? colors.inputSurface : colors.disabledBg,
        suffixIcon: suffixIcon,
        constraints: const BoxConstraints(minHeight: IlchonSize.input),
        contentPadding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
        labelStyle: theme.text.body2.copyWith(color: colors.textDim),
        hintStyle: theme.text.body1.copyWith(color: colors.textFaint),
        errorStyle: theme.text.body3.copyWith(color: colors.dangerText),
        enabledBorder: border(colors.border),
        disabledBorder: border(colors.border),
        focusedBorder: border(colors.text, IlchonStroke.strong),
        errorBorder: border(colors.danger),
        focusedErrorBorder: border(colors.danger, IlchonStroke.strong),
      ),
    );
  }
}
