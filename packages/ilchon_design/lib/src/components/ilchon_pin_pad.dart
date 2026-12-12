library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// On-screen PIN entry: a row of boxes showing how many digits are in, an error slot and a numeric keypad.
///
/// The pad never hosts a platform text field, so browsers and password managers have nothing to fill or remember.
/// Physical digit and Backspace keys work while the pad has focus. The caller owns [pin] and updates it from
/// [onDigit], [onDelete] and [onClear].
final class IlchonPinPad extends StatefulWidget {
  const IlchonPinPad({
    super.key,
    required this.title,
    required this.pin,
    required this.onDigit,
    required this.onDelete,
    this.onClear,
    this.subtitle,
    this.errorText,
    this.length = 6,
    this.enabled = true,
    this.busy = false,
    this.digits,
    this.deleteLabel = '지우기',
    this.clearLabel = '전체 지우기',
    this.headerExtra,
    this.footer,
    this.autofocus = true,
  }) : assert(digits == null || digits.length == 10, 'digits needs ten keys: nine for rows 1–3, one bottom center');

  final String title;
  final String pin;
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;

  /// Shows a clear-all key at the bottom left when set.
  final VoidCallback? onClear;
  final String? subtitle;

  /// Shown in a slot that keeps its height when empty, so the keypad never jumps.
  final String? errorText;
  final int length;
  final bool enabled;

  /// Blocks input while the caller checks the PIN.
  final bool busy;

  /// Key order: indices 0–8 fill rows one to three, index 9 is bottom center. Defaults to 1–9 then 0.
  final List<String>? digits;
  final String deleteLabel;
  final String clearLabel;

  /// Placed under the error slot, e.g. a step indicator or a shuffle action.
  final Widget? headerExtra;

  /// Placed under the keypad, e.g. a forgot-PIN link.
  final Widget? footer;
  final bool autofocus;

  @override
  State<IlchonPinPad> createState() => _IlchonPinPadState();
}

const _defaultDigits = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];

final _physicalDigits = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.digit0: '0',
  LogicalKeyboardKey.digit1: '1',
  LogicalKeyboardKey.digit2: '2',
  LogicalKeyboardKey.digit3: '3',
  LogicalKeyboardKey.digit4: '4',
  LogicalKeyboardKey.digit5: '5',
  LogicalKeyboardKey.digit6: '6',
  LogicalKeyboardKey.digit7: '7',
  LogicalKeyboardKey.digit8: '8',
  LogicalKeyboardKey.digit9: '9',
  LogicalKeyboardKey.numpad0: '0',
  LogicalKeyboardKey.numpad1: '1',
  LogicalKeyboardKey.numpad2: '2',
  LogicalKeyboardKey.numpad3: '3',
  LogicalKeyboardKey.numpad4: '4',
  LogicalKeyboardKey.numpad5: '5',
  LogicalKeyboardKey.numpad6: '6',
  LogicalKeyboardKey.numpad7: '7',
  LogicalKeyboardKey.numpad8: '8',
  LogicalKeyboardKey.numpad9: '9',
};

final class _IlchonPinPadState extends State<IlchonPinPad> {
  bool get _interactive => widget.enabled && !widget.busy;

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed || keyboard.isAltPressed) return KeyEventResult.ignored;
    final digit = _physicalDigits[event.logicalKey];
    if (digit != null) {
      if (_interactive && event is KeyDownEvent) widget.onDigit(digit);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      if (_interactive && widget.pin.isNotEmpty) widget.onDelete();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final subtitle = widget.subtitle;
    final errorText = widget.errorText;
    final hasError = errorText != null && errorText.isNotEmpty;
    final headerExtra = widget.headerExtra;
    final footer = widget.footer;

    final header = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.title,
            textAlign: TextAlign.center,
            style: theme.text.heading3.copyWith(color: colors.text),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: IlchonSpace.space8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: theme.text.body2.copyWith(color: colors.textDim),
          ),
        ],
        const SizedBox(height: IlchonSpace.space24),
        _PinBoxes(length: widget.length, filled: widget.pin.length),
        const SizedBox(height: IlchonSpace.space12),
        Visibility(
          visible: hasError,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Semantics(
            liveRegion: true,
            child: Text(
              errorText ?? '',
              textAlign: TextAlign.center,
              style: theme.text.body3.copyWith(color: colors.dangerText),
            ),
          ),
        ),
        if (headerExtra != null) ...[const SizedBox(height: IlchonSpace.space8), Center(child: headerExtra)],
      ],
    );

    final keypad = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: IlchonSize.form),
        child: _Keypad(
          digits: widget.digits ?? _defaultDigits,
          interactive: _interactive,
          canDelete: _interactive && widget.pin.isNotEmpty,
          onDigit: widget.onDigit,
          onDelete: widget.onDelete,
          onClear: widget.onClear,
          deleteLabel: widget.deleteLabel,
          clearLabel: widget.clearLabel,
        ),
      ),
    );

    final bottom = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        keypad,
        if (footer != null)
          Padding(
            padding: const EdgeInsets.only(top: IlchonSpace.space8, bottom: IlchonSpace.space16),
            child: Center(child: footer),
          ),
      ],
    );

    return Focus(
      autofocus: widget.autofocus,
      onKeyEvent: _onKeyEvent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.hasBoundedHeight) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: IlchonSpace.space24),
                bottom,
              ],
            );
          }
          // Fills a tall viewport with the keypad pinned to the bottom; scrolls instead of overflowing a short one.
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: IlchonSpace.space24),
                    const Spacer(),
                    bottom,
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

