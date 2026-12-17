import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:stream_channel/stream_channel.dart';

Future<void> hybridMain(StreamChannel<Object?> channel, Object? mode) async {
  final dist = mode == 'facade' ? Platform.environment['MDK_FACADE_DIST'] : null;
  if (mode == 'facade' && (dist == null || dist.isEmpty)) {
    throw StateError('Set MDK_FACADE_DIST to the local facade dist directory');
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final sockets = <int, WebSocket>{};
  var serial = 0;
  server.listen((request) async {
    if (dist != null && !WebSocketTransformer.isUpgradeRequest(request)) {
      await _serveFacade(request, dist);
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    final id = ++serial;
    sockets[id] = socket;
    channel.sink.add(['open', id, request.uri.path]);
    socket.listen(
      (message) {
        final frame = dist == null ? jsonDecode(message as String) as List<Object?> : message;
        channel.sink.add(['frame', id, frame]);
      },
      onDone: () {
        sockets.remove(id);
        channel.sink.add(['closed', id]);
      },
    );
  });

  channel.stream.listen(
    (message) async {
      final command = message! as List<Object?>;
      if (command[0] == 'sign') {
        final value = await _sign(dist!, command[2]! as String);
        channel.sink.add(['signed', command[1], value]);
        return;
      }
      final socket = sockets[command[1]];
      if (socket == null) throw StateError('No test socket');
      switch (command[0]) {
        case 'send':
          socket.add(dist == null ? jsonEncode(command[2]) : command[2]! as String);
        case 'drop':
          unawaited(socket.close(WebSocketStatus.goingAway));
      }
    },
    onDone: () {
      unawaited(server.close(force: true));
    },
  );
  channel.sink.add('ws://127.0.0.1:${server.port}');
}

Future<void> _serveFacade(HttpRequest request, String dist) async {
  final response = request.response;
  response.headers.set('Access-Control-Allow-Origin', '*');
  final type = switch (request.uri.path) {
    '/ilchon_mdk_wasm.js' => 'text/javascript',
    '/ilchon_mdk_wasm_bg.wasm' => 'application/wasm',
    _ => null,
  };
  if (type == null) {
    response.statusCode = HttpStatus.notFound;
  } else {
    final file = File('$dist/release${request.uri.path}');
    if (await file.exists()) {
      response.headers.contentType = ContentType.parse(type);
      await response.addStream(file.openRead());
    } else {
      response.statusCode = HttpStatus.notFound;
    }
  }
  await response.close();
}

Future<String> _sign(String dist, String input) async {
  final localSigner = '${Directory(dist).absolute.parent.path}/target/debug/examples/test_signer';
  final signer = await Process.start(Platform.environment['MDK_TEST_SIGNER'] ?? localSigner, []);
  final output = utf8.decoder.bind(signer.stdout).join();
  final errors = utf8.decoder.bind(signer.stderr).join();
  signer.stdin.write(input);
  await signer.stdin.close();
  final code = await signer.exitCode;
  final json = await output;
  await errors;
  if (code != 0) throw StateError('The facade test signer exited with code $code');
  return json;
}
