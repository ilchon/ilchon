import 'dart:async';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'conformance/secure_kv_conformance.dart';

/// A [SecureKv] in memory, with the faults tests need to inject.
///
/// ```dart
/// final kv = MemorySecureKv();
/// await kv.write([Put('a', Uint8List.fromList([1]))]);
/// kv.damage('a');
/// await kv.get('a'); // throws StorageException(storage-damaged)
/// ```
///
/// Calls run one after the other in the order they were made, also while [stall] holds them.
final class MemorySecureKv implements SecureKvSubject {
  final Map<String, Uint8List> _data = {};
  final Set<String> _damaged = {};
  Future<void> _tail = Future<void>.value();
  ({int afterOps, StorageFailure failure})? _failNext;

  /// Every write that reached the store, one entry per [write] call that committed, as the keys it touched.
  final List<List<String>> writeLog = [];

  /// The ops of every write in [writeLog], in the same order, for tests that must tell a `Put` from a `Del`.
  final List<List<KvOp>> opLog = [];

  /// How many times [wipe] was called.
  int wipeCalls = 0;

  /// Makes the next [get] of [key] throw [StorageFailure.damaged], as a ciphertext that fails authentication
  /// would. A later write that puts, deletes or prefix-deletes [key] repairs it.
  @override
  void damage(String key) => _damaged.add(key);

  /// Makes the next [write] fail with [failure] after [afterOps] of its ops were applied to its working copy.
  /// The copy is dropped, so nothing of that write is stored.
  @override
  void failNextWrite({int afterOps = 0, StorageFailure failure = StorageFailure.unavailable}) {
    _failNext = (afterOps: afterOps, failure: failure);
  }

  /// Holds every call made from now on, and those after it, until the returned function is called.
  @override
  void Function() stall() {
    final gate = Completer<void>();
    _tail = _tail.then((_) => gate.future);
    return gate.complete;
  }

  /// Marks the store locked. A lock does not stop any call: only [wipe] is defined while locked.
  @override
  void lock() => _locked = true;

  /// Whether the store is locked.
  @override
  bool get locked => _locked;
  bool _locked = false;

  /// Marks the store unlocked.
  @override
  void unlock() => _locked = false;

  /// Removes every key, also while locked, and never throws.
  @override
  Future<void> wipe() => _run(() {
    wipeCalls++;
    _data.clear();
    _damaged.clear();
  });

  Future<T> _run<T>(T Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<Uint8List?> get(String key) => _run(() {
    if (_damaged.contains(key)) throw const StorageException(StorageFailure.damaged);
    final value = _data[key];
    return value == null ? null : Uint8List.fromList(value);
  });

  @override
  Future<List<String>> keys({String prefix = ''}) => _run(
    () => [
      for (final k in _data.keys)
        if (k.startsWith(prefix)) k,
    ]..sort(),
  );

  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) => _run(() {
    final fail = _failNext;
    _failNext = null;
    if (expect != null && !_sameBytes(_data[wtokenKey], expect)) {
      throw const StorageException(StorageFailure.reloadRequired);
    }
    final staged = Map<String, Uint8List>.of(_data);
    final repaired = <String>{};
    final touched = <String>[];
    for (var i = 0; i < ops.length; i++) {
      if (fail != null && i == fail.afterOps) throw StorageException(fail.failure);
      switch (ops[i]) {
        case Put(:final key, :final value):
          staged[key] = Uint8List.fromList(value);
          repaired.add(key);
          touched.add(key);
        case Del(:final key):
          staged.remove(key);
          repaired.add(key);
          touched.add(key);
        case DelPrefix(:final prefix):
          for (final key in staged.keys.where((k) => k.startsWith(prefix)).toList()) {
            staged.remove(key);
            touched.add(key);
          }
          repaired.addAll(_damaged.where((k) => k.startsWith(prefix)));
      }
    }
    if (fail != null && fail.afterOps >= ops.length) throw StorageException(fail.failure);
    _data
      ..clear()
      ..addAll(staged);
    _damaged.removeAll(repaired);
    writeLog.add(touched);
    opLog.add(List.of(ops));
  });
}

bool _sameBytes(Uint8List? a, Uint8List b) {
  if (a == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
