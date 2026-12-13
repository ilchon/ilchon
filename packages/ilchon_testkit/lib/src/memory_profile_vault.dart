import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'memory_secure_kv.dart';

/// A [ProfileVault] in memory that follows the PIN rules of the real vault.
///
/// ```dart
/// final vault = MemoryProfileVault(clock);
/// final session = await vault.create('482915', initial: const []);
/// session.close();
/// await vault.unlock('000000'); // throws VaultException(wrong-pin)
/// ```
///
/// A wrong PIN is counted before it is compared. From the fifth wrong one the next try waits
/// [pinWaitAfter]; a try inside the wait throws `pin-wait` and is not counted, whatever the PIN is.
final class MemoryProfileVault implements ProfileVault {
  /// A vault that reads the time from [_clock].
  MemoryProfileVault(this._clock);

  final Clock _clock;
  String? _pin;
  int _failures = 0;
  int _lastFailMs = 0;
  _MemorySession? _session;

  /// The store behind the vault. Reading it directly is for tests; it is emptied by [wipe].
  final MemorySecureKv kv = MemorySecureKv();

  /// How many times [unlock] was asked to compare a PIN, which is the tries that were counted.
  int get countedTries => _countedTries;
  int _countedTries = 0;

  /// The PINs this vault was given by [create] and [unlock], for tests that check none is kept elsewhere.
  final List<String> pinsSeen = [];

  ({VaultFailure failure})? _failNext;

  /// Makes the next [create], [unlock] or [wipe] throw [failure] before it changes anything.
  void failNext(VaultFailure failure) => _failNext = (failure: failure);

  @override
  Future<VaultStatus?> status() async {
    final Uint8List? marker;
    try {
      marker = await kv.get(StoredKey.metaReplaced.pattern);
    } on StorageException {
      throw const VaultException(VaultFailure.storageDamaged);
    }
    if (marker != null) {
      switch (String.fromCharCodes(marker).trim()) {
        case 'true':
          throw const VaultException(VaultFailure.replaced);
        case 'false':
          break;
        default:
          throw const VaultException(VaultFailure.storageDamaged);
      }
    }
    if (_pin == null) return null;
    final until = _waitUntilMs();
    return VaultStatus(waitUntil: until == null ? null : Instant(until));
  }

  @override
  Future<VaultSession> create(String pin, {required List<KvOp> initial}) async {
    pinsSeen.add(pin);
    _throwInjected();
    if (_pin != null) throw const VaultException(VaultFailure.identityExists);
    if (pinProblem(pin) != null) throw const VaultException(VaultFailure.weakPin);
    await kv.write(initial);
    _pin = pin;
    _failures = 0;
    return _open();
  }

  @override
  Future<VaultSession> unlock(String pin) async {
    pinsSeen.add(pin);
    _throwInjected();
    final stored = _pin;
    if (stored == null) throw const VaultException(VaultFailure.notAllowed);
    final until = _waitUntilMs();
    if (until != null && _clock.now().epochMs < until) throw const VaultException(VaultFailure.pinWait);
    _countedTries++;
    if (pin != stored) {
      _failures++;
      _lastFailMs = _clock.now().epochMs;
      throw const VaultException(VaultFailure.wrongPin);
    }
    _failures = 0;
    return _open();
  }

  @override
  Future<void> wipe() async {
    _throwInjected();
    _session?.close();
    _session = null;
    _pin = null;
    _failures = 0;
    await kv.wipe();
  }

  int? _waitUntilMs() {
    if (_failures <= 4) return null;
    return _lastFailMs + pinWaitAfter(_failures).inMilliseconds;
  }

  VaultSession _open() {
    _session?.close();
    return _session = _MemorySession(kv);
  }

  void _throwInjected() {
    final injected = _failNext;
    _failNext = null;
    if (injected != null) throw VaultException(injected.failure);
  }
}

final class _MemorySession implements VaultSession {
  _MemorySession(MemorySecureKv inner) : kv = _SessionKv(inner);

  @override
  final SecureKv kv;

  @override
  void close() => (kv as _SessionKv).closed = true;
}

final class _SessionKv implements SecureKv {
  _SessionKv(this._inner);

  final SecureKv _inner;
  bool closed = false;

  void _check() {
    if (closed) throw const StorageException(StorageFailure.locked);
  }

  @override
  Future<Uint8List?> get(String key) async {
    _check();
    return _inner.get(key);
  }

  @override
  Future<List<String>> keys({String prefix = ''}) async {
    _check();
    return _inner.keys(prefix: prefix);
  }

  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) async {
    _check();
    return _inner.write(ops, expect: expect);
  }
}
