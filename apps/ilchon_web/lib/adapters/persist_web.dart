import 'dart:js_interop';

import 'package:ilchon_features/shell/install/storage_persistence.dart';
import 'package:web/web.dart' as web;

final class WebStoragePersistence implements StoragePersistence {
  const WebStoragePersistence(this._navigator);

  final web.Navigator _navigator;

  @override
  Future<bool> persisted() async => (await _navigator.storage.persisted().toDart).toDart;

  @override
  Future<bool> persist() async => (await _navigator.storage.persist().toDart).toDart;
}
