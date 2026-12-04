// ignore_for_file: file_names

@TestOn('chrome')
library;

import 'dart:convert';
import 'dart:js_interop';

// The shared suite lives under src until it can be exported by ilchon_testkit.
// ignore: implementation_imports
import 'package:ilchon_testkit/src/conformance/http_conformance.dart';
import 'package:ilchon_web/adapters/http_web.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

void main() {
  const http = HttpWeb();
  late Uri base;

  setUp(() async {
    final channel = spawnHybridUri('support/http_test_server.dart', message: web.window.location.origin);
    addTearDown(channel.sink.close);
    base = Uri.parse(await channel.stream.first as String);
  });

  Future<bool> readFlag(String path, {String credentials = 'omit'}) async {
    final response = await web.window
        .fetch(base.resolve(path).toString().toJS, web.RequestInit(credentials: credentials))
        .toDart;
    expect(response.ok, isTrue);
    return (await response.text().toDart).toDart == 'true';
  }

  httpConformance(
    (path, {required timeout, required maxBytes, required omitCredentials, required refuseRedirect}) async {
      final result = await http.get(
        base.resolve(path),
        timeout: timeout,
        maxBytes: maxBytes,
        omitCredentials: omitCredentials,
        refuseRedirect: refuseRedirect,
      );
      return (
        status: result.status,
        body: result.body == null ? null : utf8.decode(result.body!),
        redirectRefused: result.redirectRefused,
        tooLarge: result.tooLarge,
        timedOut: result.timedOut,
      );
    },
    test: test,
    expect: expect,
    seedCredentials: () async {
      web.document.cookie = 'skl10=fixture; Path=/; SameSite=Lax';
      addTearDown(() => web.document.cookie = 'skl10=; Path=/; Max-Age=0');
      expect(await readFlag('/baseline', credentials: 'include'), isTrue);
    },
    receivedCredentials: () => readFlag('/received-credentials'),
    followedRedirect: () => readFlag('/followed-redirect'),
  );
}
