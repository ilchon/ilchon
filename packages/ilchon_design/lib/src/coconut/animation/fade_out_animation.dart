// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'package:material_ui/material_ui.dart';

import 'transition_animation.dart';

class CoconutFadeOutAnimation extends StatelessWidget {
  const CoconutFadeOutAnimation({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 220),
    this.delay = Duration.zero,
    this.curve = Curves.easeIn,
    this.autoStart = true,
    this.onCompleted,
  });

  final Widget child;
  final Duration duration;
  final Duration delay;
  final Curve curve;
  final bool autoStart;
  final VoidCallback? onCompleted;

  @override
  Widget build(BuildContext context) {
    return CoconutTransitionAnimation(
      duration: duration,
      delay: delay,
      beginOffset: Offset.zero,
      endOffset: Offset.zero,
      beginOpacity: 1,
      endOpacity: 0,
      beginScale: 1,
      endScale: 1,
      curve: curve,
      autoStart: autoStart,
      onCompleted: onCompleted,
      child: child,
    );
  }
}
