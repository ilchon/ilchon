import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:web/web.dart' as web;

/// 브라우저 기록을 [HistoryPort]로 쓴다. 주소는 바꾸지 않고 겹의 토큰만 `history.state`에 둔다.
final class WebHistory implements HistoryPort {
  WebHistory() {
    // 한 항목 기록 대신 항목마다 serialCount를 매기는 기록을 쓴다.
    SystemNavigator.selectMultiEntryHistory();
  }

  static final Uri _root = Uri(path: '/');

  @override
  int get serial {
    final state = web.window.history.state;
    if (state == null || !state.isA<JSObject>()) return 0;
    final count = (state as JSObject).getProperty<JSAny?>('serialCount'.toJS);
    return count.isA<JSNumber>() ? (count as JSNumber).toDartInt : 0;
  }

  @override
  void push(String token) {
    SystemNavigator.routeInformationUpdated(uri: _root, state: token, replace: false);
  }

  @override
  void replace(String? token) {
    SystemNavigator.routeInformationUpdated(uri: _root, state: token, replace: true);
  }

  @override
  void back() => web.window.history.back();
}
