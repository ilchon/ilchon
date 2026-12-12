@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/adapters/core_js/core_js_secure_kv.dart';
import 'package:web/web.dart' as web;

Future<void> _loadBundle() {
  final done = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = '/core_js.js'
    ..onload = ((web.Event _) => done.complete()).toJS
    ..onerror = ((web.Event _) => done.completeError(StateError('missing /core_js.js: run pnpm build:core-js'))).toJS;
  web.document.head!.append(script);
  return done.future;
}

Future<JSObject> _rawApi() async {
  final ready = globalContext.getProperty<JSAny?>('ilchonCoreReady'.toJS);
  final readyEnvelope = await (ready! as JSPromise<JSAny?>).toDart;
  return (readyEnvelope! as JSObject).getProperty<JSObject>('value'.toJS);
}

Future<JSObject> _callRaw(JSObject api, String method, [List<JSAny?> args = const []]) async {
  final called = api.callMethodVarArgs<JSAny?>(method.toJS, args);
  final settled = called.isA<JSPromise>() ? await (called as JSPromise<JSAny?>).toDart : called;
  expect(settled.isA<JSObject>(), isTrue, reason: '$method must return an envelope object');
  final envelope = settled! as JSObject;
  final ok = envelope.getProperty<JSAny?>('ok'.toJS);
  expect(ok.isA<JSBoolean>() && (ok as JSBoolean).toDart, isTrue, reason: '$method must succeed');
  return envelope;
}

Uint8List _b(int a, [int b = 0]) => Uint8List.fromList([a, b]);

Future<void> _seed(SecureKv kv, Map<String, int> values) =>
    kv.write([for (final e in values.entries) Put(e.key, _b(e.value))]);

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
  late JSObject api;
  late CoreJsSecureKv kv;

  setUpAll(() async {
    await _loadBundle();
    final loaded = await CoreJsBindings.load();
    expect(loaded, isA<CoreJsOk<CoreJsBindings>>());
    core = (loaded as CoreJsOk<CoreJsBindings>).value;
    api = await _rawApi();
  });

  setUp(() async {
    await _callRaw(api, 'vaultWipe');
    // The shipped bundle has no `none` lock (development builds only), so each case makes a PIN vault.
    final created = await _callRaw(api, 'vaultCreate', ['{"kind":"pin","pin":"135790"}'.toJS, '[]'.toJS]);
    final tableValue = created.getProperty<JSAny?>('value'.toJS);
    expect(tableValue.isA<JSString>(), isTrue, reason: 'vaultCreate must return a table string');
    kv = CoreJsSecureKv(core, (tableValue as JSString).toDart);
  });

  tearDown(() async {
    await _callRaw(api, 'vaultWipe');
  });

  test('KV-1 order', () async {
    await _seed(kv, {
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

  test('KV-4 prefix delete', () async {
    await _seed(kv, {'rel:c:a': 1, 'rel:c:b': 2, 'rel:t:a': 3, 'rel': 4, 'ch:a': 5});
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

  test('KV-7 compare before write', () async {
    await _expectFailure(() => kv.write([Put('a', _b(1))], expect: _b(1)), StorageFailure.reloadRequired);
    expect(await kv.keys(), <String>[], reason: 'a missing token with an expectation writes nothing');
    await kv.write([Put(wtokenKey, _b(1)), Put('a', _b(2))]);
    final ops = [Put('a', _b(9)), Put(wtokenKey, _b(5))];
    for (final different in [
      _b(1, 1),
      Uint8List.fromList([1]),
    ]) {
      await _expectFailure(() => kv.write(ops, expect: different), StorageFailure.reloadRequired);
      expect(await kv.get('a'), _b(2));
      expect(await kv.get(wtokenKey), _b(1));
    }

    await kv.write(ops, expect: _b(1));
    expect(await kv.get('a'), _b(9));
    expect(await kv.get(wtokenKey), _b(5));
    expect(await kv.keys(), ['a', wtokenKey]);
    await kv.write([Put('b', _b(2))]);
    expect(await kv.get('b'), _b(2), reason: 'no expectation, no comparison');
  });

  test('get round-trips empty bytes, all 0..255 bytes, and returns null for missing keys', () async {
    final empty = Uint8List(0);
    final allBytes = Uint8List.fromList([for (var i = 0; i < 256; i++) i]);
    expect(await kv.get('missing'), null);
    await kv.write([Put('empty', empty), Put('all', allBytes)]);
    expect(await kv.get('empty'), empty);
    expect(await kv.get('all'), allBytes);
    expect(await kv.get('still-missing'), null);
  });
}
