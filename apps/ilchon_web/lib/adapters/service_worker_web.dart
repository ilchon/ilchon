import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Starts offline caching once the first deployment frame has been drawn.
void registerServiceWorkerAfterFirstFrame() {
  if (!web.window.isSecureContext) return;
  web.window.addEventListener(
    'flutter-first-frame',
    ((web.Event _) => unawaited(_register())).toJS,
    web.AddEventListenerOptions(once: true),
  );
}

Future<void> _register() async {
  try {
    await web.window.navigator.serviceWorker
        .register('/sw.js'.toJS, web.RegistrationOptions(scope: '/', updateViaCache: 'none'))
        .toDart;
  } catch (_) {
    // The app can still run when a browser blocks service worker registration.
  }
}
