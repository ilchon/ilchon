import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/session_image.dart';
import 'package:ilchon_web/adapters/session_messaging.dart';
import 'package:test/test.dart';

void main() {
  final driver = Platform.environment['MC21_RECLAIM_DRIVER'];
  final legacy = Platform.environment['MDK_LEGACY_SESSION_GZIP'];
  // These run the real Wasm facade. Missing inputs fail this suite instead of skipping it.
  final missing = [
    for (final name in ['MDK_FACADE_DIST', 'MDK_TEST_SIGNER', 'MDK_LEGACY_SESSION_GZIP', 'MC21_RECLAIM_DRIVER'])
      if (Platform.environment[name]?.isNotEmpty != true) name,
  ];
  setUpAll(() {
    if (missing.isNotEmpty) {
      fail(
        'Set ${missing.join(', ')}: a facade dist, its test signer, a legacy B image with acknowledged inbox rows '
        'and the reclaim driver.',
      );
    }
  });
  test('old SQLite image survives a rejected cleanup and reopens with the same stored bytes', () async {
    final temp = await Directory.systemTemp.createTemp('session-open-');
    addTearDown(() => temp.delete(recursive: true));
    final copy = File('${temp.path}/working.sqlite');
    final saved = await File(legacy!).readAsBytes();
    final kv = MemorySecureKv();
    await kv.write([Put(SessionImageStore.imageKey, saved)]);
    String? reply;
    Future<void> attempt(String fault) async {
      reply = null;
      await openSessionImage(
        store: kv,
        prepare: (_) async {},
        decompress: (bytes) async => Uint8List.fromList(gzip.decode(bytes)),
        open: (image, rejected) async {
          await copy.writeAsBytes(image!);
          final run = await Process.run('node', ['test/adapters/open_image.mjs', copy.path, fault]);
          if (run.exitCode != 0) throw StateError('${run.stderr}');
          reply = (run.stdout as String).trim();
          if (reply != 'opened') {
            rejected(reply!);
            throw StateError('facade rejected open');
          }
        },
      );
    }

    Matcher failure(NetFailure kind) =>
        throwsA(isA<SessionMessagingFailure>().having((e) => e.failure, 'failure', kind));
    await expectLater(attempt('cleanup'), failure(NetFailure.storageUnavailable));
    expect(reply, 'storage_unavailable');
    expect(await kv.get(SessionImageStore.imageKey), saved);
    await attempt('retry');
    expect(reply, 'opened');
    await expectLater(attempt('unknown'), failure(NetFailure.storageCorrupt));
    expect(reply, 'id');
    expect(kv.writeLog, hasLength(1));
    await kv.write([Put(SessionImageStore.imageKey, Uint8List.fromList(gzip.encode(List.filled(4096, 0xff))))]);
    await expectLater(attempt('corrupt'), failure(NetFailure.storageCorrupt));
    expect(reply, 'storage_corrupt');
    expect(kv.wipeCalls, 0);
  });

  test('Wasm reclaim retries through the Dart host and leaves the last successful save durable', () async {
    final kv = MemorySecureKv();
    final images = SessionImageStore(
      store: () => kv,
      verifyHeld: () async => true,
      compress: (raw) async => Uint8List.fromList(gzip.encode(raw)),
      entropy: SeededEntropy('wasm-host'),
    );
    final node = await Process.start('node', [driver!, '--dart-host']);
    addTearDown(node.kill);
    final errors = node.stderr.transform(utf8.decoder).join();
    final transcript = <String>[];
    final slot = 'ab' * 32;
    await for (final line in node.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
      final request = jsonDecode(line) as Map<String, Object?>;
      final op = request['op']! as String;
      final input = jsonDecode(request['input']! as String) as String;
      final previousImage = await kv.get(SessionImageStore.imageKey);
      final token = images.token;
      String reply;
      try {
        reply = await images.persist(op, input, slot, token);
      } on StorageException catch (error) {
        expect(error.failure, StorageFailure.quota);
        reply = 'quota';
      }
      if (reply == 'null') {
        expect(gzip.decode((await kv.get(SessionImageStore.imageKey))!), base64Decode(input));
        expect(images.token, isNot(equals(token)));
      } else {
        expect(await kv.get(SessionImageStore.imageKey), previousImage);
        expect(images.token, token);
      }
      expect(await kv.get(wtokenKey), images.token);
      expect(utf8.decode((await kv.get(SessionImageStore.slotKey))!), slot);
      transcript.add('$op=$reply');
      node.stdin.writeln(jsonEncode(reply));
    }
    expect(await node.exitCode, 0, reason: await errors);
    expect(transcript, [
      'persist=null',
      'persist_or_reclaim="reclaim"',
      'persist=null',
      'persist_or_reclaim="reclaim"',
      'persist=quota',
    ]);
    expect(kv.writeLog, hasLength(2));
  });
}
