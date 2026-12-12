@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/connect/qr_camera_web.dart';
import 'package:web/web.dart' as web;

JSObject _ok(JSAny? value) => JSObject()
  ..setProperty('ok'.toJS, true.toJS)
  ..setProperty('value'.toJS, value);

void main() {
  test('a rejected camera request cannot start a fallback after the session stops', () async {
    final video = web.HTMLVideoElement()..id = 'connect-qr-video';
    web.document.body!.append(video);
    addTearDown(() => video.remove());

    final devices = web.window.navigator.mediaDevices;
    final method = 'getUserMedia'.toJS;
    final original = devices.getProperty<JSAny?>(method);
    addTearDown(() => devices.setProperty(method, original));
    var pending = Completer<web.MediaStream>();
    var requests = 0;
    JSPromise<JSAny?> getUserMedia(JSAny? _) {
      requests++;
      if (!pending.isCompleted) return pending.future.toJS;
      return JSPromise.reject(web.DOMException('Camera unavailable', 'NotReadableError'));
    }

    devices.setProperty(method, getUserMedia.toJS);

    var decoderStarts = 0;
    final api = JSObject()
      ..setProperty('subscribe'.toJS, ((JSString _, JSFunction _) => _ok((() {}).toJS)).toJS)
      ..setProperty(
        'qrStart'.toJS,
        ((JSString _) {
          decoderStarts++;
          return _ok(null);
        }).toJS,
      )
      ..setProperty('qrStop'.toJS, (() => _ok(null)).toJS);
    final camera = WebQrCamera(CoreJsBindings.fromApi(api));
    addTearDown(camera.stop);

    final started = camera.start((_) {});
    expect(requests, 1);
    camera.stop();
    pending.completeError(web.DOMException('Rear camera unavailable', 'OverconstrainedError'));

    expect(await started, QrCameraStart.dismissed);
    expect(requests, 1);

    pending = Completer<web.MediaStream>();
    final restarted = camera.start((_) {});
    expect(requests, 2);
    pending.completeError(web.DOMException('Rear camera unavailable', 'OverconstrainedError'));
    expect(await restarted, QrCameraStart.unavailable);
    expect(requests, 3);
    expect(decoderStarts, 0);
  });
}
