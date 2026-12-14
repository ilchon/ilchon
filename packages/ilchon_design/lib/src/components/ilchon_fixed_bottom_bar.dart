library;

import 'package:material_ui/material_ui.dart';

import '../coconut/coconut_bottom_action_bar.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// A safe-area footer for a primary action and an optional widget above it.
final class IlchonFixedBottomBar extends StatelessWidget {
  const IlchonFixedBottomBar({
    super.key,
    required this.child,
    this.subWidget,
    this.backgroundColor,
    this.showGradient = true,
    this.padding,
    this.isVisibleAboveKeyboard = false,
    this.isVisible = true,
  });

  final Widget child;
  final Widget? subWidget;
  final Color? backgroundColor;
  final bool showGradient;
  final EdgeInsetsGeometry? padding;
  final bool isVisibleAboveKeyboard;
  final bool isVisible;

  static const double _zero = 0;
  static const double _hiddenDy = 1;

  @override
  Widget build(BuildContext context) {
    final background = backgroundColor ?? IlchonTheme.of(context).colors.bg;
    final keyboardInset = isVisibleAboveKeyboard ? MediaQuery.viewInsetsOf(context).bottom : _zero;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final content = SafeArea(
      top: false,
      bottom: keyboardInset <= _zero,
      child: Padding(
        padding: padding ?? const EdgeInsets.symmetric(horizontal: IlchonSpace.page, vertical: IlchonSpace.space16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (subWidget case final subWidget?) ...[subWidget, const SizedBox(height: IlchonSpace.space12)],
            child,
          ],
        ),
      ),
    );
    final bar = showGradient
        ? CoconutBottomActionBar(
            backgroundColor: background,
            topFadeHeight: _zero,
            padding: EdgeInsets.only(bottom: keyboardInset),
            child: content,
          )
        : ColoredBox(
            color: background,
            child: Padding(
              padding: EdgeInsets.only(bottom: keyboardInset),
              child: content,
            ),
          );
    return ExcludeFocus(
      excluding: !isVisible,
      child: ExcludeSemantics(
        excluding: !isVisible,
        child: IgnorePointer(
          ignoring: !isVisible,
          child: AnimatedSlide(
            duration: reduceMotion ? Duration.zero : IlchonMotion.durationBase,
            curve: IlchonMotion.easingOut,
            offset: isVisible ? Offset.zero : const Offset(_zero, _hiddenDy),
            child: bar,
          ),
        ),
      ),
    );
  }
}
