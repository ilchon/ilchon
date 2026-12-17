import 'dart:js_interop';
import 'dart:typed_data';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:web/web.dart' as web;

/// Gzip encoding through the browser's compression streams.
final class WebStateCodec implements StateCodec {
  const WebStateCodec();

  @override
  Future<Uint8List> compress(Uint8List state) {
    final gzip = web.CompressionStream('gzip');
    // The facade returns a read-only Dart view. Response needs native typed bytes.
    return _transform(Uint8List.fromList(state), gzip.readable, gzip.writable);
  }

  @override
  Future<Uint8List> decompress(Uint8List stored) async {
    final gzip = web.DecompressionStream('gzip');
    try {
      return await _transform(stored, gzip.readable, gzip.writable);
    } on Object {
      throw const FormatException('invalid_gzip');
    }
  }

  Future<Uint8List> _transform(Uint8List bytes, web.ReadableStream readable, web.WritableStream writable) async {
    // WebKit reads Blob streams through an internal blob URL that can fail on reload.
    final source = web.Response(bytes.toJS).body!;
    final output = source.pipeThrough(web.ReadableWritablePair(readable: readable, writable: writable));
    return (await web.Response(output).arrayBuffer().toDart).toDart.asUint8List();
  }
}

/// SHA-256 through Web Crypto in a secure browser context.
final class WebHostDigest implements HostDigest {
  const WebHostDigest();

  @override
  Future<String> sha256(Uint8List bytes) async {
    final hash = await web.window.crypto.subtle.digest('SHA-256'.toJS, bytes.toJS).toDart as JSArrayBuffer;
    return hash.toDart.asUint8List().map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }
}
