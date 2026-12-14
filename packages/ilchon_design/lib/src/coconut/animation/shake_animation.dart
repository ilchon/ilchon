// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// A reusable widget that applies a shaking animation to its child.
///
/// Useful for indicating invalid input or disabled interaction feedback.
class CoconutShakeAnimation extends StatefulWidget {
  const CoconutShakeAnimation({
    super.key,
    required this.child,
    this.duration = 500,
    this.shakeOffset = 3,
    this.shakeAmount = 3,
    this.direction = Axis.horizontal,
    this.curve = Curves.linear,
    this.onCompleted,
    this.autoStart = false,
    this.delay = Duration.zero,
  });

  final Widget child;
  final int duration;
  final double shakeOffset;
  final double shakeAmount;
  final Axis direction;
  final Curve curve;
  final VoidCallback? onCompleted;
  final bool autoStart;
  final Duration delay;

  @override
  CoconutShakeAnimationState createState() => CoconutShakeAnimationState();
}

class CoconutShakeAnimationState extends State<CoconutShakeAnimation> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _offsetAnimation;
  Timer? _delayTimer;
  int _startToken = 0;
  bool _didStart = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: Duration(milliseconds: widget.duration),
      vsync: this,
    );
    _bindSequence();

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onCompleted?.call();
      }
    });
  }

  void _bindSequence() {
    final items = <TweenSequenceItem<double>>[];
    final offset = widget.shakeOffset;

    items.add(TweenSequenceItem(tween: Tween(begin: 0.0, end: -offset), weight: 1));
    for (int i = 0; i < widget.shakeAmount; i++) {
      items.add(
        TweenSequenceItem(
          tween: Tween(begin: -offset, end: offset),
          weight: 2,
        ),
      );
      items.add(
        TweenSequenceItem(
          tween: Tween(begin: offset, end: -offset),
          weight: 2,
        ),
      );
    }
    items.add(TweenSequenceItem(tween: Tween(begin: -offset, end: 0.0), weight: 1));

    _offsetAnimation = TweenSequence<double>(items).animate(CurvedAnimation(parent: _controller, curve: widget.curve));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduceMotion != _reduceMotion) {
      _reduceMotion = reduceMotion;
      if (_reduceMotion) {
        _delayTimer?.cancel();
        _delayTimer = null;
        final wasAnimating = _controller.isAnimating;
        _controller.reset();
        if (wasAnimating && widget.onCompleted != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onCompleted?.call();
          });
        }
      }
    }
    if (!_didStart && widget.autoStart) {
      _didStart = true;
      if (!_reduceMotion) {
        _startWithDelay();
      }
    }
  }

  @override
  void didUpdateWidget(covariant CoconutShakeAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = Duration(milliseconds: widget.duration);
    }
    if (oldWidget.shakeOffset != widget.shakeOffset ||
        oldWidget.shakeAmount != widget.shakeAmount ||
        oldWidget.curve != widget.curve) {
      _bindSequence();
    }
    if ((oldWidget.autoStart != widget.autoStart || oldWidget.delay != widget.delay) && widget.autoStart) {
      _didStart = true;
      if (!_reduceMotion) {
        _startWithDelay();
      }
    }
  }

  void shake() {
    _delayTimer?.cancel();
    _delayTimer = null;
    if (_reduceMotion) {
      widget.onCompleted?.call();
      return;
    }
    unawaited(_controller.forward(from: 0.0));
  }

  void _startWithDelay() {
    _delayTimer?.cancel();
    _delayTimer = null;
    final token = ++_startToken;
    if (widget.delay <= Duration.zero) {
      shake();
      return;
    }

    _delayTimer = Timer(widget.delay, () {
      _delayTimer = null;
      if (!mounted || token != _startToken || _reduceMotion) return;
      shake();
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _delayTimer = null;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _offsetAnimation,
      child: widget.child,
      builder: (context, child) {
        final value = _reduceMotion ? 0.0 : _offsetAnimation.value;
        return Transform.translate(
          offset: widget.direction == Axis.horizontal ? Offset(value, 0) : Offset(0, value),
          child: child,
        );
      },
    );
  }
}
