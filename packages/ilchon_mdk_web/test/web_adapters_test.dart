@TestOn('chrome')
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_mdk_web/ilchon_mdk_web.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

void main() {
  test('gzip opens a known stream and preserves binary data and empty states', () async {
    const codec = WebStateCodec();
    final fixture = base64Decode('H4sIAAAAAAACA8tIzcnJBwCGphA2BQAAAA==');
    expect(await codec.decompress(fixture), utf8.encode('hello'));
    for (final bytes in [
      Uint8List.fromList([0, 255, 128, 13]),
      Uint8List.fromList([255, 0, 246, 12]).asUnmodifiableView(),
      Uint8List(0),
    ]) {
      final stored = await codec.compress(bytes);
      expect(stored.take(3), [0x1f, 0x8b, 8]);
      expect(await codec.decompress(stored), bytes);
    }
    await expectLater(codec.decompress(Uint8List.fromList([1, 2, 3])), throwsFormatException);
  });

  test('gzip persists and restores a byte view without opening a Blob stream', () async {
    final blob = globalContext.getProperty<JSObject>('Blob'.toJS);
    final prototype = blob.getProperty<JSObject>('prototype'.toJS);
    final method = 'stream'.toJS;
    final original = prototype.getProperty<JSFunction>(method);
    addTearDown(() => prototype.setProperty(method, original));

    web.ReadableStream rejectBlobStream() => throw StateError('gzip must not open a Blob stream');
    prototype.setProperty(method, rejectBlobStream.toJS);

    const codec = WebStateCodec();
    final fixture = base64Decode('H4sIAAAAAAACA8tIzcnJBwCGphA2BQAAAA==');
    expect(await codec.decompress(fixture), utf8.encode('hello'));
    final input = Uint8List.fromList([42, 0, 255, 128, 42]);
    final view = Uint8List.sublistView(input, 1, 4).asUnmodifiableView();
    final stored = await codec.compress(view);
    expect(await codec.decompress(stored), [0, 255, 128]);
  });

  test('WebCrypto SHA-256 returns lowercase hex and hashes only the supplied byte view', () async {
    const digest = WebHostDigest();
    final data = Uint8List.fromList(utf8.encode('xabcx'));
    expect(
      await digest.sha256(Uint8List.sublistView(data, 1, 4)),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(await digest.sha256(Uint8List(0)), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  });

  test('lifecycle reports visibility, page transitions with persisted, and online', () async {
    final lifecycle = WebHostLifecycle();
    addTearDown(lifecycle.dispose);
    final signals = lifecycle.signals.take(5).toList();
    final visibility = web.document.visibilityState == 'visible' ? LifecycleKind.visible : LifecycleKind.hidden;
    web.document.dispatchEvent(web.Event('visibilitychange'));
    web.window.dispatchEvent(web.PageTransitionEvent('pagehide', web.PageTransitionEventInit(persisted: true)));
    web.window.dispatchEvent(web.PageTransitionEvent('pageshow', web.PageTransitionEventInit(persisted: true)));
    web.window.dispatchEvent(web.PageTransitionEvent('pagehide', web.PageTransitionEventInit(persisted: false)));
    web.window.dispatchEvent(web.Event('online'));
    expect((await signals).map((s) => (s.kind, s.persisted)), [
      (visibility, false),
      (LifecycleKind.pagehide, true),
      (LifecycleKind.pageshow, true),
      (LifecycleKind.pagehide, false),
      (LifecycleKind.online, false),
    ]);
  });

  test('lifecycle detaches DOM listeners when disposed', () async {
    final lifecycle = WebHostLifecycle();
    final seen = lifecycle.signals.toList();
    await lifecycle.dispose();
    web.window.dispatchEvent(web.Event('online'));
    expect(await seen, isEmpty);
  });

  test('reload asks the browser to reload the current document', () async {
    final frame = web.HTMLIFrameElement()..srcdoc = '<title>reload source</title>'.toJS;
    final loaded = frame.onLoad.first;
    web.document.body!.append(frame);
    addTearDown(() => frame.remove());
    await loaded;
    final frameWindow = frame.contentWindow!;
    frame.contentDocument!.title = 'unsaved title';
    final lifecycle = WebHostLifecycle(window: frameWindow, document: frame.contentDocument);
    addTearDown(lifecycle.dispose);
    final reloaded = frame.onLoad.first;
    lifecycle.reload();
    await reloaded;
    expect(frame.contentDocument!.title, 'reload source');
  });
}
