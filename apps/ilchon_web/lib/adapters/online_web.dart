import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Whether the browser is online, from `navigator.onLine` and the window's `online` and `offline` events.
ValueNotifier<bool> watchOnline() {
  final online = ValueNotifier<bool>(web.window.navigator.onLine);
  final zone = Zone.current;
  web.window.addEventListener('online', zone.bindUnaryCallbackGuarded((web.Event _) => online.value = true).toJS);
  web.window.addEventListener('offline', zone.bindUnaryCallbackGuarded((web.Event _) => online.value = false).toJS);
  return online;
}
