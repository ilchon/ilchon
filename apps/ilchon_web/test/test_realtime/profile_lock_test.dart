@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart' hide BuildKind;
import 'package:ilchon_web/adapters/locks_web.dart';
import 'package:ilchon_web/build_kind.dart';
import 'package:web/web.dart' as web;

int _serial = 0;

web.Window _tab() {
  final tab = web.window.open('about:blank', 'u7a-tab-${_serial++}')!;
  addTearDown(() => tab.close());
  return tab;
}

void _define(JSObject target, String name, JSAny? value) {
  final object = globalContext.getProperty<JSObject>('Object'.toJS);
  object.callMethodVarArgs<JSAny?>('defineProperty'.toJS, [
    target,
    name.toJS,
    <String, Object?>{'value': value, 'configurable': true}.jsify(),
  ]);
}

final class _LockPlatform {
  _LockPlatform(this.tab) {
    final manager = JSObject();
    manager.setProperty(
      'request'.toJS,
      ((JSString name, web.LockOptions options, JSFunction callback) {
        callback.callAsFunction(null, JSObject());
        return request.future.toJS;
      }).toJS,
    );
    manager.setProperty(
      'query'.toJS,
      (() => Future.value(
        web.LockManagerSnapshot(
          held: [if (held) web.LockInfo(name: 'ilchon-profile:lost', mode: 'exclusive', clientId: 'test')].toJS,
          pending: <web.LockInfo>[].toJS,
        ),
      ).toJS).toJS,
    );
    _define(tab.navigator, 'locks', manager);
    _define(tab.document, 'hidden', false.toJS);
    lock = WebProfileLock(namespace: 'lost', window: tab, reload: () => reloads++);
  }

  final web.Window tab;
  final request = Completer<JSAny?>();
  late final WebProfileLock lock;
  bool held = true;
  int reloads = 0;

  Future<void> show({bool persisted = true}) async {
    tab.dispatchEvent(web.PageTransitionEvent('pageshow', web.PageTransitionEventInit(persisted: persisted)));
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  test('SH-LIFE-05 namespace is default except a nonempty dev p query', () {
    for (final kind in [BuildKind.deploy, BuildKind.test]) {
      expect(profileLockNamespace(kind, Uri.parse('https://app/?p=other')), 'default');
    }
    expect(profileLockNamespace(BuildKind.dev, Uri.parse('https://app/?p=other')), 'other');
    expect(profileLockNamespace(BuildKind.dev, Uri.parse('https://app/?p=')), 'default');
    expect(profileLockNamespace(BuildKind.dev, Uri.parse('https://app/')), 'default');
  });

  test('SH-LIFE-05 exclusive second tab blocks after 2000 ms without acquiring the profile', () async {
    final first = WebProfileLock(namespace: 'wait-${_serial++}', window: _tab());
    final second = WebProfileLock(namespace: first.namespace, window: _tab());
    expect(first.lockHeld, isFalse);
    expect(await first.acquire(), const Ok<void, NetFailure>(null));
    final timer = Stopwatch()..start();
    expect(await second.acquire(), const Err<void, NetFailure>(NetFailure.profileOpenElsewhere));
    expect(timer.elapsedMilliseconds, greaterThanOrEqualTo(1900));
    expect(timer.elapsedMilliseconds, lessThan(4000));
    expect(first.lockHeld, isTrue);
    expect(second.lockHeld, isFalse);
    final snapshot = await web.window.navigator.locks.query().toDart;
    expect(snapshot.held.toDart.where((entry) => entry.name == first.name).single.mode, 'exclusive');
    expect(snapshot.pending.toDart.where((entry) => entry.name == first.name), isEmpty);
  });

  test('SH-LIFE-05 closing the first tab allows the second tab to acquire', () async {
    final tab = _tab();
    final first = WebProfileLock(namespace: 'close-${_serial++}', window: tab);
    final second = WebProfileLock(namespace: first.namespace, window: _tab());
    expect(await first.acquire(), const Ok<void, NetFailure>(null));
    final pending = second.acquire();
    tab.close();
    expect(await pending, const Ok<void, NetFailure>(null));
    expect(second.lockHeld, isTrue);
  });

  test('SH-LIFE-05 separate namespaces can both acquire and repeated acquire keeps one request', () async {
    final first = WebProfileLock(namespace: 'one-${_serial++}', window: _tab());
    final second = WebProfileLock(namespace: 'two-${_serial++}', window: _tab());
    expect(await first.acquire(), const Ok<void, NetFailure>(null));
    expect(await first.acquire(), const Ok<void, NetFailure>(null));
    expect(await second.acquire(), const Ok<void, NetFailure>(null));
    expect(first.lockHeld && second.lockHeld, isTrue);
  });

  test('SH-LIFE-05 missing navigator.locks is lockUnsupported', () async {
    final tab = _tab();
    _define(tab.navigator, 'locks', null);
    final lock = WebProfileLock(namespace: 'unsupported', window: tab);
    expect(await lock.acquire(), const Err<void, NetFailure>(NetFailure.lockUnsupported));
    expect(lock.lockHeld, isFalse);
  });

  test('R-LOCKHOLD late AbortError sets lockLost and persisted pageshow reloads once', () async {
    final platform = _LockPlatform(_tab());
    expect(await platform.lock.acquire(), const Ok<void, NetFailure>(null));
    platform.request.completeError(web.DOMException('suspended', 'AbortError'));
    await Future<void>.delayed(Duration.zero);
    expect(platform.lock.lockLost, isTrue);
    expect(platform.lock.lockHeld, isFalse);
    await platform.show(persisted: false);
    expect(platform.reloads, 0);
    await platform.show();
    await platform.show();
    platform.tab.document.dispatchEvent(web.Event('visibilitychange'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(platform.reloads, 1);
  });

  test('R-BFC visible reloads after lost lock even if held query still contains its name', () async {
    final platform = _LockPlatform(_tab());
    await platform.lock.acquire();
    platform.request.completeError(web.DOMException('suspended', 'AbortError'));
    await Future<void>.delayed(Duration.zero);
    platform.tab.document.dispatchEvent(web.Event('visibilitychange'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(platform.reloads, 1);
  });

  test('R-LOCKHOLD normally ended request also invalidates lockHeld', () async {
    final platform = _LockPlatform(_tab());
    await platform.lock.acquire();
    platform.request.complete(null);
    await Future<void>.delayed(Duration.zero);
    expect(platform.lock.lockLost, isTrue);
    expect(platform.lock.lockHeld, isFalse);
  });

  for (final event in ['pageshow', 'visibilitychange']) {
    test('R-BFC $event with no held name reloads even without a delivered rejection', () async {
      final platform = _LockPlatform(_tab());
      await platform.lock.acquire();
      platform.held = false;
      if (event == 'pageshow') {
        await platform.show();
      } else {
        platform.tab.document.dispatchEvent(web.Event(event));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(platform.reloads, 1);
      expect(platform.lock.lockHeld, isFalse);
    });
  }

  test('R-BFC pagehide persisted keeps the lock; a healthy resume does not reload', () async {
    final platform = _LockPlatform(_tab());
    await platform.lock.acquire();
    platform.tab.dispatchEvent(web.PageTransitionEvent('pagehide', web.PageTransitionEventInit(persisted: true)));
    await platform.show();
    expect(platform.lock.lockHeld, isTrue);
    expect(platform.reloads, 0);
    _define(platform.tab.document, 'hidden', true.toJS);
    platform.held = false;
    platform.tab.document.dispatchEvent(web.Event('visibilitychange'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(platform.reloads, 0);
  });
}
