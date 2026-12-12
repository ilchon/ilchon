@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart' hide BuildKind;
import 'package:ilchon_web/adapters/locks_web.dart';
import 'package:ilchon_web/build_kind.dart';
import 'package:ilchon_web/composition_root.dart';
import 'package:web/web.dart' as web;

Future<void> _start() async {
  final errorBuilder = ErrorWidget.builder;
  try {
    await runIlchon(BuildKind.test);
  } finally {
    ErrorWidget.builder = errorBuilder;
  }
}

void main() {
  testWidgets('SH-LIFE-05 blocked composition never checks or opens the vault', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final tab = web.window.open('about:blank', 'u7a-composition-holder')!;
    addTearDown(() => tab.close());
    var vaultCalls = 0;
    final api = JSObject()..setProperty('apiVersion'.toJS, 1.toJS);
    api.setProperty(
      'vaultStatus'.toJS,
      (() {
        vaultCalls++;
        return Future.value(<String, Object?>{'ok': true, 'value': null}.jsify()! as JSObject).toJS;
      }).toJS,
    );
    final ready = Future.value(<String, Object?>{'ok': true, 'value': api}.jsify()! as JSObject).toJS;
    globalContext.setProperty('ilchonCoreReady'.toJS, ready);
    await tester.runAsync(() async {
      final holder = WebProfileLock(namespace: 'default', window: tab);
      expect(await holder.acquire(), const Ok<void, NetFailure>(null));
      await _start();
    });
    await tester.pumpAndSettle();
    expect(find.text('이미 다른 탭에서 열려 있어요.\n그 탭을 닫고 다시 시도해 주세요.'), findsOneWidget);
    expect(vaultCalls, 0);
    expect(profileLockHeld, isFalse);
  });

  testWidgets('R-LOCKHOLD loss while core loads stops before opening the vault', (tester) async {
    var vaultCalls = 0;
    await tester.runAsync(() async {
      final native = web.window.navigator.locks;
      final failed = Completer<JSAny?>();
      final ready = Completer<JSObject>();
      final api = JSObject()..setProperty('apiVersion'.toJS, 1.toJS);
      api.setProperty(
        'vaultStatus'.toJS,
        (() {
          vaultCalls++;
          return Future.value(<String, Object?>{'ok': true, 'value': null}.jsify()! as JSObject).toJS;
        }).toJS,
      );
      final manager = JSObject();
      manager.setProperty(
        'request'.toJS,
        ((JSString name, web.LockOptions options, JSFunction callback) {
          return Future.any([native.request(name.toDart, options, callback).toDart, failed.future]).toJS;
        }).toJS,
      );
      manager.setProperty('query'.toJS, (() => native.query()).toJS);
      globalContext.getProperty<JSObject>('Object'.toJS).callMethodVarArgs<JSAny?>('defineProperty'.toJS, [
        web.window.navigator,
        'locks'.toJS,
        <String, Object?>{'value': manager, 'configurable': true}.jsify(),
      ]);
      addTearDown(() => web.window.navigator.delete('locks'.toJS));
      globalContext.setProperty('ilchonCoreReady'.toJS, ready.future.toJS);
      final starting = _start();
      for (var i = 0; i < 100 && !profileLockHeld; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(profileLockHeld, isTrue);
      failed.completeError(web.DOMException('suspended', 'AbortError'));
      for (var i = 0; i < 100 && profileLockHeld; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(profileLockHeld, isFalse);
      ready.complete(<String, Object?>{'ok': true, 'value': api}.jsify()! as JSObject);
      await starting;
    });
    await tester.pumpAndSettle();
    expect(vaultCalls, 0);
    expect(profileLockHeld, isFalse);
  });
}
