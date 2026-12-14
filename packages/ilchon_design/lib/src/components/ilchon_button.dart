library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_spinner.dart';

enum IlchonButtonVariant { primary, secondary, text }

/// Action button. A null [onPressed] or [loading] disables it; the [label] stays its accessible name.
final class IlchonButton extends StatefulWidget {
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
  State<IlchonButton> createState() => _IlchonButtonState();
}

final class _IlchonButtonState extends State<IlchonButton> {
  int? _pressedPointer;

  VoidCallback? get _callback => widget.loading ? null : widget.onPressed;

  @override
  void didUpdateWidget(IlchonButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_callback == null) _pressedPointer = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final labelStyle = theme.text.body1.copyWith(fontWeight: theme.typography.weightBold);
    final isText = widget.variant == IlchonButtonVariant.text;
    final isPrimary = widget.variant == IlchonButtonVariant.primary;
    final height = isText ? IlchonSize.touch : IlchonSize.controlLg;

    final (onFill, pressedFill, fill) = switch ((isPrimary, widget.destructive)) {
      (true, true) => (colors.onDanger, colors.dangerPressed, colors.danger),
      (true, false) => (colors.onPrimary, colors.primarySolidPressed, colors.primary),
      (false, true) => (colors.dangerText, null, isText ? null : colors.surfaceMuted),
      (false, false) => (colors.text, null, isText ? null : colors.surfaceMuted),
    };
    final pressedOverlay = isPrimary
        ? fill?.withValues(alpha: 0)
        : widget.destructive
        ? colors.dangerSoft
        : colors.pressedOverlay;

    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(widget.expand ? double.infinity : IlchonSize.touch, height)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: IlchonSpace.space20)),
      elevation: const WidgetStatePropertyAll(0),
      textStyle: WidgetStatePropertyAll(labelStyle),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.md))),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => !widget.loading && states.contains(WidgetState.disabled)
            ? (isText ? null : colors.disabledBg)
            : states.contains(WidgetState.pressed)
            ? pressedFill ?? fill
            : fill,
      ),
      overlayColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.pressed) ? pressedOverlay : null,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => !widget.loading && states.contains(WidgetState.disabled) ? colors.disabledText : onFill,
      ),
      side: widget.variant == IlchonButtonVariant.secondary
          ? WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: !widget.loading && states.contains(WidgetState.disabled) ? colors.border : colors.borderSubtle,
                width: IlchonStroke.regular,
              ),
            )
          : null,
    );

    final label = widget.label;
    final content = widget.loading
        ? Stack(
            alignment: Alignment.center,
            children: [
              Text(label, maxLines: 1, style: TextStyle(color: onFill.withValues(alpha: 0))),
              IlchonSpinner(size: IlchonSpace.space20, color: onFill),
            ],
          )
        : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final child = Semantics(label: label, excludeSemantics: true, child: content);

    final button = switch (widget.variant) {
      IlchonButtonVariant.primary => FilledButton(onPressed: _callback, style: style, child: child),
      IlchonButtonVariant.secondary => OutlinedButton(onPressed: _callback, style: style, child: child),
      IlchonButtonVariant.text => TextButton(onPressed: _callback, style: style, child: child),
    };
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;

    return MergeSemantics(
      child: Listener(
        onPointerDown: (event) {
          if (_callback != null && _pressedPointer == null) {
            setState(() => _pressedPointer = event.pointer);
          }
        },
        onPointerUp: (event) => _releasePointer(event.pointer),
        onPointerCancel: (event) => _releasePointer(event.pointer),
        child: AnimatedScale(
          scale: _pressedPointer != null && !reduceMotion ? 0.97 : 1.0,
          duration: IlchonMotion.durationPress,
          curve: IlchonMotion.easingInOut,
          child: Opacity(opacity: widget.loading ? 0.8 : 1, child: button),
        ),
      ),
    );
  }

  void _releasePointer(int pointer) {
    if (_pressedPointer == pointer) setState(() => _pressedPointer = null);
  }
}
