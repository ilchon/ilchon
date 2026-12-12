import 'dart:async';
import 'dart:js_interop';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:web/web.dart' as web;

import 'wallet_launch.dart';

/// How the browser page looks right now, for the relock rules.
PageConditions readPage() => (hidden: web.document.hidden, focused: web.document.hasFocus(), blurCovers: false);

/// Reloads the page, so the keys and everything read from the store leave memory.
void reloadPage() => web.window.location.reload();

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
  web.document.addEventListener(
    'visibilitychange',
    zone.bindUnaryCallbackGuarded((web.Event _) {
      final hidden = web.document.hidden;
      lock.pageEvent(hidden ? const RelockHide() : const RelockShow());
      if (core != null) unawaited(core.setHidden(hidden));
    }).toJS,
  );
  web.window.addEventListener(
    'blur',
    zone.bindUnaryCallbackGuarded((web.Event _) => lock.pageEvent(const RelockBlur())).toJS,
  );
  web.window.addEventListener(
    'focus',
    zone.bindUnaryCallbackGuarded((web.Event _) => lock.pageEvent(const RelockFocus())).toJS,
  );
}
