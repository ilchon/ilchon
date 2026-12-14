// Ported from noncelab/coconut_wallet (MIT License, Copyright 2024 Nonce Lab, Inc.).
library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';

/// Slides a bottom action bar in and out smoothly when [isVisible] changes.
class CoconutBottomActionBarSlide extends StatelessWidget {
  const CoconutBottomActionBarSlide({
    super.key,
    required this.isVisible,
    required this.child,
    this.duration = const Duration(milliseconds: 500),
    this.curve = Curves.easeOutCubic,
  });

  final bool isVisible;
  final Widget child;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    return Positioned.fill(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: IgnorePointer(
          ignoring: !isVisible,
          child: AnimatedSlide(
            duration: reduceMotion ? Duration.zero : duration,
            curve: curve,
            offset: isVisible ? Offset.zero : const Offset(0, 1),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Bottom container with an upward fade gradient above [child].
class CoconutBottomActionBar extends StatelessWidget {
  const CoconutBottomActionBar({
    super.key,
    required this.child,
    this.padding,
    this.backgroundColor,
    this.topFadeHeight = _gradientExtensionAboveChild,
  });

  static const double _gradientExtensionAboveChild = 48;

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final double topFadeHeight;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final resolvedBackground = backgroundColor ?? colors.sheet;
    return Container(
      padding: padding ?? EdgeInsets.only(left: 16.0, right: 16.0, bottom: MediaQuery.paddingOf(context).bottom + 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [resolvedBackground.withValues(alpha: 0.0), resolvedBackground],
          stops: const [0.0, 0.6],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: topFadeHeight),
        child: child,
      ),
    );
  }
}
