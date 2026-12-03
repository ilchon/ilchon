/// 작업의 성공 또는 실패 결과.
sealed class Result<T, E> {
  const Result();
}

/// 성공 결과.
final class Ok<T, E> extends Result<T, E> {
  /// 성공값을 기록한다.
  const Ok(this.value);

  /// 성공값.
  final T value;

  @override
  bool operator ==(Object other) => other is Ok<T, E> && other.runtimeType == runtimeType && other.value == value;

  @override
  int get hashCode => Object.hash(runtimeType, value);
}

/// 실패 결과.
final class Err<T, E> extends Result<T, E> {
  /// 실패 정보를 기록한다.
  const Err(this.error);

  /// 실패 정보.
  final E error;

  @override
  bool operator ==(Object other) => other is Err<T, E> && other.runtimeType == runtimeType && other.error == error;

  @override
  int get hashCode => Object.hash(runtimeType, error);
}
