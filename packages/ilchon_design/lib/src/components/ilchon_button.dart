library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_spinner.dart';

enum IlchonButtonVariant { primary, secondary, text }

/// Action button. A null [onPressed] or [loading] disables it; the [label] stays its accessible name.
final class IlchonButton extends StatelessWidget {
  const IlchonButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = IlchonButtonVariant.primary,
    this.loading = false,
    this.destructive = false,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IlchonButtonVariant variant;
  final bool loading;

  /// Uses the danger color for the fill (primary) or the label (secondary, text).
  final bool destructive;

  /// Stretches to the available width; otherwise the button is only as wide as its label.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final labelStyle = theme.text.body1.copyWith(fontWeight: theme.typography.weightBold);
    final isText = variant == IlchonButtonVariant.text;
    final hasFill = variant == IlchonButtonVariant.primary;
    final height = isText ? IlchonSize.touch : IlchonSize.controlLg;

    final (onFill, pressedFill, fill) = switch ((hasFill, destructive)) {
      (true, true) => (colors.onDanger, colors.dangerPressed, colors.danger),
      (true, false) => (colors.onPrimary, colors.primaryPressed, colors.primary),
      (false, true) => (colors.dangerText, colors.dangerSoft, colors.bg),
      (false, false) => (colors.text, colors.pressedOverlay, colors.bg),
    };

    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(expand ? double.infinity : IlchonSize.touch, height)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: IlchonSpace.space20)),
      elevation: const WidgetStatePropertyAll(0),
      textStyle: WidgetStatePropertyAll(labelStyle),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(isText ? IlchonRadius.sm : IlchonRadius.md)),
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? (hasFill ? colors.disabledBg : null)
            : states.contains(WidgetState.pressed)
            ? pressedFill
            : (hasFill ? fill : null),
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? colors.disabledText : onFill,
      ),
      side: variant == IlchonButtonVariant.secondary
          ? WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.disabled) ? colors.border : colors.borderStrong,
                width: IlchonStroke.regular,
              ),
            )
          : null,
    );

    final child = loading
        ? Stack(
            alignment: Alignment.center,
            children: [
              Text(label, maxLines: 1, style: const TextStyle(color: Colors.transparent)),
              IlchonSpinner(size: IlchonSpace.space20, color: onFill),
            ],
          )
        : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final callback = loading ? null : onPressed;

    return switch (variant) {
      IlchonButtonVariant.primary => FilledButton(onPressed: callback, style: style, child: child),
      IlchonButtonVariant.secondary => OutlinedButton(onPressed: callback, style: style, child: child),
      IlchonButtonVariant.text => TextButton(onPressed: callback, style: style, child: child),
    };
  }
}
