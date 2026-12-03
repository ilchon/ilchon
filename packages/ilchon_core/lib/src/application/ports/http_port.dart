import 'dart:typed_data';

/// HTTP 조회를 수행하는 경계.
abstract interface class HttpPort {
  /// 전체 요청에 제한 시간을 적용하고 JSON을 요청한다.
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  });
}

/// HTTP 조회의 상태, 본문, 중단 사유를 담는다.
final class HttpResult {
  /// 조회 결과의 다섯 필드를 기록한다.
  const HttpResult({
    required this.status,
    required this.body,
    required this.redirectRefused,
    required this.tooLarge,
    required this.timedOut,
  });

  /// 응답 헤더의 상태 코드. 헤더를 받기 전에는 null이다.
  final int? status;

  /// 응답을 모두 받았고 아래 표식이 모두 거짓일 때의 본문.
  final Uint8List? body;

  /// 리디렉션을 따라가지 않고 중단했는지 나타낸다.
  final bool redirectRefused;

  /// 본문 크기 상한을 넘었는지 나타낸다.
  final bool tooLarge;

  /// 응답 본문까지의 전체 제한 시간을 넘었는지 나타낸다.
  final bool timedOut;
}
