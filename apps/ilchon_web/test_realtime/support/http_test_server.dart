import 'dart:async';
import 'dart:io';

import 'package:stream_channel/stream_channel.dart';

Future<void> hybridMain(StreamChannel<Object?> channel, Object? message) async {
  final origin = Uri.parse(message! as String);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var receivedCredentials = false;
  var followedRedirect = false;

  server.listen((request) async {
    final response = request.response;
    response.headers
      ..set('Access-Control-Allow-Origin', origin.origin)
      ..set('Access-Control-Allow-Credentials', 'true')
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..contentType = ContentType.json;
    switch (request.uri.path) {
      case '/baseline':
      case '/credentials':
        final present =
            request.headers[HttpHeaders.cookieHeader] != null ||
            request.headers[HttpHeaders.authorizationHeader] != null;
        if (request.uri.path == '/baseline') {
          response.write(present);
        } else {
          receivedCredentials = present;
          response.write('{}');
        }
      case '/received-credentials':
        response.write(receivedCredentials);
      case '/redirect':
        response.statusCode = HttpStatus.found;
        response.headers.set(HttpHeaders.locationHeader, '/redirect-target');
      case '/redirect-target':
        followedRedirect = true;
        response.write('{}');
      case '/followed-redirect':
        response.write(followedRedirect);
      case '/large':
        response.bufferOutput = false;
        response.write('"${'x' * (64 * 1024)}"');
      case '/slow':
        response.bufferOutput = false;
        response.write('{');
        await response.flush();
        await Future<void>.delayed(const Duration(seconds: 3));
        response.write('}');
      default:
        response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  });
  channel.sink.add(origin.replace(port: server.port).origin);
  await channel.stream.drain<void>();
  await server.close(force: true);
}
