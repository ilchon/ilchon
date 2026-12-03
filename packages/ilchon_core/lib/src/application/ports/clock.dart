import '../../domain/shared/instant.dart';

/// An injected source of time and one-shot callbacks.
abstract interface class Clock {
  /// 현재 시각을 유닉스 밀리초 단위로 반환한다.
  Instant now();

  /// 지연 뒤 콜백을 한 번 실행하도록 예약한다.
  Cancelable after(Duration delay, void Function() callback);
}

/// A scheduled callback that can be canceled before it runs.
abstract interface class Cancelable {
  /// 예약된 콜백의 실행을 취소한다.
  void cancel();
}
