library;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../coconut/animation/shake_animation.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_spinner.dart';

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
    this.filledCount,
    this.busyLabel,
    this.errorEpoch = 0,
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

  /// Keeps the dots visible after the caller has cleared the submitted PIN.
  final int? filledCount;
  final String? busyLabel;

  /// Increment for each failed attempt, even when the message is unchanged.
  final int errorEpoch;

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

final class _IlchonPinPadState extends State<IlchonPinPad> with SingleTickerProviderStateMixin {
  final GlobalKey<CoconutShakeAnimationState> _shakeKey = GlobalKey();
  late final _errorFlash = AnimationController(vsync: this, duration: IlchonMotion.durationShake);

  @override
  void didUpdateWidget(IlchonPinPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.errorEpoch > oldWidget.errorEpoch) {
      _errorFlash.forward(from: 0);
      if (MediaQuery.maybeDisableAnimationsOf(context) != true) {
        _shakeKey.currentState?.shake();
      }
    }
  }

  @override
  void dispose() {
    _errorFlash.dispose();
    super.dispose();
  }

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
    final busyLabel = widget.busy ? widget.busyLabel : null;
    final statusText = busyLabel ?? errorText;
    final hasStatus = statusText != null && statusText.isNotEmpty;
    final filled = widget.filledCount ?? widget.pin.length;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final headerExtra = widget.headerExtra;
    final footer = widget.footer;

    final statusSlot = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: IlchonSpace.space20),
      child: hasStatus
          ? Semantics(
              container: true,
              liveRegion: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busyLabel != null) ...[
                    const IlchonSpinner(size: IlchonSpace.space16),
                    const SizedBox(width: IlchonSpace.space8),
                  ],
                  Flexible(
                    child: Text(
                      statusText,
                      textAlign: TextAlign.center,
                      style: theme.text.body3.copyWith(color: busyLabel == null ? colors.dangerText : colors.textDim),
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );

    final header = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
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
        CoconutShakeAnimation(
          key: _shakeKey,
          duration: IlchonMotion.durationShake.inMilliseconds,
          shakeOffset: -IlchonSpace.space8,
          shakeAmount: 3,
          child: AnimatedBuilder(
            animation: _errorFlash,
            builder: (context, _) => _PinBoxes(length: widget.length, filled: filled, error: _errorFlash.isAnimating),
          ),
        ),
        const SizedBox(height: IlchonSpace.space12),
        statusSlot,
        if (headerExtra != null) ...[const SizedBox(height: IlchonSpace.space8), Center(child: headerExtra)],
      ],
    );

    final keypad = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: IlchonSize.form),
        child: RepaintBoundary(
          child: IgnorePointer(
            ignoring: widget.busy,
            child: AnimatedOpacity(
              opacity: widget.busy ? 0.4 : 1,
              duration: reduceMotion ? Duration.zero : IlchonMotion.durationBase,
              child: _Keypad(
                digits: widget.digits ?? _defaultDigits,
                enabled: widget.enabled,
                interactive: _interactive,
                canDelete: widget.enabled && filled > 0,
                onDigit: widget.onDigit,
                onDelete: widget.onDelete,
                onClear: widget.onClear,
                deleteLabel: widget.deleteLabel,
                clearLabel: widget.clearLabel,
              ),
            ),
          ),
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
          // Budget for wrapped headings, instructions and errors without an intrinsic layout pass.
          final scaler = MediaQuery.textScalerOf(context);
          final textHeight =
              theme.typography.lineBody *
              (2 * scaler.scale(IlchonTypeSize.typeSize21) +
                  (subtitle == null ? 0 : 4 * scaler.scale(IlchonTypeSize.typeSize14)) +
                  2 * scaler.scale(IlchonTypeSize.typeSize12));
          final minHeight =
              4 * (IlchonSize.keypadRow + 2 * IlchonSpace.space2) +
              IlchonSize.pinBox +
              2 * IlchonSpace.space24 +
              IlchonSpace.space12 +
              textHeight +
              (subtitle == null ? 0 : IlchonSpace.space8) +
              (headerExtra == null ? 0 : IlchonSpace.space40) +
              (footer == null ? 0 : IlchonSize.touch + IlchonSpace.space24);
          final content = Column(
            mainAxisSize: constraints.hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: IlchonSpace.space24),
                child: header,
              ),
              bottom,
            ],
          );
          if (constraints.maxHeight >= minHeight) return content;
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: content,
            ),
          );
        },
      ),
    );
  }
}

final class _PinBoxes extends StatelessWidget {
  const _PinBoxes({required this.length, required this.filled, required this.error});

  final int length;
  final int filled;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    return Semantics(
      container: true,
      value: '$filled / $length',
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
                    color: error
                        ? colors.danger
                        : index == filled
                        ? colors.borderStrong
                        : Colors.transparent,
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
    required this.enabled,
    required this.interactive,
    required this.canDelete,
    required this.onDigit,
    required this.onDelete,
    required this.onClear,
    required this.deleteLabel,
    required this.clearLabel,
  });

  final List<String> digits;
  final bool enabled;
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
        style: theme.text.heading3Numeric.copyWith(color: enabled ? colors.text : colors.disabledText),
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
              style: theme.text.body3.copyWith(color: enabled ? colors.textDim : colors.disabledText),
            ),
          );

    final deleteKey = _KeyButton(
      label: deleteLabel,
      enabled: interactive && canDelete,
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
  int? _pressedPointer;

  void _release(PointerEvent event) {
    if (_pressedPointer == event.pointer) setState(() => _pressedPointer = null);
  }

  @override
  void didUpdateWidget(_KeyButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _pressedPointer = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final onPressed = widget.enabled ? widget.onTap : null;
    final pressed = _pressedPointer != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = pressed || reduceMotion ? Duration.zero : IlchonMotion.durationPress;
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical) != null;
    final key = AnimatedScale(
      scale: pressed && !reduceMotion ? 0.97 : 1,
      duration: duration,
      curve: IlchonMotion.easingOut,
      child: Padding(
        padding: const EdgeInsets.all(IlchonSpace.space2),
        child: AnimatedContainer(
          duration: duration,
          curve: IlchonMotion.easingOut,
          constraints: const BoxConstraints(minHeight: IlchonSize.keypadRow),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: pressed ? colors.surfaceMuted : Colors.transparent,
            borderRadius: BorderRadius.circular(IlchonRadius.pinBox),
          ),
          child: widget.child,
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (onPressed == null || event.buttons != kPrimaryButton || _pressedPointer != null) return;
            setState(() => _pressedPointer = event.pointer);
            // Only scrollable layouts need to wait for a tap to rule out a drag.
            if (!scrollable) onPressed();
          },
          onPointerUp: _release,
          onPointerCancel: _release,
          child: scrollable ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: onPressed, child: key) : key,
        ),
      ),
    );
  }
}
