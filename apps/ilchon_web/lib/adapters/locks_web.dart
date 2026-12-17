import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:ilchon_core/ilchon_core.dart' hide BuildKind;
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:web/web.dart' as web;

import '../build_kind.dart';

/// Only dev builds select a profile namespace from the URL (SH-LIFE-05).
String profileLockNamespace(BuildKind kind, Uri page) =>
    kind == BuildKind.dev && (page.queryParameters['p']?.isNotEmpty ?? false) ? page.queryParameters['p']! : 'default';

/// A page-lifetime exclusive profile lock, acquired before opening storage.
final class WebProfileLock implements ProfileLock {
  WebProfileLock({required this.namespace, web.Window? window, this.reload}) : _window = window ?? web.window;

  final String namespace;
  final web.Window _window;
  final void Function()? reload;
  Future<Result<void, NetFailure>>? _acquisition;
  JSPromise<JSAny?>? _request;
  final _hold = Completer<JSAny?>();
  bool _held = false;
  bool _lost = false;
  bool _checking = false;
  bool _reloading = false;

  String get name => 'ilchon-profile:$namespace';

  /// May be passed to core.start only after acquisition, while the lock is still valid.
  bool get lockHeld => _held && !_lost && !_reloading;

  bool get lockLost => _lost;

  JSAny? get _manager => _window.navigator.getProperty<JSAny?>('locks'.toJS);

  @override
  bool get supported => _manager != null;

  @override
  bool get held => lockHeld;

  @override
  bool get lost => lockLost;

  /// Waits at most 2,000 ms. Repeated calls observe the same acquisition.
  Future<Result<void, NetFailure>> acquire() => _acquisition ??= _acquire();

  Future<Result<void, NetFailure>> _acquire() async {
    final acquired = Completer<Result<void, NetFailure>>();
    final abort = web.AbortController();
    Timer? timer;
    void ended() {
      timer?.cancel();
      _lost = true;
      _held = false;
      if (!acquired.isCompleted) {
        acquired.complete(Err(abort.signal.aborted ? NetFailure.profileOpenElsewhere : NetFailure.storageUnavailable));
      }
    }

    try {
      final manager = _manager;
      if (manager == null) return const Err(NetFailure.lockUnsupported);
      timer = Timer(const Duration(milliseconds: 2000), () => abort.abort());
      _request = (manager as web.LockManager).request(
        name,
        web.LockOptions(mode: 'exclusive', signal: abort.signal),
        ((web.Lock? lock) {
          if (lock == null) {
            ended();
            return _hold.future.toJS;
          }
          timer?.cancel();
          _held = true;
          _wireResumeChecks();
          acquired.complete(const Ok(null));
          return _hold.future.toJS;
        }).toJS,
      );
      // WebKit can reject this Promise after granting the lock when suspending the page.
      unawaited(_request!.toDart.then<void>((_) => ended(), onError: (Object _, StackTrace _) => ended()));
      return await acquired.future;
    } catch (_) {
      ended();
      return const Err(NetFailure.storageUnavailable);
    }
  }

  void _wireResumeChecks() {
    _window.addEventListener(
      'pageshow',
      ((web.PageTransitionEvent event) {
        if (event.persisted) unawaited(_checkResume());
      }).toJS,
    );
    _window.document.addEventListener(
      'visibilitychange',
      ((web.Event _) {
        if (!_window.document.hidden) unawaited(_checkResume());
      }).toJS,
    );
  }

  Future<void> _checkResume() async {
    if (_reloading || _checking) return;
    _checking = true;
    try {
      if (!await verifyHeld()) reloadOnce();
    } finally {
      _checking = false;
    }
  }

  @override
  Future<bool> verifyHeld() async {
    if (!lockHeld) return false;
    try {
      final snapshot = await _window.navigator.locks.query().toDart;
      if (!snapshot.held.toDart.any((lock) => lock.name == name)) _lost = true;
    } catch (_) {
      _lost = true;
    }
    return lockHeld;
  }

  /// The browser conformance executable can return its own held lock as it enters the page cache.
  void releaseWhenCachedForConformance() {
    if (!const bool.fromEnvironment('ILCHON_MDK_CONFORMANCE') || !lockHeld) {
      throw StateError('conformance_lock_not_held');
    }
    _window.addEventListener(
      'pagehide',
      ((web.PageTransitionEvent event) {
        if (event.persisted && lockHeld && !_hold.isCompleted) _hold.complete(null);
      }).toJS,
      web.AddEventListenerOptions(once: true),
    );
  }

  /// Reloads at most once, shared by the shell's lock check and the host's revision check.
  void reloadOnce() {
    if (_reloading) return;
    _reloading = true;
    final reload = this.reload;
    if (reload == null) {
      _window.location.reload();
    } else {
      reload();
    }
  }
}
