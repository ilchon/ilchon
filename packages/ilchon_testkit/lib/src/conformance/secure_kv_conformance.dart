import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

/// What a store under test must offer besides [SecureKv] itself, so the same cases run on every
/// implementation.
abstract interface class SecureKvSubject implements SecureKv {
  /// Makes [get] of [key] fail with [StorageFailure.damaged], as a failed ciphertext authentication would.
  void damage(String key);

  /// Makes the next [write] fail after [afterOps] of its ops were applied, leaving nothing stored.
  void failNextWrite({int afterOps});

  /// Holds all later calls until the returned function is called.
  void Function() stall();

  /// Locks the profile.
  void lock();

  /// Whether the profile is currently locked.
  bool get locked;

  /// Unlocks the profile for inspection after [wipe].
  void unlock();

  /// Removes every key, also while locked, as wiping the whole profile does to this store.
  ///
  /// [SecureKv] itself has no wipe: only the profile wipe, which also removes the lock record and the
  /// plain `meta:` keys, empties the store.
  Future<void> wipe();
}

Uint8List _b(int a, [int b = 0]) => Uint8List.fromList([a, b]);

/// Registers the cases every [SecureKv] must pass. [create] makes a new empty store for each case.
void secureKvConformance(
  SecureKvSubject Function() create, {
  required void Function(String, Future<void> Function()) test,
  required void Function(Object? actual, Object? matcher, {String? reason}) expect,
  required Future<void> Function(Future<void> Function(), StorageFailure) expectFailure,
}) {
  Future<void> seed(SecureKv kv, Map<String, int> values) =>
      kv.write([for (final e in values.entries) Put(e.key, _b(e.value))]);

  test('KV-1 order', () async {
    final kv = create();
    await seed(kv, {
      'rel:c:b': 1,
      'ch:a': 2,
      'rel:c:a': 3,
      'Z': 4,
      'rel:codes': 5,
      'é': 6,
      'rel:c:\uE000': 7,
      'rel:c:\u{10000}': 8,
    });
    const contacts = ['rel:c:a', 'rel:c:b', 'rel:c:\u{10000}', 'rel:c:\uE000'];
    expect(await kv.keys(), ['Z', 'ch:a', ...contacts, 'rel:codes', 'é']);
    expect(await kv.keys(prefix: 'rel:c:'), contacts);
    expect(await kv.keys(prefix: 'nothing'), <String>[]);
  });

  test('KV-2 atomic batch', () async {
    final kv = create();
    await seed(kv, {'a': 1, 'b': 2, 'p:x': 3});
    final ops = [Put('a', _b(9)), Del('b'), DelPrefix('p:'), Put('c', _b(7))];
    for (var afterOps = 0; afterOps <= ops.length; afterOps++) {
      kv.failNextWrite(afterOps: afterOps);
      await expectFailure(() => kv.write(ops), StorageFailure.unavailable);
      expect(await kv.keys(), ['a', 'b', 'p:x'], reason: 'failing after $afterOps ops stores nothing');
      expect(await kv.get('a'), _b(1));
      expect(await kv.get('b'), _b(2));
      expect(await kv.get('p:x'), _b(3));
      expect(await kv.get('c'), null);
    }
    await kv.write(ops);
    expect(await kv.keys(), ['a', 'c'], reason: 'the next write is not affected');
    expect(await kv.get('a'), _b(9));
    expect(await kv.get('c'), _b(7));
  });

  test('KV-3 call order', () async {
    final kv = create();
    final release = kv.stall();
    final first = kv.write([Put('a', _b(1))]);
    final read = kv.get('a');
    final listing = kv.keys();
    final second = kv.write([Put('a', _b(2)), Put('b', _b(3))]);
    release();
    await first;
    await second;
    expect(await read, _b(1), reason: 'the read sees the first write before the second takes effect');
    expect(await listing, ['a']);
    expect(await kv.get('a'), _b(2), reason: 'the later write wins');
    expect(await kv.keys(), ['a', 'b']);
  });

  test('KV-4 prefix delete', () async {
    final kv = create();
    await seed(kv, {'rel:c:a': 1, 'rel:c:b': 2, 'rel:t:a': 3, 'rel': 4, 'ch:a': 5});
    kv.failNextWrite(afterOps: 1);
    await expectFailure(() => kv.write([DelPrefix('rel:c:'), Put('z', _b(9))]), StorageFailure.unavailable);
    expect(await kv.get('rel:c:a'), _b(1));
    expect(await kv.get('rel:c:b'), _b(2));
    expect(await kv.get('z'), null);
    await kv.write([DelPrefix('rel:c:')]);
    expect(await kv.keys(), ['ch:a', 'rel', 'rel:t:a']);
    expect(await kv.get('rel:c:a'), null);
    expect(await kv.get('rel:c:b'), null);
    expect(await kv.get('rel:t:a'), _b(3));
    await kv.write([Put('rel:c:z', _b(1)), DelPrefix('rel:'), Put('rel:c:y', _b(2))]);
    expect(await kv.keys(), ['ch:a', 'rel', 'rel:c:y'], reason: 'ops apply in the order given');
    await kv.write([DelPrefix('')]);
    expect(await kv.keys(), <String>[]);
  });

  test('KV-5 locked delete', () async {
    final kv = create();
    await seed(kv, {'a': 1, 'b': 2});
    kv.lock();
    expect(kv.locked, true);
    await kv.wipe();
    expect(await kv.keys(), <String>[]);
    kv.unlock();
    expect(await kv.get('a'), null);
    expect(await kv.get('b'), null);
  });

  test('KV-6 corrupt read reported', () async {
    final kv = create();
    await seed(kv, {'a': 1, 'b': 2});
    kv.damage('a');
    await expectFailure(() => kv.get('a'), StorageFailure.damaged);
    expect(await kv.get('b'), _b(2), reason: 'only that key is damaged');
    await kv.write([Put('a', _b(3))]);
    expect(await kv.get('a'), _b(3));
  });

  test('KV-7 compare before write', () async {
    final kv = create();
    await expectFailure(() => kv.write([Put('a', _b(1))], expect: _b(1)), StorageFailure.reloadRequired);
    expect(await kv.keys(), <String>[], reason: 'a missing token with an expectation writes nothing');
    await kv.write([Put(wtokenKey, _b(1)), Put('a', _b(2))]);
    final ops = [Put('a', _b(9)), Put(wtokenKey, _b(5))];
    for (final different in [
      _b(1, 1),
      Uint8List.fromList([1]),
    ]) {
      await expectFailure(() => kv.write(ops, expect: different), StorageFailure.reloadRequired);
      expect(await kv.get('a'), _b(2));
      expect(await kv.get(wtokenKey), _b(1));
    }

    final release = kv.stall();
    final first = kv.write(ops, expect: _b(1));
    final stale = expectFailure(
      () => kv.write([Put('a', _b(3)), Put('wrong', _b(4))], expect: _b(1)),
      StorageFailure.reloadRequired,
    );
    release();
    await first;
    await stale;
    expect(await kv.get('a'), _b(9));
    expect(await kv.get(wtokenKey), _b(5));
    expect(await kv.get('wrong'), null);
    expect(await kv.keys(), ['a', wtokenKey]);
    await kv.write([Put('b', _b(2))]);
    expect(await kv.get('b'), _b(2), reason: 'no expectation, no comparison');
  });
}
