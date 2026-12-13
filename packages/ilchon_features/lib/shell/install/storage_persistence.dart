abstract interface class StoragePersistence {
  Future<bool> persisted();
  Future<bool> persist();
}

enum PersistenceResult { granted, denied, unsupported }

/// Makes one best-effort request after the first profile is saved.
final class StoragePersistenceRequest {
  StoragePersistenceRequest(this._storage, this._record);

  final StoragePersistence _storage;
  final void Function(PersistenceResult) _record;
  bool _started = false;

  Future<void> afterProfileCreated() async {
    if (_started) return;
    _started = true;
    _record(await _request());
  }

  Future<PersistenceResult> _request() async {
    try {
      if (await _storage.persisted()) return PersistenceResult.granted;
      return await _storage.persist() ? PersistenceResult.granted : PersistenceResult.denied;
    } catch (_) {
      return PersistenceResult.unsupported;
    }
  }
}
