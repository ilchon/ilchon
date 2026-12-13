import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:web/web.dart' as web;

import 'wallet_launch.dart';

bool _isTouchDevice() => web.window.matchMedia('(hover: none) and (pointer: coarse)').matches;

void _showDomCover() {
  if (web.document.querySelector('[data-ilchon-cover]') != null) return;
  final body = web.document.body;
  if (body == null) return;
  final cover = web.document.createElement('div') as web.HTMLDivElement
    ..setAttribute('aria-hidden', 'true')
    ..setAttribute('data-ilchon-cover', '');
  cover.style
    ..position = 'fixed'
    ..top = '0'
    ..right = '0'
    ..bottom = '0'
    ..left = '0'
    ..zIndex = '2147483647'
    ..backgroundColor = '#ffffff'
    ..pointerEvents = 'auto'
    ..visibility = 'visible';
  body.appendChild(cover);
}

void _hideDomCover() {
  web.document.querySelector('[data-ilchon-cover]')?.remove();
}

var _passwordMaskRefs = 0;
void Function()? _restorePasswordMask;

bool _isAsciiIgnoreCase(JSAny? value, String expected) =>
    value != null && value.isA<JSString>() && (value as JSString).toDart.toLowerCase() == expected;

void _applyPinInputMask(web.HTMLInputElement input, JSFunction origSetAttribute) {
  origSetAttribute.callAsFunction(input, 'autocomplete'.toJS, 'off'.toJS);
  input.style.setProperty('-webkit-text-security', 'disc');
}

void _maskExistingPasswordInputs(JSFunction origSetAttribute) {
  final inputs = web.document.querySelectorAll('input[type="password"]');
  for (var i = 0; i < inputs.length; i++) {
    final node = inputs.item(i);
    if (node == null || !node.isA<web.HTMLInputElement>()) continue;
    origSetAttribute.callAsFunction(node, 'type'.toJS, 'text'.toJS);
    _applyPinInputMask(node as web.HTMLInputElement, origSetAttribute);
  }
}

void Function() _acquirePasswordInputMask() {
  if (_passwordMaskRefs == 0) {
    final objectCtor = globalContext.getProperty<JSObject>('Object'.toJS);
    final elementProto = globalContext.getProperty<JSObject>('Element'.toJS).getProperty<JSObject>('prototype'.toJS);
    final inputProto = globalContext
        .getProperty<JSObject>('HTMLInputElement'.toJS)
        .getProperty<JSObject>('prototype'.toJS);
    final origSetAttribute = elementProto.getProperty<JSFunction>('setAttribute'.toJS);
    final origTypeDesc = objectCtor.callMethod<JSObject?>('getOwnPropertyDescriptor'.toJS, inputProto, 'type'.toJS);

    _maskExistingPasswordInputs(origSetAttribute);

    final patchedSetAttribute = ((JSAny? self, JSAny? name, JSAny? value) {
      if (self != null &&
          self.isA<web.HTMLInputElement>() &&
          _isAsciiIgnoreCase(name, 'type') &&
          _isAsciiIgnoreCase(value, 'password')) {
        origSetAttribute.callAsFunction(self, 'type'.toJS, 'text'.toJS);
        _applyPinInputMask(self as web.HTMLInputElement, origSetAttribute);
        return null;
      }
      return origSetAttribute.callAsFunction(self, name, value);
    }).toJSCaptureThis;
    elementProto.setProperty('setAttribute'.toJS, patchedSetAttribute);

    if (origTypeDesc != null) {
      final origTypeGet = origTypeDesc.getProperty<JSAny?>('get'.toJS);
      final origTypeSet = origTypeDesc.getProperty<JSAny?>('set'.toJS);
      if (origTypeSet != null && origTypeSet.isA<JSFunction>()) {
        final typeSetter = origTypeSet as JSFunction;
        final patchedTypeSet = ((JSAny? self, JSAny? value) {
          if (self != null && self.isA<web.HTMLInputElement>() && _isAsciiIgnoreCase(value, 'password')) {
            typeSetter.callAsFunction(self, 'text'.toJS);
            _applyPinInputMask(self as web.HTMLInputElement, origSetAttribute);
            return;
          }
          typeSetter.callAsFunction(self, value);
        }).toJSCaptureThis;
        final nextDesc = JSObject()
          ..setProperty('configurable'.toJS, true.toJS)
          ..setProperty('enumerable'.toJS, origTypeDesc.getProperty<JSAny?>('enumerable'.toJS))
          ..setProperty('get'.toJS, origTypeGet)
          ..setProperty('set'.toJS, patchedTypeSet);
        objectCtor.callMethod<JSAny?>('defineProperty'.toJS, inputProto, 'type'.toJS, nextDesc);
      }
    }

    _restorePasswordMask = () {
      elementProto.setProperty('setAttribute'.toJS, origSetAttribute);
      if (origTypeDesc != null) {
        objectCtor.callMethod<JSAny?>('defineProperty'.toJS, inputProto, 'type'.toJS, origTypeDesc);
      }
      _restorePasswordMask = null;
    };
  }
  _passwordMaskRefs++;
  var released = false;
  return () {
    if (released) return;
    released = true;
    if (_passwordMaskRefs > 0) _passwordMaskRefs--;
    if (_passwordMaskRefs == 0) _restorePasswordMask?.call();
  };
}

