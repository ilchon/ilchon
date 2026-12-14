// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// A text animation widget that reveals characters one by one.
class CoconutTypewriterAnimation extends StatefulWidget {
  const CoconutTypewriterAnimation({
    super.key,
    required this.text,
    this.textStyle,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.duration = const Duration(milliseconds: 800),
    this.delay = Duration.zero,
    this.curve = Curves.linear,
    this.autoStart = true,
    this.onCompleted,
  });

  final String text;
  final TextStyle? textStyle;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final Duration duration;
  final Duration delay;
  final Curve curve;
  final bool autoStart;
  final VoidCallback? onCompleted;

  @override
  State<CoconutTypewriterAnimation> createState() => _CoconutTypewriterAnimationState();
}

class _CoconutTypewriterAnimationState extends State<CoconutTypewriterAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _progressAnimation;
  Timer? _delayTimer;
  int _startToken = 0;
  bool _didStart = false;
  bool _reduceMotion = false;
  bool _completedNotified = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _progressAnimation = CurvedAnimation(parent: _controller, curve: widget.curve);

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_completedNotified) {
        _completedNotified = true;
        widget.onCompleted?.call();
      }
    });
  }

  void _notifyReducedMotionCompletion() {
    if (_completedNotified || widget.onCompleted == null) return;
    _completedNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_reduceMotion) return;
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
        }
      } else if (widget.autoStart && !_controller.isAnimating && !_controller.isCompleted) {
        _didStart = true;
        _completedNotified = false;
        _startWithDelay();
      }
    }
    if (!_didStart && widget.autoStart) {
      _didStart = true;
      if (_reduceMotion) {
        _notifyReducedMotionCompletion();
      } else {
        _startWithDelay();
      }
    }
  }

  @override
  void didUpdateWidget(covariant CoconutTypewriterAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }

    if (oldWidget.curve != widget.curve) {
      _progressAnimation = CurvedAnimation(parent: _controller, curve: widget.curve);
    }

    if (oldWidget.text != widget.text && widget.autoStart) {
      _didStart = true;
      _completedNotified = false;
      _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
      if (_reduceMotion) {
        _notifyReducedMotionCompletion();
      } else {
        _startWithDelay();
      }
    }
  }

  /// Restarts the typewriter animation from the beginning.
  void start() {
    _delayTimer?.cancel();
    _delayTimer = null;
    if (_reduceMotion) {
      _notifyReducedMotionCompletion();
      return;
    }
    unawaited(_controller.forward(from: 0));
  }

  void _startWithDelay() {
    _delayTimer?.cancel();
    _delayTimer = null;
    final token = ++_startToken;
    if (widget.delay <= Duration.zero) {
      start();
      return;
    }

    _delayTimer = Timer(widget.delay, () {
      _delayTimer = null;
      if (!mounted || token != _startToken || _reduceMotion) return;
      start();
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
    if (_reduceMotion) {
      return Text(
        widget.autoStart ? widget.text : '',
        style: widget.textStyle,
        textAlign: widget.textAlign,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
    }

    return AnimatedBuilder(
      animation: _progressAnimation,
      builder: (context, child) {
        final visibleLength = (widget.text.characters.length * _progressAnimation.value).round();
        final visibleText = widget.text.characters.take(visibleLength).toString();

        return Text(
          visibleText,
          style: widget.textStyle,
          textAlign: widget.textAlign,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
        );
      },
    );
  }
}
