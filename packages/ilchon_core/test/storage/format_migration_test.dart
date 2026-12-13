import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

import '../support/format_support.dart';

const _frozenDeploy = BootConfig(formatFrozen: true, build: BuildKind.deploy);

late StoreFixture _fixture;

/// The state a finished move from the sample to format 2 leaves, made from the sample alone.
Map<String, Uint8List> _movedOnce() {
  final out = {for (final e in _fixture.domain.entries) e.key: Uint8List.fromList(e.value)};
  out['of:seq'] = addOne(_fixture.domain)['of:seq']!;
  return out;
}

Future<Stores> _finishedMove() async {
  final stores = await Stores.seeded(_fixture);
  final done = await boot(stores, _frozenDeploy, target: 2, registry: {1: addOne});
  expect(done, isA<BootReady>());
  return stores;
}

Map<String, Object?> _snapshotOf(Stores stores) =>
    decodeRecord('meta:snapshot', stores.lock.snapshot!)! as Map<String, Object?>;

void main() {
  setUpAll(() => _fixture = StoreFixture.load());

  group('ST-NEW-7 snapshot, move, check, delete on the frozen sample', () {
    test('the identity move copies first, writes new values and the number together, and keeps every byte', () async {
      final stores = await Stores.seeded(_fixture);
      final before = await stores.state();

      final result = await FormatMigrator(kv: stores.kv, lock: stores.lock).run(from: domainSchema);

      expect(result, isA<MigrationDone>());
      expect(stores.lock.writeLog.map((w) => w.step), [
        LockStep.writeSnapshot,
        LockStep.applyMigration,
        LockStep.deleteSnapshot,
      ]);
      expect(stores.lock.writeLog.first.kvWritesBefore, stores.seedWrites, reason: 'first write of the session');
      expect(stores.kv.writeLog.length, stores.seedWrites + 1, reason: 'one write for all new values');
      expect(await stores.state(), before);
      expect(stores.lock.schema, _fixture.schema);
      expect(stores.lock.snapshot, isNull);
    });

    test('the copy holds the old bytes exactly, and stays until the check has read the result', () async {
      final stores = await Stores.seeded(_fixture);
      final before = await stores.state();

      stores.lock.failNext(LockStep.readSchema);
      final result = await FormatMigrator(
        kv: stores.kv,
        lock: stores.lock,
        registry: {1: addOne},
        target: 2,
      ).run(from: domainSchema);

      expect(result, isA<MigrationStopped>().having((r) => r.reason, 'reason', StorageStop.format));
      expect(await stores.state(), before);
      expect(stores.lock.schema, _fixture.schema);
      expect(stores.lock.snapshot, isNotNull, reason: 'not deleted before the check');
      final snapshot = _snapshotOf(stores);
      expect(snapshot['from'], 1);
      expect(snapshot['count'], before.length);
      expect(snapshot['sha256'], snapshotDigest(before));
      expect(snapshot['keys'], before);
    });

    test('a start that finds the copy of a stopped move finishes it with the same result', () async {
      final expected = await _finishedMove();

      final points = <String, void Function(Stores)>{
        'right after the copy': (s) => s.lock.failNext(LockStep.applyMigration),
        'in the middle of the move': (s) => s.kv.failNextWrite(afterOps: 3),
        'while checking in a lost session': (s) =>
            s.lock.failNext(LockStep.readSchema, skip: 1, failure: StorageFailure.locked),
      };
      for (final MapEntry(:key, :value) in points.entries) {
        final stores = await Stores.seeded(_fixture);
        value(stores);
        await expectLater(
          boot(stores, _frozenDeploy, target: 2, registry: {1: addOne}),
          throwsA(isA<StorageException>()),
          reason: key,
        );
        expect(stores.lock.snapshot, isNotNull, reason: key);

        final restarted = await boot(stores, _frozenDeploy, target: 2, registry: {1: addOne});

        expect(restarted, isA<BootReady>(), reason: key);
        expect(await stores.state(), await expected.state(), reason: key);
        expect(stores.lock.schema, expected.lock.schema, reason: key);
        expect(stores.lock.snapshot, isNull, reason: key);
      }
    });

    test('the identity move run again from a left copy still ends with the input bytes', () async {
      final stores = await Stores.seeded(_fixture);
      final before = await stores.state();
      stores.lock.failNext(LockStep.applyMigration);
      await expectLater(
        FormatMigrator(kv: stores.kv, lock: stores.lock).run(from: domainSchema),
        throwsA(isA<StorageException>()),
      );

      final restarted = await FormatMigrator(kv: stores.kv, lock: stores.lock).run();

      expect(restarted, isA<MigrationDone>());
      expect(await stores.state(), before);
      expect(stores.lock.snapshot, isNull);
    });

    test('nothing is done when there is no copy and no format to move from', () async {
      final stores = await Stores.seeded(_fixture);

      final result = await FormatMigrator(kv: stores.kv, lock: stores.lock).run();

      expect(result, isA<MigrationDone>());
      expect(stores.lock.writeLog, isEmpty);
      expect(stores.kv.writeLog.length, stores.seedWrites);
    });
  });

  group('ST-NEW-8 a stop at each point of the move', () {
    final points = <String, ({void Function(Stores) arm, bool committed})>{
      'right after the copy': (arm: (s) => s.lock.failNext(LockStep.applyMigration), committed: false),
      'before the new values are written': (arm: (s) => s.kv.failNextWrite(), committed: false),
      'after the new values, before the copy is deleted': (
        arm: (s) => s.lock.failNext(LockStep.deleteSnapshot),
        committed: true,
      ),
    };

    for (final MapEntry(:key, :value) in points.entries) {
      test(key, () async {
        final stores = await Stores.seeded(_fixture);
        value.arm(stores);

        await expectLater(
          boot(stores, _frozenDeploy, target: 2, registry: {1: addOne}),
          throwsA(isA<StorageException>()),
        );

        // The format number and the values change together: never the old number over some new values.
        final seen = await stores.state();
        if (value.committed) {
          expect(seen, _movedOnce());
          expect(stores.lock.schema, encodeRecord('meta:schema', 2));
        } else {
          expect(seen, _fixture.domain);
          expect(stores.lock.schema, _fixture.schema);
        }
        expect(stores.lock.snapshot, isNotNull);

        final restarted = await boot(stores, _frozenDeploy, target: 2, registry: {1: addOne});

        expect(restarted, isA<BootReady>());
        expect(await stores.state(), _movedOnce());
        expect(stores.lock.schema, encodeRecord('meta:schema', 2));
        expect(stores.lock.snapshot, isNull);
      });
    }

    test('values written before the stop are made again from the copy', () async {
      final stores = await Stores.seeded(_fixture);
      stores.lock.failNext(LockStep.deleteSnapshot);
      await expectLater(
        boot(stores, _frozenDeploy, target: 2, registry: {1: addOne}),
        throwsA(isA<StorageException>()),
      );
      // Something else changed `of:seq` after the stop; the copy's bytes win.
      await stores.kv.write([Put('of:seq', seq(5))]);

      await boot(stores, _frozenDeploy, target: 2, registry: {1: addOne});

      expect((await stores.state())['of:seq'], addOne(_fixture.domain)['of:seq']);
    });
  });

  group('ST-NEW-10 a move or check that fails, and a copy that cannot be read', () {
    test('a move that throws leaves the old keys and the copy, and stops with storage-format', () async {
      final stores = await Stores.seeded(_fixture);

      final result = await boot(stores, _frozenDeploy, target: 2, registry: {1: (_) => throw StateError('bad move')});

      expect(result, isA<BootMigrationStopped>().having((b) => b.stop, 'stop', StorageStop.format));
      expect(await stores.state(), _fixture.domain);
      expect(stores.lock.schema, _fixture.schema);
      expect(_snapshotOf(stores)['keys'], _fixture.domain);
      expect(stores.sessionOps, isEmpty);
    });

    test('a move that makes a value the codec cannot read stops before any key changes', () async {
      final stores = await Stores.seeded(_fixture);

      final result = await boot(
        stores,
        _frozenDeploy,
        target: 2,
        registry: {
          1: (_) => {'id:record': Uint8List.fromList(utf8.encode('not a record'))},
        },
      );

      expect(result, isA<BootMigrationStopped>().having((b) => b.stop, 'stop', StorageStop.format));
      expect(await stores.state(), _fixture.domain);
      expect(stores.lock.schema, _fixture.schema);
      expect(stores.lock.snapshot, isNotNull);
    });

    test('a check that does not find the new format number stops and keeps the copy', () async {
      final stores = await Stores.seeded(_fixture);
      final lock = _WrongNumberLock(stores.lock);

      final result = await FormatMigrator(kv: stores.kv, lock: lock, registry: {1: addOne}, target: 2).run(from: 1);

      expect(result, isA<MigrationStopped>().having((r) => r.reason, 'reason', StorageStop.format));
      expect(stores.lock.snapshot, isNotNull);
      expect(_snapshotOf(stores)['keys'], _fixture.domain);
      expect(await stores.state(), _fixture.domain);
      expect(stores.lock.schema, _fixture.schema);
    });

    test('a move with no function for a number is refused without writing a copy', () async {
      final stores = await Stores.seeded(_fixture);

      final result = await FormatMigrator(
        kv: stores.kv,
        lock: stores.lock,
        registry: {2: doubleAndDrop},
        target: 3,
      ).run(from: 1);

      expect(result, isA<MigrationStopped>().having((r) => r.reason, 'reason', StorageStop.format));
      expect(stores.lock.writeLog, isEmpty);
      expect(await stores.state(), _fixture.domain);
    });

    Future<Stores> leftCopy() async {
      final stores = await Stores.seeded(_fixture);
      stores.lock.failNext(LockStep.applyMigration);
      await expectLater(
        FormatMigrator(kv: stores.kv, lock: stores.lock).run(from: domainSchema),
        throwsA(isA<StorageException>()),
      );
      return stores;
    }

    final damages = <String, Uint8List Function(Uint8List)>{
      'a changed byte': (bytes) => Uint8List.fromList(bytes)..[0] ^= 0xff,
      'a count that is not the number of keys': (bytes) => Uint8List.fromList(
        utf8.encode(utf8.decode(bytes).replaceFirst(RegExp(r'"count":\d+'), '"count":${_fixture.domain.length + 1}')),
      ),
      'a digest that is not the digest of the keys': (bytes) => Uint8List.fromList(
        utf8.encode(
          utf8.decode(bytes).replaceFirstMapped(RegExp(r'"sha256":"(.)'), (m) {
            return '"sha256":"${m[1] == '0' ? '1' : '0'}';
          }),
        ),
      ),
    };
    for (final MapEntry(:key, :value) in damages.entries) {
      test('a copy with $key is storage-damaged and nothing is deleted', () async {
        final stores = await leftCopy();
        final damaged = value(stores.lock.snapshot!);
        stores.lock.seedSnapshot(damaged);
        final opsBefore = stores.sessionOps.length;

        final result = await boot(stores, _frozenDeploy);

        expect(result, isA<BootMigrationStopped>().having((b) => b.stop, 'stop', StorageStop.damaged));
        expect(await stores.state(), _fixture.domain);
        expect(stores.lock.snapshot, damaged);
        expect(stores.lock.schema, _fixture.schema);
        expect(stores.sessionOps.length, opsBefore);
        expect(stores.sessionOps.whereType<Del>(), isEmpty);
        expect(stores.sessionOps.whereType<DelPrefix>(), isEmpty);
        expect(stores.kv.wipeCalls, 0);
      });
    }

    test('a copy damaged by the store is storage-damaged', () async {
      final stores = await leftCopy();
      stores.lock.damageSnapshot();

      final result = await boot(stores, _frozenDeploy);

      expect(result, isA<BootMigrationStopped>().having((b) => b.stop, 'stop', StorageStop.damaged));
      expect(await stores.state(), _fixture.domain);
      expect(stores.lock.snapshot, isNotNull);
      expect(stores.kv.wipeCalls, 0);
    });
  });

  group('ST-NEW-13 no room for the copy', () {
    test('changes nothing and stops with storage-quota, and a retry with room finishes the move', () async {
      final stores = await Stores.seeded(_fixture);
      stores.lock.snapshotQuotaFull = true;

      final stopped = await boot(stores, _frozenDeploy, target: 2, registry: {1: addOne});

      expect(stopped, isA<BootMigrationStopped>().having((b) => b.stop, 'stop', StorageStop.quota));
      expect(await stores.state(), _fixture.domain);
      expect(stores.sessionOps, isEmpty);
      expect(stores.lock.writeLog, isEmpty);
      expect(stores.lock.schema, _fixture.schema);
      expect(stores.lock.snapshot, isNull);

      stores.lock.snapshotQuotaFull = false;
      final retried = await boot(stores, _frozenDeploy, target: 2, registry: {1: addOne});

      expect(retried, isA<BootReady>());
      expect(await stores.state(), _movedOnce());
      expect(stores.lock.schema, encodeRecord('meta:schema', 2));
      expect(stores.lock.snapshot, isNull);
    });
  });
}

