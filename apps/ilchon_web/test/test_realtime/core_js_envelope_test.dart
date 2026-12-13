@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:web/web.dart' as web;

// NIP-06 vector 1 (12 words) on the ilchon account 4242. The public key of these words is what
// `pnpm check:seed` (S-1, S-2) pins, so the facade must return exactly this key, not just any hex.
const _nip06Words = 'leader monkey parrot ring guide accident before fence cannon height naive bean';
const _nip06Pubkey = 'd13ce3936b2f4925c59422feaff22eda09467fe1fe706699bb443f2c893a22fb';

// A kind 0 profile event signed with a fixed test key: `id` is the NIP-01 hash of the
// serialized event, `sig` its Schnorr signature. verifyNostrProfile must accept it.
const _profilePubkey = '1af687403b54e11ddffeb0aa032ab37a855ef68274808dec937e512f00564d28';
const _profileEvent =
    '{"pubkey":"1af687403b54e11ddffeb0aa032ab37a855ef68274808dec937e512f00564d28",'
    '"created_at":1735689600,"kind":0,"tags":[],'
    '"content":"{\\"name\\":\\"ilchon test\\",\\"about\\":\\"signed profile fixture\\"}",'
    '"id":"57aa04abe96fa9cf55cf324964b86a56df1e9aa43c1a8e78be95a918cd9c0ece",'
    '"sig":"8e2619ed824e5b4baf7702e684a3700e9df4746e368ebe23071cca69cc384057'
    '8414f5a238cdddc84bd6a91be7bb8e8998712b41b3a61381cb549e1080376569"}';

// Three QR matrices as (modules per side, base64 of the module bytes). The fake camera draws
// one of these; each text is distinct so the scanner's own dedup never masks a delivery.
const _qrOne = (
  21,
  'AQEBAQEBAQAAAQEAAQABAQEBAQEBAQAAAAAAAQAAAAEAAQABAAAAAAABAQABAQEAAQABAAEBAQABAAEBAQABAQABAQEAAQABAAEAAQABAAEBAQABAQABAQEAAQABAQEAAQABAAEBAQABAQAAAAAAAQABAAABAAABAAAAAAABAQEBAQEBAQABAAEAAQABAQEBAQEBAAAAAAAAAAABAAEAAAAAAAAAAAAAAQABAQEBAQAAAAEBAAABAQEBAQAAAAEAAQABAAAAAAAAAQAAAAEBAAABAAEBAAEAAQABAAEAAQEAAAAAAQEAAQEBAAEAAAAAAQEBAQEAAAABAQEAAQAAAAABAQEBAAABAQEBAAEAAAABAAAAAAAAAAABAAEAAAAAAQEAAQABAQEBAQEBAQAAAQEBAQABAQABAAEAAQAAAAAAAQABAQAAAAAAAQEBAQEAAQABAQEAAQABAAABAAABAAEAAAEBAQABAQEAAQABAAAAAAEBAQEAAAAAAQABAQEAAQABAQABAQEAAAAAAQAAAQAAAAAAAQAAAQEBAAEAAAEBAQAAAQEBAQEBAQABAQABAAABAAEAAAEA',
);
const _qrTwo = (
  21,
  'AQEBAQEBAQAAAQEAAQABAQEBAQEBAQAAAAAAAQAAAAABAAABAAAAAAABAQABAQEAAQABAQEBAQABAAEBAQABAQABAQEAAQABAQAAAQABAAEBAQABAQABAQEAAQABAAAAAQABAAEBAQABAQAAAAAAAQABAAABAAABAAAAAAABAQEBAQEBAQABAAEAAQABAQEBAQEBAAAAAAAAAAABAQEAAAAAAAAAAAAAAQABAQEBAQAAAQABAAABAQEBAQAAAAABAAABAAAAAQAAAQAAAAEBAAABAAEBAQEBAQAAAAEAAQEAAAAAAQEAAQEAAAAAAAAAAQEBAAEAAAABAQEAAQEAAQEBAQAAAQABAAEBAAEAAAABAAAAAAAAAAABAQEAAAAAAQEAAQABAQEBAQEBAQAAAAABAQABAQABAAEAAQAAAAAAAQABAQABAAAAAQEBAQEAAQABAQEAAQABAQEAAQABAAEAAAEBAQABAQEAAQABAAEBAAEBAQEAAAAAAQABAQEAAQABAQEBAQEAAAAAAQAAAQAAAAAAAQAAAQAAAQEAAAEBAQAAAQEBAQEBAQABAAEBAQEBAAEAAAEA',
);
const _qrThree = (
  25,
  'AQEBAQEBAQABAQAAAQAAAQEAAQEBAQEBAQEAAAAAAAEAAAAAAQABAQABAAEAAAAAAAEBAAEBAQABAAEBAAABAAEBAQABAAEBAQABAQABAQEAAQAAAAABAQABAAAAAQABAQEAAQEAAQEBAAEAAAABAQABAQEAAAEAAQEBAAEBAAAAAAABAAEBAAEBAAABAAABAAAAAAABAQEBAQEBAQABAAEAAQABAAEAAQEBAQEBAQAAAAAAAAAAAAEAAQAAAQEBAAAAAAAAAAABAAEAAAABAQABAQABAQEAAQAAAQAAAQABAAEBAQEAAAAAAAEBAAEBAAAAAQAAAAAAAQABAAABAAEAAAABAQEAAAEAAAABAAAAAAEAAQEAAQAAAQAAAAEAAQAAAQEAAAABAAAAAQABAAAAAQEAAAAAAQEAAQEAAQAAAQAAAAABAAEBAAAAAAEBAAEAAAEBAQEBAAABAAEBAQABAAEBAAABAQABAQEBAAABAAEBAQABAAAAAQEBAAABAAEBAQABAAEAAAAAAQABAAEBAQABAQEBAAEAAAABAQEBAQEBAQEAAQAAAAAAAAAAAAEBAAAAAQEAAQAAAAEBAQABAQEBAQEBAQABAAEBAAAAAAEAAQABAAAAAQEAAAAAAAEAAAEAAAABAAEBAAAAAQEAAQEBAAEBAQABAAABAAEBAQABAQEBAQEBAAAAAQABAQEAAQAAAQEAAQAAAAEBAAEBAQEAAAEAAQEBAAEAAQEAAAEBAQEBAQAAAQEAAQEBAAAAAAABAAAAAAEBAAEBAQABAQAAAAAAAQEBAQEAAQABAQAAAAEBAAEBAQAAAQAAAQ==',
);

