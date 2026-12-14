@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/adapters/core_js/core_js_private_record_store.dart';
import 'package:ilchon_web/adapters/core_js/core_js_profile_vault.dart';
import 'package:web/web.dart' as web;

JSObject _envelope({Object? value, String? code}) =>
    <String, Object?>{'ok': code == null, if (code == null) 'value': value else 'code': code}.jsify()! as JSObject;

Matcher _failure(RecordFailure failure) =>
    throwsA(isA<RecordStoreException>().having((error) => error.failure, 'failure', failure));

Future<void> _loadScript(String path) {
  final loaded = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = path
    ..onload = ((web.Event _) => loaded.complete()).toJS
    ..onerror = ((web.Event _) => loaded.completeError(StateError('missing test script: $path'))).toJS;
  web.document.head!.append(script);
  return loaded.future;
}

void main() {
  late JSObject api;
  late PrivateRecordStore store;

  setUp(() {
    api = JSObject();
    api.setProperty(
      'deriveIdentity'.toJS,
      ((JSString words) => Future.value(_envelope(value: '{"handle":"temporary","pubkey":"public"}')).toJS).toJS,
    );
    api.setProperty('forgetIdentity'.toJS, ((JSString handle) => Future.value(_envelope()).toJS).toJS);
    store = CoreJsPrivateRecordStore(CoreJsBindings.fromApi(api));
  });

  test('fetchRecords success preserves answered-empty, unanswered and decrypted bytes with Unix seconds', () async {
    api.setProperty(
      'fetchRecords'.toJS,
      (() => Future.value(
        _envelope(
          value: jsonEncode([
            {'url': 'wss://one', 'answered': true, 'body': 'AP8B', 'created_at': 123},
            {'url': 'wss://two', 'answered': true, 'body': null, 'created_at': null},
            {'url': 'wss://three', 'answered': false, 'body': null, 'created_at': null},
          ]),
        ),
      ).toJS).toJS,
    );
    final copies = await store.fetchRecords();
    expect(copies.map((copy) => (copy.url, copy.answered, copy.createdAtS)), [
      ('wss://one', true, 123),
      ('wss://two', true, null),
      ('wss://three', false, null),
    ]);
    expect(copies.first.body, [0, 255, 1]);
    expect(copies.skip(1).map((copy) => copy.body), [null, null]);
  });

  for (final (code, failure) in [
    ('not-allowed', RecordFailure.notAllowed),
    ('crypto-failed', RecordFailure.cryptoFailed),
  ]) {
    test('fetchRecords $code envelope becomes $failure', () async {
      api.setProperty('fetchRecords'.toJS, (() => Future.value(_envelope(code: code)).toJS).toJS);
      await expectLater(store.fetchRecords(), _failure(failure));
    });
  }

  test('fetchRecordsFor uses only the temporary handle and decodes body or null', () async {
    final identity = await store.deriveRecordIdentity('recovery words');
    String? sent;
    const body = 'AP8B';
    api.setProperty(
      'fetchRecordsFor'.toJS,
      ((JSString handle) {
        sent = handle.toDart;
        return Future.value(_envelope(value: jsonEncode({'body': body}))).toJS;
      }).toJS,
    );
    expect(await store.fetchRecordsFor(identity), [0, 255, 1]);
    expect(sent, 'temporary');
    api.setProperty(
      'fetchRecordsFor'.toJS,
      ((JSString handle) => Future.value(_envelope(value: '{"body":null}')).toJS).toJS,
    );
    expect(await store.fetchRecordsFor(identity), isNull);
  });

  test('fetchRecords and fetchRecordsFor accept unpadded base64url with partial final blocks', () async {
    final identity = await store.deriveRecordIdentity('words');
    for (final (body, bytes) in [
      ('AA', [0]),
      ('AP8', [0, 255]),
    ]) {
      api.setProperty(
        'fetchRecords'.toJS,
        (() => Future.value(
          _envelope(
            value: jsonEncode([
              {'url': 'wss://one', 'answered': true, 'body': body, 'created_at': 123},
            ]),
          ),
        ).toJS).toJS,
      );
      api.setProperty(
        'fetchRecordsFor'.toJS,
        ((JSString handle) => Future.value(_envelope(value: jsonEncode({'body': body}))).toJS).toJS,
      );
      expect((await store.fetchRecords()).single.body, bytes);
      expect(await store.fetchRecordsFor(identity), bytes);
    }
  });

  for (final (code, failure) in [
    ('bad-input', RecordFailure.notAllowed),
    ('network', RecordFailure.network),
    ('corrupt', RecordFailure.corrupt),
  ]) {
    test('fetchRecordsFor $code envelope becomes $failure', () async {
      final identity = await store.deriveRecordIdentity('words');
      api.setProperty('fetchRecordsFor'.toJS, ((JSString handle) => Future.value(_envelope(code: code)).toJS).toJS);
      await expectLater(store.fetchRecordsFor(identity), _failure(failure));
    });
  }

  test('publishRecords snapshots bytes and targets at call time and returns only acknowledged URLs', () async {
    final reply = Completer<JSObject>();
    late (String, int, String) sent;
    api.setProperty(
      'publishRecords'.toJS,
      ((JSString payload, JSNumber createdAt, JSString to) {
        sent = (payload.toDart, createdAt.toDartInt, to.toDart);
        return reply.future.toJS;
      }).toJS,
    );
    final payload = Uint8List.fromList([0, 255, 1]);
    final targets = {'wss://one', 'wss://two'};
    final pending = store.publishRecords(payload, 123, targets);
    payload.fillRange(0, payload.length, 9);
    targets.clear();
    reply.complete(_envelope(value: '["wss://two"]'));
    expect(await pending, {'wss://two'});
    expect(sent, ('AP8B', 123, '["wss://one","wss://two"]'));
  });

  for (final (code, failure) in [
    ('bad-input', RecordFailure.notAllowed),
    ('not-allowed', RecordFailure.notAllowed),
    ('record-too-large', RecordFailure.tooLarge),
    ('stale-record', RecordFailure.staleRecord),
    ('crypto-failed', RecordFailure.cryptoFailed),
  ]) {
    test('publishRecords $code envelope becomes $failure', () async {
      api.setProperty(
        'publishRecords'.toJS,
        ((JSString payload, JSNumber at, JSString to) => Future.value(_envelope(code: code)).toJS).toJS,
      );
      await expectLater(store.publishRecords(Uint8List(32768), 123, {}), _failure(failure));
    });
  }

  test('temporary identity forget calls JS once, refuses later lookup and refuses foreign identities', () async {
    final forgotten = <String>[];
    api.setProperty(
      'forgetIdentity'.toJS,
      ((JSString handle) {
        forgotten.add(handle.toDart);
        return Future.value(_envelope()).toJS;
      }).toJS,
    );
    final identity = await store.deriveRecordIdentity('words');
    await Future.wait([identity.forget(), identity.forget()]);
    expect(forgotten, ['temporary']);
    await expectLater(store.fetchRecordsFor(identity), _failure(RecordFailure.notAllowed));
    final other = CoreJsPrivateRecordStore(CoreJsBindings.fromApi(api));
    final foreign = await other.deriveRecordIdentity('words');
    await expectLater(store.fetchRecordsFor(foreign), _failure(RecordFailure.notAllowed));
    await foreign.forget();
  });

  for (final code in ['bad-input', 'crypto-failed']) {
    test('deriveRecordIdentity maps $code without leaking JS details', () async {
      api.setProperty('deriveIdentity'.toJS, ((JSString words) => Future.value(_envelope(code: code)).toJS).toJS);
      await expectLater(
        store.deriveRecordIdentity('words'),
        _failure(code == 'bad-input' ? RecordFailure.notAllowed : RecordFailure.cryptoFailed),
      );
    });
  }

  test('malformed success, unknown errors and rejected Promises fail closed', () async {
    for (final value in [
      '{}',
      '[{"url":"x","answered":true}]',
      '[{"url":"x","answered":true,"body":"!","created_at":1}]',
    ]) {
      api.setProperty('fetchRecords'.toJS, (() => Future.value(_envelope(value: value)).toJS).toJS);
      await expectLater(store.fetchRecords(), _failure(RecordFailure.cryptoFailed));
    }
    final identity = await store.deriveRecordIdentity('words');
    api.setProperty('fetchRecordsFor'.toJS, ((JSString handle) => Future.value(_envelope(value: '{}')).toJS).toJS);
    await expectLater(store.fetchRecordsFor(identity), _failure(RecordFailure.cryptoFailed));
    api.setProperty('fetchRecords'.toJS, (() => Future.value(_envelope(code: 'unexpected')).toJS).toJS);
    await expectLater(store.fetchRecords(), _failure(RecordFailure.cryptoFailed));
    api.setProperty('fetchRecords'.toJS, (() => Future<JSObject>.error(StateError('platform')).toJS).toJS);
    await expectLater(store.fetchRecords(), _failure(RecordFailure.cryptoFailed));
  });

  test('real core_js refuses locked reads, malformed publish and forgotten recovery handles', () async {
    final loaded = Completer<void>();
    final script = web.HTMLScriptElement()
      ..src = '/core_js.js'
      ..onload = ((web.Event _) => loaded.complete()).toJS
      ..onerror = ((web.Event _) => loaded.completeError(StateError('missing core_js bundle'))).toJS;
    web.document.head!.append(script);
    await loaded.future;
    final bindings = (await CoreJsBindings.load() as CoreJsOk<CoreJsBindings>).value;
    final real = CoreJsPrivateRecordStore(bindings);
    await expectLater(real.fetchRecords(), _failure(RecordFailure.notAllowed));
    await expectLater(real.publishRecords(Uint8List(32769), 123, {}), _failure(RecordFailure.tooLarge));
    final identity = await real.deriveRecordIdentity(
      'leader monkey parrot ring guide accident before fence cannon height naive bean',
    );
    await identity.forget();
    await expectLater(real.fetchRecordsFor(identity), _failure(RecordFailure.notAllowed));
  });

  test('real core_js list round trip publishes, decrypts and recovers through the Dart port', () async {
    await _loadScript('/core_js.js');
    await _loadScript('/test_realtime/support/record_relay.js');
    final relay = globalContext.getProperty<JSObject>('u7aRecordRelay'.toJS);
    addTearDown(() => relay.callMethodVarArgs<JSAny?>('restore'.toJS, []));
    final bindings = (await CoreJsBindings.load() as CoreJsOk<CoreJsBindings>).value;
    final vault = CoreJsProfileVault(bindings);
    await vault.wipe();
    addTearDown(vault.wipe);
    const words = 'leader monkey parrot ring guide accident before fence cannon height naive bean';
    const pubkey = 'd13ce3936b2f4925c59422feaff22eda09467fe1fe706699bb443f2c893a22fb';
    final session = await vault.create(
      '135790',
      initial: [
        Put(
          'id:record',
          Uint8List.fromList(utf8.encode(jsonEncode({'words': words, 'pubkey': pubkey, 'createdAtS': 1767225600}))),
        ),
      ],
    );
    final real = CoreJsPrivateRecordStore(bindings);
    final empty = await real.fetchRecords();
    expect(empty, hasLength(4));
    expect(empty.every((copy) => copy.answered && copy.body == null), isTrue);
    final to = empty.map((copy) => copy.url).toSet();
    final payload = Uint8List(32768)..fillRange(0, 32768, 0x20);
    final json = utf8.encode('{"peers":[]}');
    payload.setRange(0, json.length, json);
    expect(await real.publishRecords(payload, 1767225600, to), to);
    final copies = await real.fetchRecords();
    for (final copy in copies) {
      expect(copy.answered, isTrue);
      expect(copy.createdAtS, 1767225600);
      expect(copy.body, payload);
    }
    await expectLater(real.publishRecords(payload, 1767225600, to), _failure(RecordFailure.staleRecord));
    final identity = await real.deriveRecordIdentity(words);
    expect(await real.fetchRecordsFor(identity), payload);
    session.close();
    await expectLater(real.fetchRecordsFor(identity), _failure(RecordFailure.notAllowed));
    await expectLater(identity.forget(), _failure(RecordFailure.notAllowed));
    final recovery = await real.deriveRecordIdentity(words);
    expect(await real.fetchRecordsFor(recovery), payload);
    relay.setProperty('available'.toJS, false.toJS);
    await expectLater(real.fetchRecordsFor(recovery), _failure(RecordFailure.network));
    await recovery.forget();
  });

  test('BackupFileCodec exportBackupFile, openBackupFile and openBackupFileFor work and map failures', () async {
    await _loadScript('/core_js.js');
    final bindings = (await CoreJsBindings.load() as CoreJsOk<CoreJsBindings>).value;
    final vault = CoreJsProfileVault(bindings);
    await vault.wipe();
    addTearDown(vault.wipe);

    const words = 'leader monkey parrot ring guide accident before fence cannon height naive bean';
    const otherWords = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
    const pubkey = 'd13ce3936b2f4925c59422feaff22eda09467fe1fe706699bb443f2c893a22fb';

    final real = CoreJsPrivateRecordStore(bindings);
    final payload = Uint8List(32768)..fillRange(0, 32768, 0x20);
    final json = utf8.encode('{"v":1,"c":[],"d":[]}');
    payload.setRange(0, json.length, json);

    // Locked session denies export/open.
    await expectLater(real.exportBackupFile(payload, 1767225600), _failure(RecordFailure.notAllowed));
    await expectLater(real.openBackupFile('{}'), _failure(RecordFailure.notAllowed));

    final session = await vault.create(
      '135790',
      initial: [
        Put(
          'id:record',
          Uint8List.fromList(utf8.encode(jsonEncode({'words': words, 'pubkey': pubkey, 'createdAtS': 1767225600}))),
        ),
      ],
    );
    final sealed = await real.exportBackupFile(payload, 1767225600);
    expect(await real.openBackupFile(sealed), payload);
    await expectLater(real.openBackupFile('{"v":1}'), _failure(RecordFailure.corrupt));
    await expectLater(real.exportBackupFile(Uint8List(32769), 1767225600), _failure(RecordFailure.tooLarge));

    final idSame = await real.deriveRecordIdentity(words);
    final idOther = await real.deriveRecordIdentity(otherWords);
    expect(await real.openBackupFileFor(idSame, sealed), payload);
    await expectLater(real.openBackupFileFor(idOther, sealed), _failure(RecordFailure.corrupt));

    await idSame.forget();
    await idOther.forget();
    await expectLater(real.openBackupFileFor(idSame, sealed), _failure(RecordFailure.notAllowed));
    session.close();
  });
}
