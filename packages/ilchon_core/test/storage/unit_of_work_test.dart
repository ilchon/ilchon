@Tags(['web'])
library;

import 'dart:convert';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

void main() {
  test('applies queued operations in order in one write', () async {
    final kv = MemorySecureKv();
    final result = await UnitOfWork(kv).run<int>((batch) async {
      batch.put('remove:prefix', 'temporary');
      batch.addAll([Put('remove:one', utf8.encode('temporary'))]);
      batch.delete('remove:one');
      batch.deletePrefix('remove:');
      batch.put('keep:first', '가');
      batch.put('keep:second', 'second');
      return 42;
    });

    expect(result, const Ok<int, StorageFailure>(42));
    expect(await kv.keys(), ['keep:first', 'keep:second']);
    expect(utf8.decode((await kv.get('keep:first'))!), '가');
    expect(kv.writeLog, [
      ['remove:prefix', 'remove:one', 'remove:one', 'remove:prefix', 'keep:first', 'keep:second'],
    ]);
  });

  test('a storage failure after one operation leaves the previous contents intact', () async {
    final kv = MemorySecureKv();
    final work = UnitOfWork(kv);
    await work.run<void>((batch) => batch.put('existing', 'previous'));
    kv.failNextWrite(afterOps: 1, failure: StorageFailure.quota);
    final result = await work.run<void>((batch) {
      batch.delete('existing');
      batch.put('new', 'replacement');
    });

    expect(result, const Err<void, StorageFailure>(StorageFailure.quota));
    expect(await kv.keys(), ['existing']);
    expect(utf8.decode((await kv.get('existing'))!), 'previous');
    expect(kv.writeLog, hasLength(1));
  });

  test('empty work succeeds without attempting the pending failing write', () async {
    final kv = MemorySecureKv()..failNextWrite();
    final work = UnitOfWork(kv);
    expect(await work.run<String>((_) => 'value'), const Ok<String, StorageFailure>('value'));
    expect(
      await work.run<void>((batch) => batch.put('key', 'value')),
      const Err<void, StorageFailure>(StorageFailure.unavailable),
    );
    expect(kv.writeLog, isEmpty);
  });

  test('an action that fails after staging writes leaves storage untouched', () async {
    final kv = MemorySecureKv();
    final result = await UnitOfWork(kv).run<int>((batch) {
      batch.put('key', 'value');
      throw const StorageException(StorageFailure.locked);
    });

    expect(result, const Err<int, StorageFailure>(StorageFailure.locked));
    expect(await kv.keys(), isEmpty);
  });
}
