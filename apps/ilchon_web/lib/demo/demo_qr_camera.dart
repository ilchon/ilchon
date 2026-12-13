import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';

enum DemoQrOutcome { success, denied }

final class DemoQrCamera implements QrCamera {
  DemoQrCamera(this._clock, this._outcome);

  final Clock _clock;
  final DemoQrOutcome _outcome;
  Cancelable? _scan;

  @override
  Widget? preview(VoidCallback onReady) => null;

  @override
  Future<QrCameraStart> start(ValueChanged<String> onScan) async {
    if (_outcome == DemoQrOutcome.denied) return QrCameraStart.denied;
    _scan = _clock.after(const Duration(milliseconds: 1500), () => onScan('ilchon:demo-peer'));
    return QrCameraStart.scanning;
  }

  @override
  void stop() {
    _scan?.cancel();
    _scan = null;
  }
}
