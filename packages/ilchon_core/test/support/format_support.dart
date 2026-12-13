import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';

import '../fixtures/store_v1/store_v1.dart';

/// The frozen sample store, loaded from the committed Dart constants in `test/fixtures/store_v1/store_v1.dart`.
final class StoreFixture {
  StoreFixture._(this.schema, this.domain, this.keyNames);

  /// Builds the sample from [storeV1Entries].
  factory StoreFixture.load() {
    Uint8List? schema;
    final domain = <String, Uint8List>{};
    final names = <String>[];
    for (final MapEntry(:key, :value) in storeV1Entries.entries) {
      final bytes = Uint8List.fromList(utf8.encode(value));
      names.add(key);
      if (key == 'meta:schema') {
        schema = bytes;
      } else {
        domain[key] = bytes;
      }
    }
    return StoreFixture._(schema!, domain, names);
  }

  /// The `meta:schema` bytes: format 1.
  final Uint8List schema;

  /// The keys of the encrypted store and their bytes.
  final Map<String, Uint8List> domain;

  /// Every key of the sample, `meta:schema` included, in file order.
  final List<String> keyNames;
}

/// The two stores of one session, seeded from a sample.
final class Stores {
  Stores._(this.kv, this.lock, this.seedWrites);

  /// Stores holding [fixture]: its keys in the encrypted store and its format number in the lock store.
  static Future<Stores> seeded(StoreFixture fixture) async {
    final kv = MemorySecureKv();
    await kv.write([for (final e in fixture.domain.entries) Put(e.key, e.value)]);
    final lock = MemoryLockStore(kv)..seedSchema(fixture.schema);
    return Stores._(kv, lock, kv.writeLog.length);
  }

  /// The encrypted store.
  final MemorySecureKv kv;

  /// The lock store.
  final MemoryLockStore lock;

  /// How many writes the encrypted store took while it was seeded. Writes of the session come after these.
  final int seedWrites;

  /// Every key of the encrypted store with its bytes.
  Future<Map<String, Uint8List>> state() async => {for (final key in await kv.keys()) key: (await kv.get(key))!};

  /// The ops of the encrypted store's writes since seeding.
  List<KvOp> get sessionOps => [for (final ops in kv.opLog.skip(seedWrites)) ...ops];
}

/// The bytes of `of:seq` holding [n].
Uint8List seq(int n) => encodeRecord('of:seq', n);

/// A move that adds one to `of:seq`, standing in for the first real move.
Map<String, Uint8List?> addOne(Map<String, Uint8List?> input) => {
  'of:seq': seq((decodeRecord('of:seq', input['of:seq']!)! as int) + 1),
};

/// A move that doubles `of:seq` and removes `rel:joined`, so a chain with [addOne] depends on its order.
Map<String, Uint8List?> doubleAndDrop(Map<String, Uint8List?> input) => {
  'of:seq': seq((decodeRecord('of:seq', input['of:seq']!)! as int) * 2),
  'rel:joined': null,
};

/// The moves `1 → 2` and `2 → 3` of the tests that stand in for later formats.
final Map<int, Migration> testMoves = {1: addOne, 2: doubleAndDrop};

/// What a start does after the format judgement, as a test sees it.
sealed class Boot {
  const Boot();
}

/// The format check stopped the start.
final class BootStopped extends Boot {
  const BootStopped(this.stop);

  final StorageStop stop;
}

/// The format check chose to wipe, then set up.
final class BootWiped extends Boot {
  const BootWiped();
}

/// There was nothing to read: set up.
final class BootSetup extends Boot {
  const BootSetup();
}

/// The data is in the current format after the migrator finished.
final class BootReady extends Boot {
  const BootReady();
}

/// The migrator stopped the start.
final class BootMigrationStopped extends Boot {
  const BootMigrationStopped(this.stop);

  final StorageStop stop;
}

/// One start over [stores]: judge the format, wipe when told to, otherwise unlock and run a new migrator.
///
/// A fresh [FormatMigrator] each call is how a restart looks to the stores.
Future<Boot> boot(
  Stores stores,
  BootConfig config, {
  int target = domainSchema,
  Map<int, Migration> registry = const {},
  bool lockRecord = true,
}) async {
  final schema = await readSchemaState(stores.lock);
  final decision = decideFormat(
    lockRecordPresent: lockRecord,
    domainKeysPresent: (await stores.kv.keys()).isNotEmpty,
    schema: schema,
    config: config,
    migrationsFrom: registry.keys.toSet(),
    target: target,
  );
  switch (decision) {
    case FormatError(:final stop):
      return BootStopped(stop);
    case FormatSetup():
      return const BootSetup();
    case FormatWipeThenSetup():
      await stores.kv.wipe();
      return const BootWiped();
    case FormatReady() || FormatMigrateAfterUnlock():
      final from = decision is FormatMigrateAfterUnlock ? decision.from : null;
      final result = await FormatMigrator(
        kv: stores.kv,
        lock: stores.lock,
        registry: registry,
        target: target,
      ).run(from: from);
      return switch (result) {
        MigrationDone() => const BootReady(),
        MigrationStopped(:final reason) => BootMigrationStopped(reason),
      };
  }
}
