import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:web/web.dart' as web;

import '../adapters/core_js/core_js_bindings.dart';

final class WebQrCamera implements QrCamera {
  WebQrCamera(this._bindings);

  static const _videoId = 'connect-qr-video';
  final CoreJsBindings _bindings;
  _CameraSession? _session;

  @override
  Widget preview(VoidCallback onReady) => _VideoPreview(id: _videoId, onReady: onReady);

  @override
  Future<QrCameraStart> start(ValueChanged<String> onScan) async {
    if (!web.window.isSecureContext) return QrCameraStart.insecure;
    stop();
    final video = web.document.getElementById(_videoId);
    if (!video.isA<web.HTMLVideoElement>()) return QrCameraStart.unavailable;
    final session = _CameraSession(video as web.HTMLVideoElement);
    _session = session;
    final result = await _startSession(session, onScan);
    if (_session != session) return QrCameraStart.dismissed;
    if (result != QrCameraStart.scanning) stop();
    return result;
  }

  bool _isActive(_CameraSession session) => _session == session && !web.document.hidden;

  Future<QrCameraStart> _startSession(_CameraSession session, ValueChanged<String> onScan) async {
    final web.MediaStream? stream;
    try {
      stream = await _acquireStream(session);
    } catch (error) {
      if (!_isActive(session)) return QrCameraStart.dismissed;
      return switch (_mediaErrorName(error)) {
        'NotAllowedError' || 'SecurityError' => await _permissionFailure(),
        _ => QrCameraStart.unavailable,
      };
    }
    if (stream == null) return QrCameraStart.dismissed;
    if (!_isActive(session)) {
      _stopTracks(stream);
      return QrCameraStart.dismissed;
    }
    session.stream = stream;
    final settings = stream.getVideoTracks().toDart.firstOrNull?.getSettings();
    if (settings?.getProperty<JSString?>('facingMode'.toJS)?.toDart == 'user') {
      session.video.style.transform = 'scaleX(-1)';
    }
    // Giving the decoder an open stream keeps camera acquisition and its fallback in this session.
    session.video.srcObject = stream;
    final subscription = _bindings.subscribeQr((text) {
      if (_isActive(session)) onScan(text);
    });
    if (subscription is! CoreJsOk<VoidCallback>) return QrCameraStart.unavailable;
    session.unsubscribe = subscription.value;
    return switch (await _bindings.qrStart(_videoId)) {
      CoreJsOk() => QrCameraStart.scanning,
      CoreJsFailure(code: CoreJsErrorCode.cameraDenied) => QrCameraStart.denied,
      CoreJsFailure(code: CoreJsErrorCode.cameraCancelled) => QrCameraStart.dismissed,
      CoreJsFailure() => QrCameraStart.unavailable,
    };
  }

  Future<web.MediaStream?> _acquireStream(_CameraSession session) async {
    if (!_isActive(session)) return null;
    final devices = web.window.navigator.mediaDevices;
    final width = web.ConstrainULongRange(ideal: 1024);
    final preferred = web.MediaTrackConstraints(
      width: width,
      facingMode: web.ConstrainDOMStringParameters(exact: 'environment'.toJS),
    );
    try {
      return await devices.getUserMedia(web.MediaStreamConstraints(video: preferred)).toDart;
    } catch (error) {
      if (!_isActive(session)) return null;
      final name = _mediaErrorName(error);
      if (name != 'OverconstrainedError' && name != 'NotFoundError') rethrow;
      final fallback = web.MediaTrackConstraints(width: width);
      return devices.getUserMedia(web.MediaStreamConstraints(video: fallback)).toDart;
    }
  }

  Future<QrCameraStart> _permissionFailure() async {
    try {
      final descriptor = JSObject()..setProperty('name'.toJS, 'camera'.toJS);
      final permission = await web.window.navigator.permissions.query(descriptor).toDart;
      return switch (permission.state) {
        'denied' => QrCameraStart.denied,
        'prompt' => QrCameraStart.dismissed,
        _ => QrCameraStart.unavailable,
      };
    } catch (_) {
      return QrCameraStart.unavailable;
    }
  }

  static String? _mediaErrorName(Object error) {
    if (!error.isA<JSObject>()) return null;
    final name = (error as JSObject).getProperty<JSAny?>('name'.toJS);
    return name.isA<JSString>() ? (name as JSString).toDart : null;
  }

  static void _stopTracks(web.MediaStream stream) {
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  @override
  void stop() {
    final session = _session;
    if (session == null) return;
    _session = null;
    if (session.unsubscribe case final unsubscribe?) {
      unsubscribe();
      unawaited(_bindings.qrStop());
    }
    if (session.stream case final stream?) {
      session.video.srcObject = null;
      _stopTracks(stream);
    }
  }
}

final class _CameraSession {
  _CameraSession(this.video);

  final web.HTMLVideoElement video;
  web.MediaStream? stream;
  VoidCallback? unsubscribe;
}

final class _VideoPreview extends StatefulWidget {
  const _VideoPreview({required this.id, required this.onReady});

  final String id;
  final VoidCallback onReady;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

final class _VideoPreviewState extends State<_VideoPreview> {
  web.ResizeObserver? _observer;

  void _onElementCreated(Object element) {
    final video = element as web.HTMLVideoElement;
    video
      ..id = widget.id
      ..muted = true
      ..playsInline = true;
    video.style
      ..width = '100%'
      ..height = '100%'
      ..display = 'block'
      ..objectFit = 'cover'
      ..pointerEvents = 'none';
    video.setAttribute('aria-hidden', 'true');

    // The scanner looks up the video by id, which works only after Flutter attaches it.
    _observer = web.ResizeObserver(
      (JSArray<web.ResizeObserverEntry> _, web.ResizeObserver observer) {
        if (!video.isConnected) return;
        observer.disconnect();
        if (mounted) widget.onReady();
      }.toJS,
    )..observe(video);
  }

  @override
  void dispose() {
    _observer?.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      HtmlElementView.fromTagName(tagName: 'video', onElementCreated: _onElementCreated);
}
