// Ported from noncelab/coconut_design_system (MIT License, Copyright 2025 Nonce Lab).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Defines the optional slide direction used during the character fade-in animation.
enum CoconutCharacterFadeSlideDirection { none, slideUp, slideDown }

/// A text animation widget that fades in each character sequentially
/// while keeping the final text layout fixed from the start.
class CoconutCharacterFadeInAnimation extends StatefulWidget {
  const CoconutCharacterFadeInAnimation({
    super.key,
    required this.text,
    this.textStyle,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.duration = const Duration(milliseconds: 1200),
    this.delay = Duration.zero,
    this.curve = Curves.easeOut,
    this.autoStart = true,
    this.fadePortion = 0.45,
    this.slideDirection = CoconutCharacterFadeSlideDirection.none,
    this.slideOffset = 8,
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
  final double fadePortion;
  final CoconutCharacterFadeSlideDirection slideDirection;
  final double slideOffset;
  final VoidCallback? onCompleted;

  @override
  State<CoconutCharacterFadeInAnimation> createState() => _CoconutCharacterFadeInAnimationState();
}

class _CoconutCharacterFadeInAnimationState extends State<CoconutCharacterFadeInAnimation>
    with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(covariant CoconutCharacterFadeInAnimation oldWidget) {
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

  /// Restarts the character fade-in animation from the beginning.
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
      final child = Text(
        widget.text,
        style: widget.textStyle,
        textAlign: widget.textAlign,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
      return widget.autoStart ? child : Opacity(opacity: 0, child: child);
    }

    final characters = widget.text.characters.toList(growable: false);
    final baseStyle = widget.textStyle ?? DefaultTextStyle.of(context).style;
    final baseColor = baseStyle.color ?? DefaultTextStyle.of(context).style.color;

    return AnimatedBuilder(
      animation: _progressAnimation,
      builder: (context, child) {
        final spans = <InlineSpan>[];
        final total = characters.length;

        for (int index = 0; index < total; index++) {
          final opacity = _resolveCharacterOpacity(index: index, totalCount: total, progress: _progressAnimation.value);
          final dy = _resolveCharacterDy(index: index, totalCount: total, progress: _progressAnimation.value);

          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Opacity(
                  opacity: opacity,
                  child: Text(characters[index], style: baseStyle.copyWith(color: baseColor)),
                ),
              ),
            ),
          );
        }

        return Text.rich(
          TextSpan(style: baseStyle, children: spans),
          textAlign: widget.textAlign,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
        );
      },
    );
  }

  double _resolveCharacterOpacity({required int index, required int totalCount, required double progress}) {
    if (totalCount <= 0) return 1;

    final step = 1 / totalCount;
    final start = index * step;
    final end = (start + (step * widget.fadePortion)).clamp(start + 0.0001, 1.0);

    if (progress <= start) return 0;
    if (progress >= end) return 1;

    return ((progress - start) / (end - start)).clamp(0.0, 1.0);
  }

  double _resolveCharacterDy({required int index, required int totalCount, required double progress}) {
    if (widget.slideDirection == CoconutCharacterFadeSlideDirection.none || totalCount <= 0) {
      return 0;
    }

    final step = 1 / totalCount;
    final start = index * step;
    final end = (start + (step * widget.fadePortion)).clamp(start + 0.0001, 1.0);

    if (progress <= start) {
      return _initialSlideOffset;
    }

    if (progress >= end) {
      return 0;
    }

    final t = ((progress - start) / (end - start)).clamp(0.0, 1.0);
    return _initialSlideOffset * (1 - t);
  }

  double get _initialSlideOffset {
    return switch (widget.slideDirection) {
      CoconutCharacterFadeSlideDirection.none => 0,
      CoconutCharacterFadeSlideDirection.slideUp => widget.slideOffset,
      CoconutCharacterFadeSlideDirection.slideDown => -widget.slideOffset,
    };
  }
}
