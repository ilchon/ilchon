import 'package:flutter/widgets.dart';

enum QrCameraStart { scanning, denied, dismissed, unavailable, insecure }

/// Camera access supplied by the app that hosts the connect screen.
abstract interface class QrCamera {
  /// Builds the video preview and calls [onReady] once it can be used.
  /// A camera without a video preview returns null.
  Widget? preview(VoidCallback onReady);

  Future<QrCameraStart> start(ValueChanged<String> onScan);

  /// Stops an active scan or cancels a pending start.
  void stop();
}
