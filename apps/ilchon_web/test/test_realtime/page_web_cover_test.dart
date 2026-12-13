@Tags(['web'])
@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/page_web.dart';
import 'package:web/web.dart' as web;

Future<LockSession> _openUnlockedLock(VirtualClock clock, {required bool blurCovers}) async {
  final vault = MemoryProfileVault(clock);
  final lock = await LockSession.open(
    vault: vault,
    clock: clock,
    page: () => (hidden: false, focused: true, blurCovers: blurCovers),
  );
  final created = await lock.create(
    '583927',
    initial: [
      Put(StoredKey.idRecord.pattern, Uint8List.fromList([1])),
    ],
  );
  expect(created, isA<Ok<void, LockFailure>>());
  return lock;
}

void main() {
  test('blur on touch devices covers immediately with DOM cover and pointerdown/focus uncovers', () async {
    final clock = VirtualClock(const Instant(1790000000000));
    final lock = await _openUnlockedLock(clock, blurCovers: true);
    addTearDown(lock.dispose);
    wirePageEvents(lock);

    web.window.dispatchEvent(web.Event('blur'));
    expect(lock.covered, isTrue);
    expect(web.document.querySelector('[data-ilchon-cover]'), isNotNull);

    web.document.dispatchEvent(web.Event('pointerdown'));
    expect(lock.covered, isFalse);
    expect(web.document.querySelector('[data-ilchon-cover]'), isNull);

    await clock.advance(const Duration(seconds: 2));
    web.window.dispatchEvent(web.Event('blur'));
    expect(lock.covered, isTrue);
    expect(web.document.querySelector('[data-ilchon-cover]'), isNotNull);

    web.window.dispatchEvent(web.Event('focus'));
    expect(lock.covered, isFalse);
    expect(web.document.querySelector('[data-ilchon-cover]'), isNull);
  });

  test('click starts tap grace so blur within 1000ms does not cover', () async {
    final clock = VirtualClock(const Instant(1790000000000));
    final lock = await _openUnlockedLock(clock, blurCovers: true);
    addTearDown(lock.dispose);
    wirePageEvents(lock);

    web.document.dispatchEvent(web.Event('click'));
    await clock.advance(const Duration(milliseconds: 500));
    web.window.dispatchEvent(web.Event('blur'));
    expect(lock.covered, isFalse);
    expect(web.document.querySelector('[data-ilchon-cover]'), isNull);

    await clock.advance(const Duration(milliseconds: 600));
    web.window.dispatchEvent(web.Event('blur'));
    expect(lock.covered, isTrue);
    expect(web.document.querySelector('[data-ilchon-cover]'), isNotNull);
  });

  test('pagehide covers and dispose cleans up DOM cover and listeners', () async {
    final clock = VirtualClock(const Instant(1790000000000));
    final lock = await _openUnlockedLock(clock, blurCovers: false);
    wirePageEvents(lock);

    web.window.dispatchEvent(web.Event('pagehide'));
    expect(lock.covered, isTrue);
    expect(web.document.querySelector('[data-ilchon-cover]'), isNotNull);

    lock.dispose();
    expect(web.document.querySelector('[data-ilchon-cover]'), isNull);
  });

  test('intercepts password type via setAttribute and type setter synchronously and restores on dispose', () async {
    final clock = VirtualClock(const Instant(1790000000000));
    final lock = await _openUnlockedLock(clock, blurCovers: false);
    addTearDown(lock.dispose);
    wirePageEvents(lock);

    final input1 = web.document.createElement('input') as web.HTMLInputElement;
    addTearDown(() => input1.remove());
    web.document.body!.appendChild(input1);
    input1.setAttribute('type', 'password');
    expect(input1.type, 'text');
    expect(input1.autocomplete, 'off');
    expect(input1.style.getPropertyValue('-webkit-text-security'), 'disc');

    final input2 = web.document.createElement('input') as web.HTMLInputElement;
    addTearDown(() => input2.remove());
    web.document.body!.appendChild(input2);
    input2.type = 'password';
    expect(input2.type, 'text');
    expect(input2.autocomplete, 'off');
    expect(input2.style.getPropertyValue('-webkit-text-security'), 'disc');

    input2.type = 'search';
    input2.setAttribute('data-k', 'v');
    expect(input2.type, 'search');
    expect(input2.getAttribute('data-k'), 'v');

    lock.dispose();
    final afterDispose1 = web.document.createElement('input') as web.HTMLInputElement;
    final afterDispose2 = web.document.createElement('input') as web.HTMLInputElement;
    addTearDown(() => afterDispose1.remove());
    addTearDown(() => afterDispose2.remove());
    afterDispose1.type = 'password';
    afterDispose2.setAttribute('type', 'password');
    expect(afterDispose1.type, 'password');
    expect(afterDispose2.type, 'password');
  });

  test('dismissBootSplash marks #boot done immediately and removes it after the fade', () async {
    final boot = web.document.createElement('div') as web.HTMLDivElement..id = 'boot';
    addTearDown(() => boot.remove());
    web.document.body!.appendChild(boot);

    dismissBootSplash();
    expect(boot.hasAttribute('data-done'), isTrue);
    expect(web.document.getElementById('boot'), isNotNull);

    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(web.document.getElementById('boot'), isNull);
  });
}