/// A lock store whose commit records the wrong format number, as a store that lost the write would show.
final class _WrongNumberLock implements LockStore {
  _WrongNumberLock(this._inner);

  final MemoryLockStore _inner;

  @override
  Future<bool> hasDomainData() => _inner.hasDomainData();

  @override
  Future<bool> isReplaced() => _inner.isReplaced();

  @override
  Future<void> markReplaced() => _inner.markReplaced();

  @override
  Future<Uint8List?> readSchema() => _inner.readSchema();

  @override
  Future<Uint8List?> readSnapshot() => _inner.readSnapshot();

  @override
  Future<Map<String, Uint8List>> captureSnapshot(List<String> keys) => _inner.captureSnapshot(keys);

  @override
  Future<Map<String, Uint8List>> openSnapshot(Map<String, Uint8List> ciphertext) => _inner.openSnapshot(ciphertext);

  @override
  Future<void> restoreSnapshot(
    Map<String, Uint8List> ciphertext,
    List<String> addedKeys, {
    required Uint8List schema,
  }) => _inner.restoreSnapshot(ciphertext, addedKeys, schema: schema);

  @override
  Future<void> writeSnapshot(Uint8List bytes) => _inner.writeSnapshot(bytes);

  @override
  Future<void> deleteSnapshot() => _inner.deleteSnapshot();

  @override
  Future<void> applyMigration(List<KvOp> ops, {required Uint8List schema}) =>
      _inner.applyMigration(ops, schema: encodeRecord('meta:schema', 0));
}
