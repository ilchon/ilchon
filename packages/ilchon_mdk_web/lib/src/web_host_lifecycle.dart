import 'dart:async';
import 'dart:js_interop';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:web/web.dart' as web;

/// Browser page signals for the host's wake and bfcache checks.
final class WebHostLifecycle implements HostLifecycle {
  WebHostLifecycle({web.Window? window, web.Document? document})
    : _window = window ?? web.window,
      _document = document ?? (window ?? web.window).document {
    _document.addEventListener('visibilitychange', _onVisibility);
    _window.addEventListener('pagehide', _onPageHide);
    _window.addEventListener('pageshow', _onPageShow);
    _window.addEventListener('online', _onOnline);
  }

  final web.Window _window;
  final web.Document _document;
  final _signals = StreamController<LifecycleSignal>.broadcast();

  late final _onVisibility = ((web.Event _) {
    final kind = _document.visibilityState == 'visible' ? LifecycleKind.visible : LifecycleKind.hidden;
    _signals.add(LifecycleSignal(kind));
  }).toJS;
  late final _onPageHide = ((web.PageTransitionEvent event) {
    _signals.add(LifecycleSignal(LifecycleKind.pagehide, persisted: event.persisted));
  }).toJS;
  late final _onPageShow = ((web.PageTransitionEvent event) {
    _signals.add(LifecycleSignal(LifecycleKind.pageshow, persisted: event.persisted));
  }).toJS;
  late final _onOnline = ((web.Event _) {
    _signals.add(const LifecycleSignal(LifecycleKind.online));
  }).toJS;

  @override
  Stream<LifecycleSignal> get signals => _signals.stream;

  @override
  void reload() => _window.location.reload();

  /// Detaches the browser listeners and ends the signal stream.
  Future<void> dispose() {
    _document.removeEventListener('visibilitychange', _onVisibility);
    _window.removeEventListener('pagehide', _onPageHide);
    _window.removeEventListener('pageshow', _onPageShow);
    _window.removeEventListener('online', _onOnline);
    return _signals.close();
  }
}
