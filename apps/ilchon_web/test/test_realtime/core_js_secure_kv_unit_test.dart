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
import 'package:ilchon_web/adapters/core_js/core_js_secure_kv.dart';

JSObject _okEnvelope(JSAny? value) {
  final obj = JSObject();
  obj.setProperty('ok'.toJS, true.toJS);
  obj.setProperty('value'.toJS, value);
  return obj;
}

JSObject _failEnvelope(String code) {
  final obj = JSObject();
  obj.setProperty('ok'.toJS, false.toJS);
  obj.setProperty('code'.toJS, code.toJS);
  return obj;
}

Future<void> _expectFailure(Future<void> Function() action, StorageFailure expected) async {
  try {
    await action();
    fail('expected StorageException(${expected.code})');
  } on StorageException catch (error) {
    expect(error.failure, expected);
  }
}

void main() {
  test('subscribeQr stop function swallows exceptions and can be called twice', () {
    var calls = 0;
    final api = JSObject();
    api.setProperty(
      'subscribe'.toJS,
      ((JSString kind, JSFunction cb) {
        void stop() {
          calls++;
          throw StateError('stop boom');
        }

        return _okEnvelope(stop.toJS);
      }).toJS,
    );

    final bindings = CoreJsBindings.fromApi(api);
    final subscribed = bindings.subscribeQr((_) {});
    expect(subscribed, isA<CoreJsOk<void Function()>>());
    final stop = (subscribed as CoreJsOk<void Function()>).value;

    expect(stop, returnsNormally);
    expect(stop, returnsNormally);
    expect(calls, 2);
  });

  test('CoreJsSecureKv maps every CoreJsErrorCode to the expected StorageFailure', () async {
    late String wireCode;
    final api = JSObject();
    api.setProperty('kvGet'.toJS, ((JSString table, JSString key) => Future.value(_failEnvelope(wireCode)).toJS).toJS);
    api.setProperty(
      'kvKeys'.toJS,
      ((JSString table, JSString prefix) => Future.value(_failEnvelope(wireCode)).toJS).toJS,
    );
    api.setProperty(
      'kvWrite'.toJS,
      ((JSString table, JSString batch) => Future.value(_failEnvelope(wireCode)).toJS).toJS,
    );

    final kv = CoreJsSecureKv(CoreJsBindings.fromApi(api), 'table-1');

    for (final code in CoreJsErrorCode.values) {
      wireCode = code.wire;
      final expected = switch (code) {
        CoreJsErrorCode.storageDamaged => StorageFailure.damaged,
        CoreJsErrorCode.storageQuota => StorageFailure.quota,
        CoreJsErrorCode.reloadRequired => StorageFailure.reloadRequired,
        _ => StorageFailure.unavailable,
      };
      expect(expected, isNot(StorageFailure.locked));
      await _expectFailure(() => kv.get('k'), expected);
      await _expectFailure(() => kv.keys(prefix: 'p'), expected);
      await _expectFailure(() => kv.write([Del('k')]), expected);
    }

    wireCode = 'not-a-real-code';
    await _expectFailure(() => kv.get('k'), StorageFailure.unavailable);
    await _expectFailure(() => kv.keys(), StorageFailure.unavailable);
    await _expectFailure(() => kv.write([]), StorageFailure.unavailable);
  });

  test('CoreJsSecureKv.write builds unpadded base64url batch JSON preserving op order and expect', () async {
    final calls = <(String, String)>[];
    final api = JSObject();
    api.setProperty(
      'kvWrite'.toJS,
      ((JSString table, JSString batch) {
        calls.add((table.toDart, batch.toDart));
        return Future.value(_okEnvelope(null)).toJS;
      }).toJS,
    );

    final kv = CoreJsSecureKv(CoreJsBindings.fromApi(api), 'tbl-42');

    await kv.write([
      Put('empty', Uint8List(0)),
      Put('one', Uint8List.fromList([1])),
      Put('urlchars', Uint8List.fromList([0xfb, 0xff])),
      Put('three', Uint8List.fromList([1, 2, 3])),
      Del('gone'),
      DelPrefix('rel:'),
      Put('after', Uint8List.fromList([0x00, 0xff])),
    ]);

    expect(calls, hasLength(1));
    expect(calls.single.$1, 'tbl-42');
    expect(calls.single.$2.contains('='), isFalse);
    expect(jsonDecode(calls.single.$2), {
      'ops': [
        {'op': 'put', 'key': 'empty', 'value': ''},
        {'op': 'put', 'key': 'one', 'value': 'AQ'},
        {'op': 'put', 'key': 'urlchars', 'value': '-_8'},
        {'op': 'put', 'key': 'three', 'value': 'AQID'},
        {'op': 'del', 'key': 'gone'},
        {'op': 'delPrefix', 'prefix': 'rel:'},
        {'op': 'put', 'key': 'after', 'value': 'AP8'},
      ],
      'expect': null,
    });

    await kv.write([
      Put(wtokenKey, Uint8List.fromList([9])),
    ], expect: Uint8List.fromList([0xfb, 0xff]));
    expect(calls, hasLength(2));
    expect(calls[1].$2.contains('='), isFalse);
    expect(jsonDecode(calls[1].$2), {
      'ops': [
        {'op': 'put', 'key': wtokenKey, 'value': 'CQ'},
      ],
      'expect': '-_8',
    });

    await kv.write([], expect: Uint8List(0));
    expect(calls, hasLength(3));
    expect(jsonDecode(calls[2].$2), {'ops': <Object?>[], 'expect': ''});
  });

  test('CoreJsBindings kvGet, kvKeys, kvWrite validate success shapes and reject malformed values', () async {
    late JSObject nextEnvelope;
    final api = JSObject();
    api.setProperty('kvGet'.toJS, ((JSString table, JSString key) => Future.value(nextEnvelope).toJS).toJS);
    api.setProperty('kvKeys'.toJS, ((JSString table, JSString prefix) => Future.value(nextEnvelope).toJS).toJS);
    api.setProperty('kvWrite'.toJS, ((JSString table, JSString batch) => Future.value(nextEnvelope).toJS).toJS);

    final bindings = CoreJsBindings.fromApi(api);
    final kv = CoreJsSecureKv(bindings, 'tbl');

    // kvGet valid: null, empty Uint8Array, byte values.
    nextEnvelope = _okEnvelope(null);
    expect(await kv.get('missing'), null);

    nextEnvelope = _okEnvelope(Uint8List(0).toJS);
    expect(await kv.get('empty'), Uint8List(0));

    nextEnvelope = _okEnvelope(Uint8List.fromList([0, 127, 255]).toJS);
    expect(await kv.get(wtokenKey), Uint8List.fromList([0, 127, 255]));

    // kvGet invalid shapes -> loadFailed -> StorageFailure.unavailable.
    for (final bad in <JSAny?>['abc'.toJS, 42.toJS, true.toJS, JSObject()]) {
      nextEnvelope = _okEnvelope(bad);
      expect((await bindings.kvGet('tbl', 'k') as CoreJsFailure<Uint8List?>).code, CoreJsErrorCode.loadFailed);
      await _expectFailure(() => kv.get('k'), StorageFailure.unavailable);
    }

    // Missing `value` property on ok envelope for kvGet -> loadFailed.
    final missingValue = JSObject()..setProperty('ok'.toJS, true.toJS);
    nextEnvelope = missingValue;
    expect((await bindings.kvGet('tbl', 'k') as CoreJsFailure<Uint8List?>).code, CoreJsErrorCode.loadFailed);

    // kvKeys valid.
    nextEnvelope = _okEnvelope('["a","b"]'.toJS);
    expect(await kv.keys(prefix: 'a'), ['a', 'b']);

    nextEnvelope = _okEnvelope('[]'.toJS);
    expect(await kv.keys(), <String>[]);

    // kvKeys invalid shapes and non-string items -> loadFailed -> StorageFailure.unavailable.
    for (final bad in <JSAny?>[
      null,
      123.toJS,
      'not-json'.toJS,
      '{"a":1}'.toJS,
      '["a", 1]'.toJS,
      '["a", null]'.toJS,
      '[true]'.toJS,
    ]) {
      nextEnvelope = _okEnvelope(bad);
      expect((await bindings.kvKeys('tbl', '') as CoreJsFailure<List<String>>).code, CoreJsErrorCode.loadFailed);
      await _expectFailure(() => kv.keys(), StorageFailure.unavailable);
    }

    // kvWrite valid.
    nextEnvelope = _okEnvelope(null);
    await kv.write([Del('a')]);
  });

  test('CoreJsSecureKv calls JS synchronously before awaiting to preserve call order', () async {
    final order = <String>[];
    String? capturedBatch;
    final gates = <Completer<JSObject>>[];

    JSPromise<JSObject> defer(String tag) {
      order.add(tag);
      final gate = Completer<JSObject>();
      gates.add(gate);
      return gate.future.toJS;
    }

    final api = JSObject();
    api.setProperty(
      'kvWrite'.toJS,
      ((JSString table, JSString batch) {
        capturedBatch ??= batch.toDart;
        return defer('write:${table.toDart}');
      }).toJS,
    );
    api.setProperty('kvGet'.toJS, ((JSString table, JSString key) => defer('get:${key.toDart}')).toJS);
    api.setProperty('kvKeys'.toJS, ((JSString table, JSString prefix) => defer('keys:${prefix.toDart}')).toJS);

    final kv = CoreJsSecureKv(CoreJsBindings.fromApi(api), 't');
    final bytes = Uint8List.fromList([1, 2]);
    final f1 = kv.write([Put('a', bytes)]);
    // Mutating the buffer immediately after calling write must not change the already-encoded JSON.
    bytes[0] = 99;
    final f2 = kv.get('a');
    final f3 = kv.keys(prefix: 'p');
    final f4 = kv.write([Del('a')]);

    expect(order, ['write:t', 'get:a', 'keys:p', 'write:t']);
    expect(jsonDecode(capturedBatch!), {
      'ops': [
        {'op': 'put', 'key': 'a', 'value': 'AQI'},
      ],
      'expect': null,
    });

    gates[0].complete(_okEnvelope(null));
    gates[1].complete(_okEnvelope(Uint8List.fromList([1, 2]).toJS));
    gates[2].complete(_okEnvelope('["p1"]'.toJS));
    gates[3].complete(_okEnvelope(null));

    await f1;
    expect(await f2, Uint8List.fromList([1, 2]));
    expect(await f3, ['p1']);
    await f4;
  });
}
