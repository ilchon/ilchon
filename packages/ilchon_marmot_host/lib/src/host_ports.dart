import 'dart:typed_data';

import 'boundary.dart';

/// The shell owns the exclusive profile lock and retains its request until page teardown.
abstract interface class ProfileLock {
  bool get supported;
  bool get held;
  bool get lost;
  Future<bool> verifyHeld();
}

/// Lifecycle notifications; pagehide with persisted=true leaves the current step running.
enum LifecycleKind { visible, hidden, pagehide, pageshow, online, relock }

final class LifecycleSignal {
  const LifecycleSignal(this.kind, {this.persisted = false});
  final LifecycleKind kind;
  final bool persisted;
}

abstract interface class HostLifecycle {
  Stream<LifecycleSignal> get signals;
  void reload();
}

/// Compression happens before SecureKv seals a value. Implementations use gzip.
abstract interface class StateCodec {
  Future<Uint8List> compress(Uint8List state);
  Future<Uint8List> decompress(Uint8List stored);
}

/// SHA-256 supplied by the platform, without introducing a crypto implementation here.
abstract interface class HostDigest {
  Future<String> sha256(Uint8List bytes);
}

/// Public identity operations. No account secret crosses this interface.
abstract interface class HostIdentity {
  String get pubkey;
  bool get unlocked;
  Future<void> waitUntilUnlocked();
  Future<List<JsonMap>> sign(List<SignRequest> requests);
  Future<JsonMap?> unwrap(NostrEvent wrap);
}

/// A bounded remote read. A disconnected or incomplete read has completed=false.
final class RelayRead {
  const RelayRead(this.events, {required this.completed});
  final List<NostrEvent> events;
  final bool completed;
}

sealed class RelaySignal {
  const RelaySignal(this.relay);
  final String relay;
}

final class RelayOpened extends RelaySignal {
  const RelayOpened(super.relay);
}

final class RelayDisconnected extends RelaySignal {
  const RelayDisconnected(super.relay);
}

final class RelayReceived extends RelaySignal {
  const RelayReceived(super.relay, this.subscription, this.event);
  final String subscription;
  final NostrEvent event;
}

final class RelayOk extends RelaySignal {
  const RelayOk(super.relay, this.eventId, this.accepted, this.message, {this.retryAfterMs});
  final String eventId;
  final bool accepted;
  final String message;
  final int? retryAfterMs;
}

final class RelayEose extends RelaySignal {
  const RelayEose(super.relay, this.subscription);
  final String subscription;
}

final class RelayClosed extends RelaySignal {
  const RelayClosed(super.relay, this.subscription, this.prefix);
  final String subscription;
  final String prefix;
}

/// Relay pools with their own reconnect timers can wake them on network recovery.
abstract interface class RelayReconnect {
  void wakeDisconnectedRelays();
}

/// Shared sockets. publish returns false only if send was never called.
/// Implementations apply RelayPolicy reconnect and silence rules, and never authenticate reads.
abstract interface class RelayPool {
  Stream<RelaySignal> get signals;
  bool isOpen(String relay);
  int? maxEventBytes(String relay);
  Future<void> connect(Set<String> relays);
  bool publish(String relay, NostrEvent event);
  void subscribe(String relay, String subscription, JsonMap filter);
  void unsubscribe(String relay, String subscription);
  Future<RelayRead> query(List<String> relays, JsonMap filter, {required Duration timeout});
  Future<void> close();
}

/// Relay response classification discards free-form rejection messages.
abstract final class RelayPolicy {
  static JsonMap outcome(bool accepted, String message) {
    if (accepted) return {'result': 'accepted'};
    final prefix = message.split(':').first;
    if (prefix == 'duplicate' && message.startsWith('duplicate:')) return {'result': 'accepted_duplicate'};
    final known = {
      'blocked',
      'invalid',
      'pow',
      'restricted',
      'unsupported',
      'mute',
      'rate-limited',
      'auth-required',
      'error',
    };
    return {
      'result': 'rejected',
      'prefix': message.contains(':') && known.contains(prefix) ? prefix.replaceAll('-', '_') : 'none',
    };
  }

  static int reconnectDelay(int failures, double random) {
    if (failures < 0 || random < 0 || random >= 1) throw ArgumentError('invalid_backoff');
    final base = failures >= 5 ? 10000 : 500 * (1 << failures);
    return (base * (1 + random * .3)).floor();
  }

  static bool shouldReconnect({required bool awaitingReply, required int silenceMs}) =>
      awaitingReply && silenceMs > 15000;
}

/// The complete support-log vocabulary; no identifiers or measurements accompany it.
enum HostDiagnostic {
  orphanPending('MDK_ORPHAN_PENDING'),
  openSignatureFailed('MDK_OPEN_SIGNATURE_FAILED'),
  facadeNotReady('MDK_NOT_READY'),
  storageFull('MDK_STORAGE_FULL'),
  stateCorrupt('MDK_STATE_CORRUPT'),
  parkedDropped('MDK_PARKED_DROPPED'),
  loadFailed('MDK_LOAD_FAILED');

  const HostDiagnostic(this.code);
  final String code;
}

/// Measurements are for conformance reports, separately from the support log.
final class HostMeasurement {
  const HostMeasurement({
    required this.snapshotBytes,
    required this.dbBytes,
    required this.writeMs,
    required this.steps,
    this.snapshotWarning = false,
    this.parkedDropped = 0,
  });
  final int snapshotBytes;
  final int dbBytes;
  final int writeMs;
  final int steps;
  final bool snapshotWarning;
  final int parkedDropped;
}

abstract interface class HostObserver {
  void diagnostic(HostDiagnostic code);
  void measured(HostMeasurement measurement);
}

/// Verifies that a fetched Nostr [event] matches [expectedPubkey], [expectedKind] and a valid Schnorr signature.
typedef EventVerifier = Future<bool> Function(
  NostrEvent event, {
  required String expectedPubkey,
  required int expectedKind,
});
