import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:web/web.dart' as web;

/// 브라우저 Fetch API로 HTTP 조회를 수행한다.
final class HttpWeb implements HttpPort {
  /// 브라우저 Fetch 어댑터를 만든다.
  const HttpWeb();

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) async {
    final controller = web.AbortController();
    int? status;
    web.ReadableStreamDefaultReader? activeReader;

    Future<HttpResult> fetch() async {
      final headers = web.Headers()..set('Accept', 'application/json');
      final response = await web.window
          .fetch(
            url.toString().toJS,
            web.RequestInit(
              headers: headers,
              credentials: omitCredentials ? 'omit' : 'same-origin',
              redirect: refuseRedirect ? 'manual' : 'follow',
              signal: controller.signal,
            ),
          )
          .toDart;

      // Fetch는 수동 리디렉션 응답의 상태 코드와 헤더를 숨긴다.
      if (response.type == 'opaqueredirect') {
        return _result(redirectRefused: true);
      }
      status = response.status;
      final body = response.body;
      if (body == null) {
        return _result(status: status, body: Uint8List(0));
      }

      final reader = web.ReadableStreamDefaultReader(body);
      activeReader = reader;
      final bytes = BytesBuilder(copy: false);
      try {
        while (true) {
          final chunk = await reader.read().toDart;
          if (chunk.done) break;
          final raw = chunk.value;
          if (raw == null || !raw.isA<JSUint8Array>()) {
            controller.abort();
            return _result(status: status);
          }
          final data = (raw as JSUint8Array).toDart;
          if (maxBytes != null && bytes.length + data.length > maxBytes) {
            controller.abort();
            return _result(status: status, tooLarge: true);
          }
          bytes.add(data);
        }
        return _result(status: status, body: bytes.takeBytes());
      } finally {
        activeReader = null;
        reader.releaseLock();
      }
    }

    try {
      return await fetch().timeout(
        timeout,
        onTimeout: () {
          final reader = activeReader;
          if (reader != null) {
            unawaited(reader.cancel().toDart.then((_) {}, onError: (Object _, StackTrace _) {}));
          }
          controller.abort();
          return _result(status: status, timedOut: true);
        },
      );
    } catch (_) {
      return _result(status: status);
    }
  }

  HttpResult _result({
    int? status,
    Uint8List? body,
    bool redirectRefused = false,
    bool tooLarge = false,
    bool timedOut = false,
  }) =>
      HttpResult(status: status, body: body, redirectRefused: redirectRefused, tooLarge: tooLarge, timedOut: timedOut);
}