final class _PinBoxes extends StatelessWidget {
  const _PinBoxes({required this.length, required this.filled});

  final int length;
  final int filled;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    return ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < length; index++) ...[
              if (index > 0) const SizedBox(width: IlchonSpace.space8),
              DecoratedBox(
                key: ValueKey('ilchon-pin-box-$index'),
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  borderRadius: BorderRadius.circular(IlchonRadius.pinBox),
                  border: Border.all(
                    color: index == filled ? colors.borderStrong : Colors.transparent,
                    width: IlchonStroke.regular,
                  ),
                ),
                child: SizedBox.square(
                  dimension: IlchonSize.pinBox,
                  child: index < filled
                      ? Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: colors.text, shape: BoxShape.circle),
                            child: const SizedBox.square(dimension: IlchonSpace.space12),
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.digits,
    required this.interactive,
    required this.canDelete,
    required this.onDigit,
    required this.onDelete,
    required this.onClear,
    required this.deleteLabel,
    required this.clearLabel,
  });

  final List<String> digits;
  final bool interactive;
  final bool canDelete;
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final VoidCallback? onClear;
  final String deleteLabel;
  final String clearLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final onClear = this.onClear;

    Widget digitKey(String digit) => _KeyButton(
      label: digit,
      enabled: interactive,
      onTap: () => onDigit(digit),
      child: Text(
        digit,
        style: theme.text.heading3Numeric.copyWith(color: interactive ? colors.text : colors.disabledText),
      ),
    );

    final clearKey = onClear == null
        ? const SizedBox.shrink()
        : _KeyButton(
            label: clearLabel,
            enabled: interactive,
            onTap: onClear,
            child: Text(
              clearLabel,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: theme.text.body3.copyWith(color: interactive ? colors.textDim : colors.disabledText),
            ),
          );

    final deleteKey = _KeyButton(
      label: deleteLabel,
      enabled: canDelete,
      onTap: onDelete,
      child: Icon(
        Icons.backspace_outlined,
        size: IlchonSpace.space24,
        color: canDelete ? colors.text : colors.disabledText,
      ),
    );

    Widget row(List<Widget> keys) => Row(children: [for (final key in keys) Expanded(child: key)]);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var start = 0; start < 9; start += 3) row([for (final d in digits.sublist(start, start + 3)) digitKey(d)]),
        row([clearKey, digitKey(digits[9]), deleteKey]),
      ],
    );
  }
}

final class _KeyButton extends StatefulWidget {
  const _KeyButton({required this.label, required this.enabled, required this.onTap, required this.child});

  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_KeyButton> createState() => _KeyButtonState();
}

final class _KeyButtonState extends State<_KeyButton> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (_isPressed != value) setState(() => _isPressed = value);
  }

  @override
  void didUpdateWidget(_KeyButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _isPressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final enabled = widget.enabled;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: enabled ? widget.onTap : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? widget.onTap : null,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          child: Padding(
            padding: const EdgeInsets.all(IlchonSpace.space2),
            child: AnimatedContainer(
              duration: IlchonMotion.durationPress,
              curve: IlchonMotion.easingOut,
              constraints: const BoxConstraints(minHeight: IlchonSize.keypadRow),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _isPressed ? colors.surfaceMuted : Colors.transparent,
                borderRadius: BorderRadius.circular(IlchonRadius.pinBox),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
