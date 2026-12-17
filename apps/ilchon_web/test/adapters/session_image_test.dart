import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/session_image.dart';
import 'package:test/test.dart';

void main() {
  final previous = base64Encode([1, 2]);
  final compact = base64Encode([3, 4]);
  String incompressibleImage() {
    final random = Random(21);
    final raw = Uint8List(8 * 1024 * 1024 + 4096);
    for (var i = 0; i < raw.length; i++) {
      raw[i] = random.nextInt(256);
    }
    return base64Encode(raw);
  }

  late final oversized = incompressibleImage();
  late SessionImageStore images;
  late MemorySecureKv kv;
  late Uint8List previousToken;

  Future<String> attempt(String operation, String image, String slot) =>
      images.persist(operation, image, slot, images.token);

  Future<void> expectStored(String image, String slot, Uint8List token) async {
    expect(gzip.decode((await kv.get('mdk/session/image'))!), base64Decode(image));
    expect(utf8.decode((await kv.get('mdk/session/slot'))!), slot);
    expect(await kv.get(wtokenKey), token);
  }

  setUp(() async {
    kv = MemorySecureKv();
    images = SessionImageStore(
      store: () => kv,
      verifyHeld: () async => true,
      compress: (raw) async => Uint8List.fromList(gzip.encode(raw)),
      entropy: SeededEntropy('image'),
    );
    await attempt('persist', previous, 'previous');
    previousToken = images.token!;
  });

  test('the reclaimed retry replaces image, slot and token in one write', () async {
    expect(await attempt('persist_or_reclaim', oversized, 'new'), '"reclaim"');
    await expectStored(previous, 'previous', previousToken);
    expect(kv.writeLog, hasLength(1));
    expect(await attempt('persist', compact, 'new'), 'null');
    expect(images.token, isNot(equals(previousToken)));
    await expectStored(compact, 'new', images.token!);
    expect(kv.writeLog, hasLength(2));
    expect(kv.writeLog.last, ['mdk/session/image', 'mdk/session/slot', wtokenKey]);
  });

  test('an oversized retry leaves the previous image, slot and token current', () async {
    expect(await attempt('persist_or_reclaim', oversized, 'new'), '"reclaim"');
    await expectLater(
      attempt('persist', oversized, 'new'),
      throwsA(isA<StorageException>().having((e) => e.failure, 'failure', StorageFailure.quota)),
    );
    await expectStored(previous, 'previous', previousToken);
    expect(images.token, previousToken);
    expect(kv.writeLog, hasLength(1));
  });

  test('a reclaimed retry loses CAS when a different writer owns the latest image', () async {
    expect(await attempt('persist_or_reclaim', oversized, 'new'), '"reclaim"');
    final otherToken = Uint8List(32);
    await kv.write([
      Put('mdk/session/image', Uint8List.fromList(gzip.encode([5]))),
      Put('mdk/session/slot', Uint8List.fromList(utf8.encode('other'))),
      Put(wtokenKey, otherToken),
    ], expect: previousToken);
    await expectLater(
      attempt('persist', compact, 'new'),
      throwsA(isA<StorageException>().having((e) => e.failure, 'failure', StorageFailure.reloadRequired)),
    );
    await expectStored(base64Encode([5]), 'other', otherToken);
    expect(images.token, previousToken);
    expect(kv.writeLog, hasLength(2));
  });
}
