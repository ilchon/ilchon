library;

import 'package:material_ui/material_ui.dart';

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
  });

  final Widget child;
  final Widget? subWidget;
  final Color? backgroundColor;
  final bool showGradient;
  final EdgeInsetsGeometry? padding;
  final bool isVisibleAboveKeyboard;

  static const double _zero = 0;

  @override
  Widget build(BuildContext context) {
    final background = backgroundColor ?? IlchonTheme.of(context).colors.bg;
    final keyboardInset = isVisibleAboveKeyboard ? MediaQuery.viewInsetsOf(context).bottom : _zero;
    return DecoratedBox(
      decoration: showGradient
          ? BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.45, 1.0],
                colors: [background.withValues(alpha: 0), background.withValues(alpha: 0.92), background],
              ),
            )
          : BoxDecoration(color: background),
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: SafeArea(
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
        ),
      ),
    );
  }
}
