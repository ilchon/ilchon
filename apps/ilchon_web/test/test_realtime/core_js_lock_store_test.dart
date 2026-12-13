@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/adapters/core_js/core_js_lock_store.dart';
import 'package:ilchon_web/adapters/core_js/core_js_profile_vault.dart';
import 'package:web/web.dart' as web;

const _pin = '135790';

Future<void> _loadBundle() {
  final done = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = '/core_js.js'
    ..onload = ((web.Event _) => done.complete()).toJS
    ..onerror = ((web.Event _) => done.completeError(StateError('missing /core_js.js: run pnpm build:core-js'))).toJS;
  web.document.head!.append(script);
  return done.future;
}

Uint8List _b(int a, [int b = 0]) => Uint8List.fromList([a, b]);

Future<void> _expectFailure(Future<void> Function() action, StorageFailure expected) async {
  try {
    await action();
    fail('expected StorageException(${expected.code})');
  } on StorageException catch (error) {
    expect(error.failure, expected);
  }
}

void main() {
  late CoreJsBindings core;
  late CoreJsProfileVault vault;
  late CoreJsLockStore lock;

  setUpAll(() async {
    await _loadBundle();
    final loaded = await CoreJsBindings.load();
    expect(loaded, isA<CoreJsOk<CoreJsBindings>>());
    core = (loaded as CoreJsOk<CoreJsBindings>).value;
    vault = CoreJsProfileVault(core);
    lock = CoreJsLockStore(core);
  });

  setUp(() async {
    await vault.wipe();
  });

  tearDown(() async {
    await vault.wipe();
  });

  test('close drops the key: the session fails and a new unlock reads the data again', () async {
    final session = await vault.create(_pin, initial: [Put('a', _b(4))]);
    expect(await session.kv.get('a'), _b(4));
    session.close();
    session.close();
    await _expectFailure(() => session.kv.get('a'), StorageFailure.locked);

    final again = await vault.unlock(_pin);
    expect(await again.kv.get('a'), _b(4));
    again.close();
  });

  test('a closed handle is refused by core_js itself, not only by the Dart wrapper', () async {
    final created = await core.vaultCreateWithPin(_pin, '[]');
    final handle = (created as CoreJsOk<String>).value;
    expect(await core.vaultLock(handle), isA<CoreJsOk<void>>());
    final read = await core.kvGet(handle, 'a');
    expect(read, isA<CoreJsFailure<Uint8List?>>());
    expect((read as CoreJsFailure<Uint8List?>).code, CoreJsErrorCode.storageUnavailable);
  });

  test('meta entries are readable while locked and before any vault', () async {
    expect(await lock.readSchema(), isNull);
    expect(await lock.readSnapshot(), isNull);
    final session = await vault.create(_pin, initial: const []);
    await lock.writeSnapshot(_b(7, 8));
    session.close();
    expect(await lock.readSnapshot(), _b(7, 8));
    await lock.writeSnapshot(_b(1));
    expect(await lock.readSnapshot(), _b(1));
    await lock.deleteSnapshot();
    expect(await lock.readSnapshot(), isNull);
    await lock.deleteSnapshot();
  });

  test('applyMigration writes the ops and the schema together', () async {
    final session = await vault.create(_pin, initial: [Put('a', _b(1)), Put('b', _b(2))]);
    await lock.applyMigration([Put('a', _b(9)), Del('b'), Put('c', _b(7))], schema: _b(50));
    expect(await lock.readSchema(), _b(50));
    expect(await session.kv.keys(), ['a', 'c']);
    expect(await session.kv.get('a'), _b(9));
    session.close();
  });

  test('applyMigration needs the open session and changes nothing when locked', () async {
    final session = await vault.create(_pin, initial: [Put('a', _b(1))]);
    session.close();
    await _expectFailure(() => lock.applyMigration([Put('a', _b(9))], schema: _b(50)), StorageFailure.unavailable);
    expect(await lock.readSchema(), encodeRecord('meta:schema', domainSchema));
    final again = await vault.unlock(_pin);
    expect(await again.kv.get('a'), _b(1));
    again.close();
  });

  test('physical ciphertext survives a stopped migration and a new unlock', () async {
    const old = <String, List<int>>{
      'private-empty': [],
      'private-one': [17],
      'private-two': [17, 18],
      'private-three': [17, 18, 19],
    };
    final session = await vault.create(
      _pin,
      initial: [for (final entry in old.entries) Put(entry.key, Uint8List.fromList(entry.value))],
    );
    final captured = await lock.captureSnapshot(old.keys.toList());
    expect(captured.length, old.length);
    expect(captured.keys.toSet().intersection(old.keys.toSet()), isEmpty);
    expect(captured.values.map((bytes) => bytes.length).toSet().intersection({0, 1, 2, 3}), isEmpty);
    final snapshot = encodeRecord('meta:snapshot', {
      'from': 1,
      'count': captured.length,
      'sha256': snapshotDigest(captured),
      'keys': captured,
    });
    await lock.writeSnapshot(snapshot);
    await lock.applyMigration([Put('private-empty', _b(7))], schema: encodeRecord('meta:schema', 2));
    session.close();
    expect(await lock.readSnapshot(), snapshot);
    await _expectFailure(() async => lock.openSnapshot(captured), StorageFailure.unavailable);

    final reopened = await vault.unlock(_pin);
    expect(await lock.openSnapshot(captured), old);
    expect(await reopened.kv.get('private-empty'), _b(7));
    await lock.restoreSnapshot(captured, const [], schema: encodeRecord('meta:schema', 1));
    expect(await lock.captureSnapshot(old.keys.toList()), captured);
    reopened.close();
  });

  test('wipe removes the meta entries', () async {
    final session = await vault.create(_pin, initial: const []);
    await lock.writeSnapshot(_b(1));
    await lock.applyMigration(const [], schema: _b(2));
    session.close();
    await vault.wipe();
    expect(await lock.readSnapshot(), isNull);
    expect(await lock.readSchema(), isNull);
  });
}