/// How the browser page looks right now, for the relock rules.
PageConditions readPage() =>
    (hidden: web.document.hidden, focused: web.document.hasFocus(), blurCovers: _isTouchDevice());

/// Reloads the page after painting the privacy cover, so keys and state leave memory.
void reloadPage() {
  _showDomCover();
  var done = false;
  void finish() {
    if (done) return;
    done = true;
    final root = web.document.documentElement;
    if (root != null && root.isA<web.HTMLElement>()) {
      (root as web.HTMLElement).style.visibility = 'hidden';
    }
    web.window.location.reload();
  }

  if (web.document.hidden) {
    finish();
    return;
  }
  Timer(const Duration(milliseconds: 150), finish);
  web.window.requestAnimationFrame(
    ((JSNumber _) {
      if (done) return;
      web.window.requestAnimationFrame(((JSNumber _) => finish()).toJS);
    }).toJS,
  );
}

/// Marks the static HTML boot splash done after Flutter paints its first frame and removes it after its fade.
void dismissBootSplash() {
  final boot = web.document.getElementById('boot');
  if (boot == null) return;
  boot.setAttribute('data-done', '');
  Timer(const Duration(milliseconds: 180), () => boot.remove());
}

Future<bool> openWalletLink(String uri, Clock clock) {
  const visibilityChange = web.EventStreamProvider<web.Event>('visibilitychange');
  return launchWallet(
    uri,
    clock: clock,
    pageHidden: visibilityChange.forTarget(web.document).where((_) => web.document.hidden),
    navigate: (link) => web.window.location.assign(link),
  );
}

/// Gives the page's hide, show, blur and focus events to [lock], and the hidden state to [core]'s visible-time
/// accounting.
void wirePageEvents(LockSession lock, [RealCore? core]) {
  final zone = Zone.current;
  if (core != null) unawaited(core.setHidden(web.document.hidden));
  if (lock.covered) _showDomCover();
  final coverSub = lock.coverChanges.listen((covered) => covered ? _showDomCover() : _hideDomCover());
  final releasePasswordMask = _acquirePasswordInputMask();

  final onVisibilityChange = zone.bindUnaryCallbackGuarded((web.Event _) {
    final hidden = web.document.hidden;
    lock.pageEvent(hidden ? const RelockHide() : const RelockShow());
    if (core != null) unawaited(core.setHidden(hidden));
  }).toJS;
  final onPageHide = zone.bindUnaryCallbackGuarded((web.Event _) => lock.pageEvent(const RelockHide())).toJS;
  final onPageShow = zone.bindUnaryCallbackGuarded((web.Event _) {
    if (!web.document.hidden) lock.pageEvent(const RelockShow());
  }).toJS;
  final onBlur = zone.bindUnaryCallbackGuarded((web.Event event) {
    if (event.target == web.window) lock.pageEvent(const RelockBlur());
  }).toJS;
  final onFocus = zone.bindUnaryCallbackGuarded((web.Event event) {
    if (event.target == web.window) lock.pageEvent(const RelockFocus());
  }).toJS;
  final onPointerDown = zone.bindUnaryCallbackGuarded((web.Event _) => lock.pageEvent(const RelockTouch())).toJS;
  final onClick = zone.bindUnaryCallbackGuarded((web.Event _) => lock.pageEvent(const RelockTap())).toJS;
  final onKeyDown = zone.bindUnaryCallbackGuarded((web.Event event) {
    if (!event.isA<web.KeyboardEvent>()) return;
    final key = (event as web.KeyboardEvent).key;
    if (key != 'Enter' && key != ' ') return;
    final target = event.target;
    if (target != null && target.isA<web.HTMLElement>()) {
      final element = target as web.HTMLElement;
      final tag = element.tagName;
      if (element.isContentEditable || tag == 'INPUT' || tag == 'TEXTAREA') return;
    }
    lock.pageEvent(const RelockTap());
  }).toJS;

  final capture = true.toJS;
  web.document.addEventListener('visibilitychange', onVisibilityChange);
  web.window.addEventListener('pagehide', onPageHide);
  web.window.addEventListener('pageshow', onPageShow);
  web.window.addEventListener('blur', onBlur);
  web.window.addEventListener('focus', onFocus);
  web.document.addEventListener('pointerdown', onPointerDown, capture);
  web.document.addEventListener('click', onClick, capture);
  web.document.addEventListener('keydown', onKeyDown, capture);

  lock.changes.listen(
    null,
    onDone: () {
      web.document.removeEventListener('visibilitychange', onVisibilityChange);
      web.window.removeEventListener('pagehide', onPageHide);
      web.window.removeEventListener('pageshow', onPageShow);
      web.window.removeEventListener('blur', onBlur);
      web.window.removeEventListener('focus', onFocus);
      web.document.removeEventListener('pointerdown', onPointerDown, capture);
      web.document.removeEventListener('click', onClick, capture);
      web.document.removeEventListener('keydown', onKeyDown, capture);
      releasePasswordMask();
      unawaited(coverSub.cancel());
      _hideDomCover();
    },
  );
}
