import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:web/web.dart' as web;

import 'session_messaging.dart';

/// Faults and coarse observations for the direct-session browser conformance executable.
final class SessionStorageConformance {
  static const enabled = bool.fromEnvironment('ILCHON_MDK_CONFORMANCE');
  static const _tabOpensKey = 'ilchon-storage-conformance-tab-opens';
  static const _nextHydrationKey = 'ilchon-storage-conformance-next-hydration';

  int opens = 0;
  final _failedDeliveryIds = <String>{};
  int _writePauseMs = 0;
  bool _writePaused = false;
  bool _writeSettled = false;
  bool _stale = false;
  String? _storageFailure;
  String? _prefix;
  String? hydrationSource;
  String? startupImage;
  Map<String, Object?>? _rejectedWrite;

  bool get useProductionHistoryLimit => web.window.sessionStorage.getItem('ilchon-conformance-history') == 'production';

  int get _tabOpens => int.tryParse(web.window.sessionStorage.getItem(_tabOpensKey) ?? '') ?? 0;

  void onBrowserOpen() {
    opens++;
    web.window.sessionStorage.setItem(_tabOpensKey, (_tabOpens + 1).toString());
  }

  /// A fake app consumer can refuse the first five distinct persisted deliveries.
  SessionConsumerProbe get consumer => (id, message) {
    if (_failedDeliveryIds.contains(id)) return true;
    final prefix = _prefix;
    if (_failedDeliveryIds.length >= 5 || prefix == null || !message.content.contains(prefix)) return false;
    _failedDeliveryIds.add(id);
    return true;
  };

  static Future<String> digest(Uint8List bytes) async {
    final hash = await web.window.crypto.subtle.digest('SHA-256'.toJS, bytes.toJS).toDart;
    return (hash as JSArrayBuffer).toDart.asUint8List().map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Returns an old expectation only for one chat write. The database still owns the comparison.
  Uint8List? useExpectation(String? type, Uint8List? current) {
    if (type != 'chat' || !_stale) return current;
    _stale = false;
    if (current == null || current.isEmpty) throw StateError('conformance_missing_write_token');
    final stale = Uint8List.fromList(current);
    stale[0] ^= 1;
    return stale;
  }

  Future<bool> beforeWrite(String? type) async {
    if (type != 'chat' || _writePauseMs == 0) return false;
    final delay = Duration(milliseconds: _writePauseMs);
    _writePauseMs = 0;
    _writePaused = true;
    await Future<void>.delayed(delay);
    return true;
  }

  void writeSettled() {
    _writePaused = false;
    _writeSettled = true;
  }

  void writeRejected(StorageFailure reason, Map<String, Object?> evidence) {
    _storageFailure = reason.code;
    _rejectedWrite = evidence;
  }

  /// One simulated diagnostic from an otherwise genuine browser session, consumed when it opens.
  String? takeHydrationReport() {
    final storage = web.window.sessionStorage;
    final report = storage.getItem(_nextHydrationKey);
    storage.removeItem(_nextHydrationKey);
    return report;
  }

  void install({
    required SessionMessaging network,
    required Future<Map<String, Object?>> Function() readEvidence,
    required void Function() releaseOwnedLockWhenCached,
  }) {
    Future<JSString> invoke(JSString name, JSString input) async {
      final args = jsonDecode(input.toDart) as Map<String, Object?>;
      final Object? result;
      switch (name.toDart) {
        case 'consumerFaults':
          final prefix = args['prefix'];
          if (prefix is! String || prefix.isEmpty || prefix.length > 32) throw ArgumentError('Invalid test prefix');
          _prefix = prefix;
          _failedDeliveryIds.clear();
          result = null;
        case 'writeDelay':
          _writePauseMs = 15000;
          _writeSettled = false;
          result = null;
        case 'staleExpectation':
          _stale = true;
          _storageFailure = null;
          _rejectedWrite = null;
          result = null;
        case 'hydrationOnRestart':
          final group = args['group'];
          if (group is! String || !RegExp(r'^(?:[0-9a-f]{2})+$').hasMatch(group)) {
            throw ArgumentError('Invalid test group');
          }
          web.window.sessionStorage.setItem(_nextHydrationKey, group);
          result = null;
        case 'samePageRestart':
          final start = Stopwatch()..start();
          final opened = opens;
          await network.stop();
          final stoppedAfterMs = start.elapsedMilliseconds;
          final reason = switch (await network.start(lockHeld: true)) {
            Err<void, NetFailure>(:final error) => error.name,
            Ok<void, NetFailure>() => null,
          };
          result = {'stoppedAfterMs': stoppedAfterMs, 'restartFailure': reason, 'opens': opens - opened};
        case 'status':
          result = {
            'opens': opens,
            'tabOpens': _tabOpens,
            'failedConsumers': _failedDeliveryIds.length,
            'writePaused': _writePaused,
            'writeSettled': _writeSettled,
            'writeFailure': _storageFailure,
            'rejectedWrite': _rejectedWrite,
            'hydrationSource': hydrationSource,
            'startupImage': startupImage,
          };
        case 'releaseOwnedLockWhenCached':
          releaseOwnedLockWhenCached();
          result = null;
        case 'storageEvidence':
          result = await readEvidence();
        default:
          throw ArgumentError('Unknown storage conformance operation');
      }
      return jsonEncode(result).toJS;
    }

    Future<JSString> call(JSString name, JSString input) => invoke(name, input);
    web.window.setProperty('mdkStorageTest'.toJS, ((JSString method, JSString input) => call(method, input).toJS).toJS);
  }
}
