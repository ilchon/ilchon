import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/format_support.dart';

Uint8List _schema(int n) => encodeRecord('meta:schema', n);

FormatDecision _decide({
  bool lock = true,
  bool keys = true,
  SchemaState schema = const SchemaFound(1),
  bool frozen = true,
  BuildKind build = BuildKind.deploy,
  Set<int> moves = const {},
  int target = 1,
}) => decideFormat(
  lockRecordPresent: lock,
  domainKeysPresent: keys,
  schema: schema,
  config: BootConfig(formatFrozen: frozen, build: build),
  migrationsFrom: moves,
  target: target,
);

Matcher _stops(StorageStop stop) => isA<FormatError>().having((e) => e.stop, 'stop', stop);

void main() {
  late StoreFixture fixture;
  setUpAll(() => fixture = StoreFixture.load());

  group('ST-NEW-11 the format decision', () {
    test('nothing stored is a setup in every build', () {
      for (final frozen in [false, true]) {
        for (final build in BuildKind.values) {
          expect(
            _decide(lock: false, keys: false, schema: const SchemaAbsent(), frozen: frozen, build: build),
            isA<FormatSetup>(),
          );
        }
      }
    });

    test('the current format with data is ready in every build', () {
      for (final frozen in [false, true]) {
        for (final build in BuildKind.values) {
          expect(_decide(frozen: frozen, build: build), isA<FormatReady>());
        }
      }
    });

    test('before the freeze a different format is wiped in every build', () {
      for (final build in BuildKind.values) {
        expect(_decide(schema: const SchemaAbsent(), frozen: false, build: build), isA<FormatWipeThenSetup>());
        expect(_decide(schema: const SchemaFound(0), frozen: false, build: build), isA<FormatWipeThenSetup>());
      }
    });

    test('after the freeze only a dev build wipes a different format', () {
      expect(_decide(schema: const SchemaAbsent(), build: BuildKind.dev), isA<FormatWipeThenSetup>());
      expect(
        _decide(schema: const SchemaFound(1), target: 2, moves: {1}, build: BuildKind.dev),
        isA<FormatWipeThenSetup>(),
      );
      for (final build in [BuildKind.test, BuildKind.deploy]) {
        expect(_decide(schema: const SchemaAbsent(), build: build), _stops(StorageStop.format));
        expect(_decide(schema: const SchemaFound(1), target: 2, build: build), _stops(StorageStop.format));
      }
    });

    test('after the freeze a test or deploy build moves when a chain of moves reaches the format', () {
      for (final build in [BuildKind.test, BuildKind.deploy]) {
        final move = _decide(schema: const SchemaFound(1), target: 3, moves: {1, 2}, build: build);
        expect(move, isA<FormatMigrateAfterUnlock>().having((d) => d.from, 'from', 1));
        expect(_decide(schema: const SchemaFound(1), target: 3, moves: {2}, build: build), _stops(StorageStop.format));
        expect(_decide(schema: const SchemaFound(1), target: 3, moves: {1}, build: build), _stops(StorageStop.format));
      }
    });

    test('a newer format is never wiped or moved', () {
      for (final frozen in [false, true]) {
        for (final build in BuildKind.values) {
          expect(
            _decide(schema: const SchemaFound(2), frozen: frozen, build: build, moves: {1, 2}),
            _stops(StorageStop.format),
          );
          expect(
            _decide(lock: false, keys: false, schema: const SchemaFound(2), frozen: frozen, build: build),
            _stops(StorageStop.format),
          );
        }
      }
    });

    test('a damaged format number stops without a wipe in every build', () {
      for (final frozen in [false, true]) {
        for (final build in BuildKind.values) {
          expect(_decide(schema: const SchemaDamaged(), frozen: frozen, build: build), _stops(StorageStop.damaged));
        }
      }
    });

    test('a format number that is not a number reads as damaged', () async {
      final stores = await Stores.seeded(fixture);
      stores.lock.seedSchema(Uint8List.fromList([0x78]));
      final empty = MemoryLockStore(MemorySecureKv());
      final fresh = await Stores.seeded(fixture);

      expect(await readSchemaState(stores.lock), isA<SchemaDamaged>());
      expect(await readSchemaState(empty), isA<SchemaAbsent>());
      expect(await readSchemaState(fresh.lock), isA<SchemaFound>());
    });
  });

  group('ST-NEW-11 no wipe in a frozen test or deploy build', () {
    final builds = [BuildKind.test, BuildKind.deploy];

    // Each flow arranges the stores, starts once or twice, and gives the starts' results.
    final flows = <String, Future<(Stores, List<Boot>)> Function(BootConfig)>{
      'the same format': (config) async {
        final s = await Stores.seeded(fixture);
        return (s, [await boot(s, config)]);
      },
      'an old format with a move': (config) async {
        final s = await Stores.seeded(fixture);
        return (
          s,
          [
            await boot(s, config, target: 2, registry: {1: addOne}),
          ],
        );
      },
      'an old format with a chain of moves': (config) async {
        final s = await Stores.seeded(fixture);
        return (
          s,
          [
            await boot(s, config, target: 3, registry: {1: addOne, 2: addOne}),
          ],
        );
      },
      'an old format without a move': (config) async {
        final s = await Stores.seeded(fixture);
        return (s, [await boot(s, config, target: 2)]);
      },
      'a newer format': (config) async {
        final s = await Stores.seeded(fixture);
        s.lock.seedSchema(_schema(7));
        return (s, [await boot(s, config)]);
      },
      'no format number beside data': (config) async {
        final s = await Stores.seeded(fixture);
        s.lock.seedSchema(null);
        return (s, [await boot(s, config)]);
      },
      'a copy left by a stopped move': (config) async {
        final s = await Stores.seeded(fixture);
        s.lock.failNext(LockStep.deleteSnapshot);
        Object? stopped;
        try {
          await boot(s, config, target: 2, registry: {1: addOne});
        } on StorageException catch (e) {
          stopped = e;
        }
        expect(stopped, isNotNull);
        return (
          s,
          [
            await boot(s, config, target: 2, registry: {1: addOne}),
          ],
        );
      },
      'a copy left and a move that fails': (config) async {
        final s = await Stores.seeded(fixture);
        s.lock.failNext(LockStep.applyMigration);
        try {
          await boot(s, config, target: 2, registry: {1: addOne});
        } on StorageException {
          // The stop is what leaves the copy.
        }
        return (
          s,
          [
            await boot(s, config, target: 2, registry: {1: (_) => throw StateError('bad')}),
          ],
        );
      },
      'a replaced mark': (config) async {
        final s = await Stores.seeded(fixture);
        await s.kv.write([Put('meta:replaced', encodeRecord('meta:replaced', true))]);
        return (s, [await boot(s, config)]);
      },
      'a damaged format number': (config) async {
        final s = await Stores.seeded(fixture);
        s.lock.seedSchema(Uint8List.fromList([0x78]));
        return (s, [await boot(s, config)]);
      },
      'a damaged identity record': (config) async {
        final s = await Stores.seeded(fixture);
        s.kv.damage('id:record');
        return (
          s,
          [
            await boot(s, config, target: 2, registry: {1: addOne}),
          ],
        );
      },
      'a damaged copy': (config) async {
        final s = await Stores.seeded(fixture);
        s.lock.failNext(LockStep.applyMigration);
        try {
          await boot(s, config, target: 2, registry: {1: addOne});
        } on StorageException {
          // The stop is what leaves the copy.
        }
        s.lock.damageSnapshot();
        return (
          s,
          [
            await boot(s, config, target: 2, registry: {1: addOne}),
          ],
        );
      },
      'no room for the copy': (config) async {
        final s = await Stores.seeded(fixture);
        s.lock.snapshotQuotaFull = true;
        return (
          s,
          [
            await boot(s, config, target: 2, registry: {1: addOne}),
          ],
        );
      },
    };

    for (final build in builds) {
      for (final MapEntry(:key, :value) in flows.entries) {
        test('${build.name}: $key', () async {
          final (stores, results) = await value(BootConfig(formatFrozen: true, build: build));

          expect(stores.sessionOps.whereType<DelPrefix>(), isEmpty);
          expect(stores.kv.wipeCalls, 0);
          expect(results.whereType<BootWiped>(), isEmpty);
          expect(stores.sessionOps.whereType<Del>(), isEmpty);
        });
      }
    }

    test('a dev build is the only one that wipes the same different format', () async {
      for (final build in BuildKind.values) {
        final stores = await Stores.seeded(fixture);
        stores.lock.seedSchema(null);

        final result = await boot(stores, BootConfig(formatFrozen: true, build: build));

        expect(result is BootWiped, build == BuildKind.dev, reason: build.name);
        expect(stores.kv.wipeCalls, build == BuildKind.dev ? 1 : 0, reason: build.name);
      }
    });

    test('data a stopped start leaves is still all there', () async {
      for (final build in builds) {
        final stores = await Stores.seeded(fixture);
        stores.lock.seedSchema(_schema(7));

        await boot(stores, BootConfig(formatFrozen: true, build: build));

        expect(await stores.state(), fixture.domain);
        expect(stores.lock.schema, _schema(7));
      }
    });
  });
}
