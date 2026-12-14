// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

class CoconutTransitionAnimation extends StatefulWidget {
  const CoconutTransitionAnimation({
    super.key,
    required this.child,
    required this.beginOffset,
    required this.endOffset,
    required this.beginOpacity,
    required this.endOpacity,
    required this.beginScale,
    required this.endScale,
    required this.curve,
    required this.duration,
    this.delay = Duration.zero,
    this.alignment = Alignment.center,
    this.autoStart = true,
    this.onCompleted,
  });

  final Widget child;
  final Offset beginOffset;
  final Offset endOffset;
  final double beginOpacity;
  final double endOpacity;
  final double beginScale;
  final double endScale;
  final Curve curve;
  final Duration duration;
  final Duration delay;
  final Alignment alignment;
  final bool autoStart;
  final VoidCallback? onCompleted;

  @override
  State<CoconutTransitionAnimation> createState() => _CoconutTransitionAnimationState();
}

class _CoconutTransitionAnimationState extends State<CoconutTransitionAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;
  late Animation<Offset> _offsetAnimation;
  late Animation<double> _opacityAnimation;
  late Animation<double> _scaleAnimation;
  Timer? _delayTimer;
  int _startToken = 0;
  bool _didStart = false;
  bool _reduceMotion = false;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _bindTweens();

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_completedNotified) {
        _completedNotified = true;
        widget.onCompleted?.call();
      }
    });
  }

  void _bindTweens() {
    _animation = CurvedAnimation(parent: _controller, curve: widget.curve);
    _offsetAnimation = Tween<Offset>(begin: widget.beginOffset, end: widget.endOffset).animate(_animation);
    _opacityAnimation = Tween<double>(begin: widget.beginOpacity, end: widget.endOpacity).animate(_animation);
    _scaleAnimation = Tween<double>(begin: widget.beginScale, end: widget.endScale).animate(_animation);
  }

  void _notifyReducedMotionCompletion() {
    if (_completedNotified || widget.onCompleted == null) return;
    _completedNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onCompleted?.call();
    });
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
        _controller.stop();
        if (widget.autoStart) {
          _notifyReducedMotionCompletion();
          _controller.value = 1.0;
        }
      } else if (widget.autoStart) {
        if (_completedNotified) {
          _controller.value = 1.0;
        } else if (!_controller.isAnimating && !_controller.isCompleted) {
          _didStart = true;
          _startAnimationWithDelay();
        }
      }
    }
    if (!_didStart && widget.autoStart) {
      _didStart = true;
      if (_reduceMotion) {
        _notifyReducedMotionCompletion();
        _controller.value = 1.0;
      } else {
        _startAnimationWithDelay();
      }
    }
  }

  @override
  void didUpdateWidget(covariant CoconutTransitionAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.curve != widget.curve ||
        oldWidget.beginOffset != widget.beginOffset ||
        oldWidget.endOffset != widget.endOffset ||
        oldWidget.beginOpacity != widget.beginOpacity ||
        oldWidget.endOpacity != widget.endOpacity ||
        oldWidget.beginScale != widget.beginScale ||
        oldWidget.endScale != widget.endScale) {
      _bindTweens();
    }
    if ((oldWidget.autoStart != widget.autoStart || oldWidget.delay != widget.delay) && widget.autoStart) {
      _didStart = true;
      _completedNotified = false;
      _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
      if (_reduceMotion) {
        _delayTimer?.cancel();
        _delayTimer = null;
        _controller.stop();
        _notifyReducedMotionCompletion();
        _controller.value = 1.0;
      } else {
        _startAnimationWithDelay();
      }
    }
  }

  void _startAnimationWithDelay() {
    _delayTimer?.cancel();
    _delayTimer = null;
    final token = ++_startToken;

    if (widget.delay <= Duration.zero) {
      unawaited(_controller.forward(from: 0));
      return;
    }

    _delayTimer = Timer(widget.delay, () {
      _delayTimer = null;
      if (!mounted || token != _startToken || _reduceMotion) return;
      unawaited(_controller.forward(from: 0));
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
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final opacity =
            (_reduceMotion ? (widget.autoStart ? widget.endOpacity : widget.beginOpacity) : _opacityAnimation.value)
                .clamp(0.0, 1.0);
        final offset = _reduceMotion
            ? (widget.autoStart ? widget.endOffset : widget.beginOffset)
            : _offsetAnimation.value;
        final scale = _reduceMotion ? (widget.autoStart ? widget.endScale : widget.beginScale) : _scaleAnimation.value;
        return Opacity(
          opacity: opacity,
          alwaysIncludeSemantics: widget.autoStart && widget.endOpacity > 0,
          child: Transform.translate(
            offset: offset,
            child: Transform.scale(alignment: widget.alignment, scale: scale, child: child),
          ),
        );
      },
    );
  }
}
