import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

Future<Never> pauseAtSessionCheckpoint(String point) {
  web.console.info('ILCHON_TEST_A10_POINT $point'.toJS);
  return Completer<Never>().future;
}

void markSessionImageWriteForCrashProbe() {
  final listener = globalContext.getProperty<JSFunction?>('ilchonTestA10SessionImageWrite'.toJS);
  listener?.callAsFunction();
}

bool consumeSessionTimerCrashProbe() {
  final key = 'ilchonTestA10SessionTimer'.toJS;
  if (!globalContext.hasProperty(key).toDart) return false;
  globalContext.delete(key);
  return true;
}
