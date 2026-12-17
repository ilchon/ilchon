import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';

/// MDK support lines for the current app session.
final class MdkSupportLog implements HostObserver {
  MdkSupportLog(this._clock);

  final Clock _clock;
  final _lastLineAt = <HostDiagnostic, int>{};
  final _lines = StringBuffer();

  @override
  void diagnostic(HostDiagnostic code) {
    switch (code) {
      case HostDiagnostic.openSignatureFailed || HostDiagnostic.facadeNotReady:
        return;
      case HostDiagnostic.orphanPending ||
          HostDiagnostic.storageFull ||
          HostDiagnostic.stateCorrupt ||
          HostDiagnostic.parkedDropped:
        final at = _clock.now().epochMs;
        final last = _lastLineAt[code];
        if (last != null && at - last < supportLogIntervalWindow.inMilliseconds) return;
        _lastLineAt[code] = at;
        _write(code, at);
      case HostDiagnostic.loadFailed:
        _write(code, _clock.now().epochMs);
    }
  }

  @override
  void measured(HostMeasurement measurement) {}

  void _write(HostDiagnostic code, int at) {
    final utc = DateTime.fromMillisecondsSinceEpoch(at, isUtc: true).toIso8601String();
    _lines.writeln('${utc.split('.').first}Z  mdk  ${code.code}');
  }

  String render() => _lines.toString();
}
