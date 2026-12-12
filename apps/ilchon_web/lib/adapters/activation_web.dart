import 'dart:async';
import 'dart:js_interop';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:web/web.dart' as web;

/// 사용자가 마지막으로 쓴 입력의 시각을 기록한다. 브라우저는 이 직후에만 기록 항목 추가를 허용한다.
final class WebActivationClock implements ActivationClock {
  WebActivationClock(this._clock) {
    final handler = Zone.current.bindUnaryCallbackGuarded((web.Event _) => _last = _clock.now()).toJS;
    final options = web.AddEventListenerOptions(capture: true, passive: true);
    for (final type in _activationEvents) {
      web.window.addEventListener(type, handler, options);
    }
  }

  static const _activationEvents = ['pointerdown', 'pointerup', 'keydown', 'touchend', 'click'];

  final Clock _clock;
  Instant? _last;

  @override
  Instant? get lastActivation => _last;
}