Future<void> _loadBundle() {
  final done = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = '/core_js.js'
    ..onload = ((web.Event _) => done.complete()).toJS
    ..onerror = ((web.Event _) => done.completeError(StateError('missing /core_js.js: run pnpm build:core-js'))).toJS;
  web.document.head!.append(script);
  return done.future;
}

/// Records every text the camera callback delivered; [seen] completes on the first one.
final class _Record {
  final values = <String>[];
  final _seen = Completer<void>();
  void call(String text) {
    values.add(text);
    if (!_seen.isCompleted) _seen.complete();
  }

  Future<void> get seen => _seen.future;
}

void Function() _stopOf(CoreJsResult<void Function()> result) => (result as CoreJsOk<void Function()>).value;

/// A camera made of one canvas that keeps drawing a QR matrix, streamed to qr-scanner through a
/// fake `getUserMedia`. Only the media device is faked: the scanner, the facade and the Dart
/// bindings all run for real, and every delivery reaches Dart through the boundary.
final class _FakeCamera {
  static const _dim = 480;

  late final web.HTMLCanvasElement _canvas;
  late final web.CanvasRenderingContext2D _ctx;
  late final web.HTMLVideoElement _video;
  late final web.MediaStream _stream;
  late final JSObject _devices;
  late final JSAny? _realGetUserMedia;
  Timer? _painter;

  _FakeCamera() {
    _canvas = web.HTMLCanvasElement()
      ..width = _dim
      ..height = _dim;
    _ctx = _canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    _video = web.HTMLVideoElement()..id = 'qr-video';
    web.document.body!.append(_video);
    _stream = _canvas.captureStream(30);
    _devices = web.window.navigator.mediaDevices as JSObject;
    _realGetUserMedia = _devices.getProperty<JSAny?>('getUserMedia'.toJS);
    _devices.setProperty('getUserMedia'.toJS, _fakeGetUserMedia.toJS);
  }

  JSAny? _fakeGetUserMedia(JSAny? constraints) => _stream;

  /// Shows [matrix] and keeps repainting it so the stream carries frames.
  void show((int, String) matrix) {
    _draw(matrix);
    _painter?.cancel();
    _painter = Timer.periodic(const Duration(milliseconds: 100), (_) => _draw(matrix));
  }

  void _draw((int, String) matrix) {
    final (size, modules) = matrix;
    final bytes = base64Decode(modules);
    _ctx.fillStyle = 'white'.toJS;
    _ctx.fillRect(0, 0, _dim, _dim);
    _ctx.fillStyle = 'black'.toJS;
    // The scanner reads the center two thirds of the frame, so the code is drawn small and
    // centered to sit fully inside that region with its quiet zone, in whole pixels.
    final cell = _dim * 2 ~/ 3 ~/ (size + 10);
    final edge = ((_dim - (size + 8) * cell) / 2).round();
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (bytes[y * size + x] == 1) {
          _ctx.fillRect(edge + (x + 4) * cell, edge + (y + 4) * cell, cell, cell);
        }
      }
    }
  }

  void dispose() {
    _painter?.cancel();
    _devices.setProperty('getUserMedia'.toJS, _realGetUserMedia);
    for (final track in _stream.getTracks().toDart) {
      track.stop();
    }
    _video.remove();
  }
}

