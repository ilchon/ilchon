import 'dart:async';
import 'dart:convert';

import '../ports/result.dart';
import '../ports/secure_kv.dart';

/// Ordered writes to apply in one storage transaction.
final class StorageBatch {
  /// Starts an empty batch.
  StorageBatch();

  final _ops = <KvOp>[];

  /// Stores [value] as UTF-8 under [key].
  void put(String key, String value) => add(Put(key, utf8.encode(value)));

  /// Removes [key].
  void delete(String key) => add(Del(key));

  /// Removes all keys beginning with [prefix].
  void deletePrefix(String prefix) => add(DelPrefix(prefix));

  /// Appends one operation.
  void add(KvOp op) => _ops.add(op);

  /// Appends [ops] in order.
  void addAll(Iterable<KvOp> ops) => _ops.addAll(ops);

  /// Returns a snapshot of the operations in order.
  List<KvOp> toOps() => List.unmodifiable(_ops);
}

/// Stages writes and applies them atomically through [SecureKv].
final class UnitOfWork {
  /// Creates a unit of work backed by the given store.
  const UnitOfWork(this._kv);

  final SecureKv _kv;

  /// Runs [action] and writes its staged operations if it succeeds.
  Future<Result<T, StorageFailure>> run<T>(FutureOr<T> Function(StorageBatch batch) action) async {
    final batch = StorageBatch();
    try {
      final result = await action(batch);
      final ops = batch.toOps();
      if (ops.isNotEmpty) await _kv.write(ops);
      return Ok(result);
    } on StorageException catch (error) {
      return Err(error.failure);
    }
  }
}
