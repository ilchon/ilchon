import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/format_support.dart';
import 'fixtures/release_store_fixtures.dart';

Map<String, Uint8List> _entries(String fixture) => {
  for (final MapEntry(:key, :value) in (jsonDecode(fixture) as Map<String, Object?>).entries)
    key: base64Url.decode(base64Url.normalize(value as String)),
};

Future<Stores> _open(Map<String, Uint8List> entries, {Uint8List? snapshot}) async {
  final stores = await Stores.seeded(StoreFixture.load());
  await stores.kv.write([
    for (final entry in entries.entries)
      if (!entry.key.startsWith('meta:')) Put(entry.key, entry.value),
  ]);
  stores.lock
    ..seedSchema(entries['meta:schema'])
    ..seedSnapshot(snapshot);
  return stores;
}

void _noDeletion(MemorySecureKv kv) {
  expect(kv.wipeCalls, 0);
  expect(kv.opLog.expand((ops) => ops).whereType<Del>(), isEmpty);
  expect(kv.opLog.expand((ops) => ops).whereType<DelPrefix>(), isEmpty);
}

void main() {
  test('release builds freeze format 1 by default', () {
    expect(const BootConfig(build: BuildKind.deploy).formatFrozen, isTrue);
    expect(const BootConfig(build: BuildKind.test).formatFrozen, isTrue);
    expect(domainSchema, 1);
  });

  test('the complete store_v1 fixture bytes are pinned', () {
    expect(
      sha256.convert(utf8.encode(releaseStoreV1Json)).toString(),
      '1ff615cde889f754a71e642d1f7258fb448342a3147e2df8e098fa8c0d4932e9',
    );
    final entries = _entries(releaseStoreV1Json);
    for (final kind in StoredKey.values) {
      expect(entries.keys.any(kind.matches), isTrue, reason: kind.pattern);
    }
    for (final entry in entries.entries) {
      if (entry.key.startsWith('mdk/')) continue;
      expect(encodeRecord(entry.key, decodeRecord(entry.key, entry.value)), entry.value, reason: entry.key);
    }
    expect(entries[wtokenKey], hasLength(16));
    expect(entries.keys.where((key) => key.startsWith('rel:c:')), hasLength(2));
  });

  test('the complete store_v2 fixture bytes are pinned', () {
    expect(
      sha256.convert(utf8.encode(releaseStoreV2Json)).toString(),
      '01d6c03fc5e35974da818664fe5a4641293ae9d2b972a25dc532c8610a7d3c80',
    );
  });

  test('the current and previous MDK states have their frozen gzip envelopes', () {
    final entries = _entries(releaseStoreV1Json);
    // Comparing the reference gzip bytes pins the IMDK format 1 header and full payloads in Dart without a gzip codec.
    expect(
      base64Url.encode(entries['mdk/state']!),
      'H4sIAAAAAAACE_P0dfFmYGRgZGJmYWVj5-Dk4ubh5eMXEBQSDg70ySxJVUjLL8pNLFEwZkguLSpKzSsBAIGhbLAxAAAA',
    );
    expect(
      base64Url.encode(entries['mdk/state.prev']!),
      'H4sIAAAAAAACE_P0dfFmYGRgZGJmYWVj5-Dk4ubh5eMXEBQSDg70ySxJVUjLL8pNLFEwZigoSi3LzC8tBgB3aM4PMgAAAA==',
    );
  });

  final points = <String, void Function(MemorySecureKv, MemoryLockStore)>{
    'before the snapshot': (_, lock) => lock.failNext(LockStep.writeSnapshot),
    'after the snapshot': (_, lock) => lock.failNext(LockStep.applyMigration),
    'during the transaction': (kv, _) => kv.failNextWrite(afterOps: 3),
    'after the transaction': (_, lock) => lock.failNext(LockStep.deleteSnapshot),
    'after completion': (_, _) {},
  };
  for (final point in points.entries) {
    test('reopening ${point.key} preserves every domain and MDK byte with zero deletions', () async {
      final entries = _entries(releaseStoreV1Json);
      final stores = await _open(entries);
      final kv = stores.kv;
      final lock = stores.lock;
      final before = await stores.state();
      final originalToken = before[wtokenKey];
      point.value(kv, lock);
      final migration = FormatMigrator(kv: kv, lock: lock).run(from: 1);
      if (point.key == 'after completion') {
        expect(await migration, isA<MigrationDone>());
      } else {
        await expectLater(migration, throwsA(isA<StorageException>()));
      }
      expect(await stores.state(), before);
      _noDeletion(kv);

      final reopened = await _open({...await stores.state(), 'meta:schema': lock.schema!}, snapshot: lock.snapshot);
      expect(await FormatMigrator(kv: reopened.kv, lock: reopened.lock).run(from: 1), isA<MigrationDone>());
      expect(await reopened.state(), before);
      expect(await reopened.kv.get(wtokenKey), originalToken);
      expect(reopened.lock.snapshot, isNull);
      _noDeletion(reopened.kv);
    });
  }

  for (final build in [BuildKind.test, BuildKind.deploy]) {
    test('${build.name}: a failed forward move stops and preserves the snapshot with zero deletions', () async {
      final entries = _entries(releaseStoreV1Json);
      final stores = await _open(entries);
      final before = await stores.state();
      final result = await boot(
        stores,
        BootConfig(build: build),
        target: 2,
        registry: {1: (_) => throw StateError('migration failed')},
      );
      expect(result, isA<BootMigrationStopped>().having((value) => value.stop, 'stop', StorageStop.format));
      expect(await stores.state(), before);
      final expectedSnapshot = decodeRecord('meta:snapshot', entries['meta:snapshot']!);
      expect(
        decodeRecord('meta:snapshot', stores.lock.snapshot!),
        allOf(isA<Map<String, Object?>>(), equals(expectedSnapshot)),
      );
      expect(stores.lock.schema, entries['meta:schema']);
      _noDeletion(stores.kv);
    });

    test('${build.name}: a format 1 build stops on the format 2 fixture with zero deletions', () async {
      final entries = _entries(releaseStoreV2Json);
      final stores = await _open(entries, snapshot: entries['meta:snapshot']);
      final before = await stores.state();
      final result = await boot(stores, BootConfig(build: build));
      expect(result, isA<BootStopped>().having((value) => value.stop.code, 'code', 'storage-format'));
      expect(await stores.state(), before);
      expect(stores.lock.schema, entries['meta:schema']);
      expect(stores.lock.snapshot, entries['meta:snapshot']);
      expect(stores.lock.writeLog, isEmpty);
      _noDeletion(stores.kv);
    });
  }
}