void main() {
  late CoreJsBindings core;

  setUpAll(() async {
    await _loadBundle();
    final loaded = await CoreJsBindings.load();
    expect(loaded, isA<CoreJsOk<CoreJsBindings>>());
    core = (loaded as CoreJsOk<CoreJsBindings>).value;
  });

  test('the NIP-06 vector phrase gives exactly the ilchon public key, and the handle can be forgotten once', () async {
    final derived = await core.deriveIdentity(_nip06Words);
    expect(derived, isA<CoreJsOk<CoreJsIdentity>>());
    final identity = (derived as CoreJsOk<CoreJsIdentity>).value;
    expect(identity.pubkey, _nip06Pubkey);
    expect(identity.handle, isNotEmpty);

    expect(await core.forgetIdentity(identity.handle), isA<CoreJsOk<void>>());
    final again = await core.forgetIdentity(identity.handle);
    expect((again as CoreJsFailure<void>).code, CoreJsErrorCode.badInput);
  });

  test('a bad phrase is a bad-input envelope, not an exception', () async {
    final result = await core.deriveIdentity('leader monkey parrot');
    expect((result as CoreJsFailure<CoreJsIdentity>).code, CoreJsErrorCode.badInput);
  });

  test('the deriveIdentity success JSON holds exactly handle and pubkey, no secret fields', () async {
    // Straight through the page's API object, not the Dart binding, to see the raw JSON.
    final ready = globalContext.getProperty<JSAny?>('ilchonCoreReady'.toJS);
    final readyEnvelope = await (ready! as JSPromise).toDart;
    final api = (readyEnvelope! as JSObject).getProperty<JSObject>('value'.toJS);
    final called = api.callMethodVarArgs<JSAny?>('deriveIdentity'.toJS, [_nip06Words.toJS]);
    final resultEnvelope = await (called! as JSPromise).toDart;
    final result = resultEnvelope! as JSObject;
    expect(result.getProperty<JSBoolean>('ok'.toJS).toDart, isTrue);
    final identity = jsonDecode(result.getProperty<JSString>('value'.toJS).toDart) as Map<String, Object?>;
    expect(identity.keys.toSet(), {'handle', 'pubkey'});

    expect(await core.forgetIdentity(identity['handle']! as String), isA<CoreJsOk<void>>());
  });

  test('a properly signed kind 0 profile of the expected author is true; a wrong author is false', () async {
    final verdict = await core.verifyNostrProfile(_profileEvent, _profilePubkey);
    expect((verdict as CoreJsOk<bool>).value, isTrue);

    final wrongAuthor = await core.verifyNostrProfile(_profileEvent, 'f' * 64);
    expect((wrongAuthor as CoreJsOk<bool>).value, isFalse);
  });

  test('a profile event that is not JSON is bad-input; unsigned JSON is a plain false', () async {
    final notJson = await core.verifyNostrProfile('not json', 'a' * 64);
    expect((notJson as CoreJsFailure<bool>).code, CoreJsErrorCode.badInput);

    final forged = '{"id":"","pubkey":"${'a' * 64}","created_at":1,"kind":0,"tags":[],"content":"{}","sig":""}';
    final verdict = await core.verifyNostrProfile(forged, 'a' * 64);
    expect((verdict as CoreJsOk<bool>).value, isFalse);
  });

  test('the QR camera can be stopped when it never started, and an unknown video id is bad-input', () async {
    expect(await core.qrStop(), isA<CoreJsOk<void>>());
    final result = await core.qrStart('no-such-video');
    expect((result as CoreJsFailure<void>).code, CoreJsErrorCode.badInput);
  });

  test('subscribing returns a stop function that can be called twice', () {
    final result = core.subscribeQr((_) {});
    final stop = (result as CoreJsOk<void Function()>).value;
    stop();
    stop();
  });

  test(
    'subscribe("qr") delivers scanned texts; a mid-emit unsubscribe, the stop function and qrStop each end them',
    () async {
      final camera = _FakeCamera();
      addTearDown(camera.dispose);

      final a = _Record();
      final b = _Record();
      final c = _Record();
      late final void Function() stopA;
      late final void Function() stopB;
      stopA = _stopOf(
        core.subscribeQr((text) {
          a(text);
          stopB(); // B is unsubscribed while core_js is still inside the emit loop, at A's turn.
        }),
      );
      stopB = _stopOf(core.subscribeQr(b.call));

      camera.show(_qrOne);
      final started = await core.qrStart('qr-video');
      expect(started, isA<CoreJsOk<void>>());
      await a.seen.timeout(const Duration(seconds: 20));
      expect(a.values, ['ilchon-qr-one']);
      expect(b.values, isEmpty);

      stopA();
      final stopC = _stopOf(core.subscribeQr(c.call));
      camera.show(_qrTwo);
      await c.seen.timeout(const Duration(seconds: 20));
      expect(c.values, ['ilchon-qr-two']);
      expect(a.values, ['ilchon-qr-one']);

      expect(await core.qrStop(), isA<CoreJsOk<void>>());
      camera.show(_qrThree);
      // A scanner that qrStop failed to stop would still read 8 times a second.
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(c.values, ['ilchon-qr-two']);

      stopB();
      stopC();
    },
  );
}
