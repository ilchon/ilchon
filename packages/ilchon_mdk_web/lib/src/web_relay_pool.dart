import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:web/web.dart' as web;
import 'package:web_socket_channel/html.dart';

import 'relay_protocol.dart';

/// Shares one browser WebSocket per relay address.
final class WebRelayPool implements RelayPool, RelayReconnect {
  /// The optional clock and scheduler let callers control elapsed time and timers together.
  /// Event size limits can be supplied from relay metadata already known to the caller.
  WebRelayPool({
    int Function()? nowMs,
    void Function() Function(Duration, void Function())? schedule,
    double Function()? random,
    Map<String, int> eventSizeLimits = const {},
  }) : _nowMs = nowMs ?? _elapsedClock(),
       _schedule = schedule ?? _timer,
       _random = random ?? Random().nextDouble,
       _eventSizeLimits = Map.unmodifiable(eventSizeLimits);

  final int Function() _nowMs;
  final void Function() Function(Duration, void Function()) _schedule;
  final double Function() _random;
  final Map<String, int> _eventSizeLimits;
  final _signals = StreamController<RelaySignal>.broadcast();
  final _sockets = <String, _RelaySocket>{};
  int _subscriptionSerial = 0;

  static int Function() _elapsedClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsedMilliseconds;
  }

  static void Function() _timer(Duration delay, void Function() callback) => Timer(delay, callback).cancel;

  @override
  Stream<RelaySignal> get signals => _signals.stream;

  @override
  bool isOpen(String relay) => _sockets[relay]?.available == true;

  @override
  int? maxEventBytes(String relay) => _eventSizeLimits[relay];

  @override
  Future<void> connect(Set<String> relays) async {
    for (final relay in relays) {
      _socket(relay).keepOpen();
    }
  }

  @override
  void wakeDisconnectedRelays() {
    for (final socket in _sockets.values) {
      socket.wakeDisconnected();
    }
  }

  @override
  bool publish(String relay, NostrEvent event) => _sockets[relay]?.publish(event) ?? false;

  @override
  void subscribe(String relay, String subscription, JsonMap filter) {
    _sockets[relay]?.subscribe(subscription, filter);
  }

  @override
  void unsubscribe(String relay, String subscription) {
    _sockets[relay]?.unsubscribe(subscription);
  }

  @override
  Future<RelayRead> query(List<String> relays, JsonMap filter, {required Duration timeout}) async {
    if (relays.isEmpty || timeout <= Duration.zero) return const RelayRead([], completed: false);
    final encodedFilter = jsonEncode(filter);
    final sockets = relays.toSet().map(_socket).toList();
    final hasOpenSocket = sockets.any((socket) => socket.isOpen);
    final activeSockets = [
      for (final socket in sockets)
        if (!hasOpenSocket || !socket.waitingToReconnect) socket,
    ];
    if (activeSockets.isEmpty) return const RelayRead([], completed: false);
    if (activeSockets.length == 1) return activeSockets.single.query(encodedFilter, timeout);

    final done = Completer<RelayRead>();
    final cancelSlow = Completer<void>();
    final events = <String, NostrEvent>{};
    var remaining = activeSockets.length;
    var anyCompleted = false;
    void Function()? cancelGrace;
    int? graceDeadlineMs;

    void finish() {
      cancelGrace?.call();
      cancelGrace = null;
      if (!cancelSlow.isCompleted) cancelSlow.complete();
      if (!done.isCompleted) {
        done.complete(RelayRead(List.unmodifiable(events.values), completed: anyCompleted));
      }
    }

    void updateGrace() {
      // One responsive relay should not wait out a dead relay's full timeout window.
      if (!anyCompleted || remaining == 0 || done.isCompleted) return;
      final grace = events.isNotEmpty ? const Duration(seconds: 2) : const Duration(seconds: 4);
      if (grace >= timeout) return;
      final desiredDeadline = _nowMs() + grace.inMilliseconds;
      if (graceDeadlineMs != null && desiredDeadline >= graceDeadlineMs!) return;
      cancelGrace?.call();
      graceDeadlineMs = desiredDeadline;
      cancelGrace = _schedule(grace, finish);
    }

    for (final socket in activeSockets) {
      unawaited(
        socket
            .query(encodedFilter, timeout, cancel: cancelSlow.future)
            .then(
              (read) {
                for (final event in read.events) {
                  events[event.id] = event;
                }
                if (read.completed) anyCompleted = true;
                remaining--;
                if (remaining == 0) {
                  finish();
                } else {
                  updateGrace();
                }
              },
              onError: (Object _) {
                remaining--;
                if (remaining == 0) {
                  finish();
                } else {
                  updateGrace();
                }
              },
            ),
      );
    }
    return done.future;
  }

  /// Finds a verified event on any relay. Absence requires EOSE from every relay;
  /// an unfinished search yields null. A positive result closes the other reads.
  Future<bool?> hasVerified(
    List<String> relays,
    JsonMap filter, {
    required Future<bool> Function(NostrEvent) verify,
    required Duration timeout,
  }) async {
    if (relays.isEmpty || timeout <= Duration.zero) return null;
    final encoded = jsonEncode(filter);
    final stop = Completer<void>();
    final found = Completer<bool?>();
    Future<bool> read(String relay) async {
      final result = await _socket(relay).query(encoded, timeout, cancel: stop.future);
      for (final event in result.events) {
        if (found.isCompleted) break;
        if (await verify(event)) {
          if (!found.isCompleted) found.complete(true);
          break;
        }
      }
      return result.completed;
    }

    final finished = Future.wait(relays.toSet().map(read))
        .then<bool?>((results) => results.every((completed) => completed) ? false : null);
    try {
      return await Future.any([found.future, finished]);
    } finally {
      stop.complete();
      if (!found.isCompleted) found.complete(null);
    }
  }

  @override
  Future<void> close() async {
    for (final socket in _sockets.values.toList()) {
      socket.stop();
    }
    _sockets.clear();
  }

  _RelaySocket _socket(String relay) => _sockets.putIfAbsent(relay, () => _RelaySocket(this, relay));

  String _nextSubscription() => 'req:${_subscriptionSerial++}';

  void _release(_RelaySocket socket) {
    if (identical(_sockets[socket.relay], socket)) _sockets.remove(socket.relay);
  }
}

final class _RelaySocket {
  _RelaySocket(this._pool, this.relay);

  final WebRelayPool _pool;
  final String relay;
  final _silence = RelaySilence();
  final _liveIds = <String, String>{};
  final _subscriptions = <String, String>{};
  final _queries = <String, _PendingRead>{};
  HtmlWebSocketChannel? _channel;
  StreamSubscription<Object?>? _messages;
  bool _opened = false;
  bool _keepOpen = false;
  int _failures = 0;
  void Function()? _retry;
  void Function()? _silenceCheck;

  bool get isOpen => _channel?.innerWebSocket.readyState == web.WebSocket.OPEN;
  bool get available => _keepOpen && isOpen;
  bool get waitingToReconnect => _retry != null;

  void keepOpen() {
    if (!_keepOpen && isOpen) _pool._signals.add(RelayOpened(relay));
    _keepOpen = true;
    _ensureSocket();
  }

  void wakeDisconnected() {
    final cancelRetry = _retry;
    if (!_keepOpen || _channel != null || cancelRetry == null) return;
    cancelRetry();
    _retry = null;
    _failures = 0;
    _ensureSocket();
  }

  bool publish(NostrEvent event) {
    if (!available) return false;
    final sent = _send(jsonEncode(['EVENT', event.toJson()]));
    if (sent && isOpen) {
      _silence.sentEvent(event.id, _pool._nowMs());
      _checkLater();
    }
    return sent;
  }

  void subscribe(String subscription, JsonMap filter) {
    if (!available) return;
    final encodedFilter = jsonEncode(filter);
    final id = _liveIds.putIfAbsent(subscription, _pool._nextSubscription);
    _subscriptions[id] = subscription;
    _sendRequest(id, encodedFilter);
  }

  void unsubscribe(String subscription) {
    final id = _liveIds.remove(subscription);
    if (id == null) return;
    _subscriptions.remove(id);
    _closeRequest(id);
  }

  Future<RelayRead> query(String filter, Duration timeout, {Future<void>? cancel}) {
    if (waitingToReconnect) return Future.value(const RelayRead([], completed: false));
    final id = _pool._nextSubscription();
    final read = _PendingRead(filter);
    _queries[id] = read;
    read.cancelTimeout = _pool._schedule(timeout, () => _finishQuery(id, completed: false));
    if (cancel != null) {
      unawaited(cancel.whenComplete(() => _finishQuery(id, completed: false)));
    }
    if (isOpen) {
      _sendRequest(id, filter);
    } else {
      _ensureSocket();
    }
    return read.result.future;
  }

  void stop() {
    _keepOpen = false;
    _retry?.call();
    _retry = null;
    _detach();
    _finishAllQueries();
  }

  void _ensureSocket() {
    if (_channel != null || _retry != null) return;
    final HtmlWebSocketChannel channel;
    try {
      channel = HtmlWebSocketChannel.connect(relay);
    } on Object {
      _connectionFailed();
      return;
    }

    _channel = channel;
    void disconnected() {
      if (identical(_channel, channel)) _connectionFailed();
    }

    _messages = channel.stream.listen(
      (Object? data) {
        if (data is String) _onText(data);
      },
      onError: (Object _) => disconnected(),
      onDone: disconnected,
    );
    unawaited(
      channel.ready.then((_) {
        if (!identical(_channel, channel)) return;
        _opened = true;
        _failures = 0;
        if (_keepOpen) _pool._signals.add(RelayOpened(relay));
        for (final entry in _queries.entries.toList()) {
          if (!isOpen) break;
          _sendRequest(entry.key, entry.value.filter);
        }
      }, onError: (Object _) => disconnected()),
    );
  }

  bool _send(String text) {
    final socket = _channel?.innerWebSocket;
    if (socket == null || socket.readyState != web.WebSocket.OPEN) return false;
    try {
      // Publish must distinguish an attempted send from a queued or unsent event.
      socket.send(text.toJS);
    } on Object {
      _connectionFailed();
    }
    return true;
  }

  void _sendRequest(String id, String encodedFilter) {
    if (_send('["REQ",${jsonEncode(id)},$encodedFilter]') && isOpen) {
      _silence.sentRequest(id, _pool._nowMs());
      _checkLater();
    }
  }

  void _closeRequest(String id) {
    _silence.cancelRequest(id);
    _send(jsonEncode(['CLOSE', id]));
  }

  void _onText(String text) {
    final frame = RelayFrame.parse(relay, text);
    if (frame == null) return;
    _silence.received(frame, _pool._nowMs());
    switch (frame.signal) {
      case final RelayOk ok:
        if (_keepOpen) _pool._signals.add(ok);
      case RelayReceived(:final subscription, :final event):
        final read = _queries[subscription];
        final liveId = _subscriptions[subscription];
        if (read != null) {
          read.events[event.id] = event;
        } else if (liveId != null) {
          _pool._signals.add(RelayReceived(relay, liveId, event));
        }
      case RelayEose(:final subscription):
        final liveId = _subscriptions[subscription];
        if (liveId != null) {
          _pool._signals.add(RelayEose(relay, liveId));
        } else {
          _finishQuery(subscription, completed: true);
        }
      case RelayClosed(:final subscription, :final prefix):
        final liveId = _subscriptions.remove(subscription);
        if (liveId != null) {
          _liveIds.remove(liveId);
          _pool._signals.add(RelayClosed(relay, liveId, prefix));
        } else {
          _finishQuery(subscription, completed: false, sendClose: false);
        }
      case null || RelayOpened() || RelayDisconnected():
        break;
    }
  }

  void _finishQuery(String id, {required bool completed, bool sendClose = true}) {
    final read = _queries.remove(id);
    if (read == null) return;
    read.cancelTimeout();
    if (sendClose) _closeRequest(id);
    read.result.complete(RelayRead(List.unmodifiable(read.events.values), completed: completed));
    if (!_keepOpen && _queries.isEmpty) {
      _detach();
      _pool._release(this);
    }
  }

  void _finishAllQueries() {
    for (final id in _queries.keys.toList()) {
      _finishQuery(id, completed: false, sendClose: false);
    }
  }

  void _checkLater() {
    if (_silenceCheck != null || !_silence.awaitingReply) return;
    _silenceCheck = _pool._schedule(const Duration(seconds: 3), () {
      _silenceCheck = null;
      if (_silence.shouldReconnect(_pool._nowMs())) {
        _connectionFailed();
      } else {
        _checkLater();
      }
    });
  }

  void _connectionFailed() {
    final wasOpen = _opened;
    _detach();
    _finishAllQueries();
    if (!_keepOpen) {
      _pool._release(this);
      return;
    }
    if (wasOpen) _pool._signals.add(RelayDisconnected(relay));
    final delay = Duration(milliseconds: RelayPolicy.reconnectDelay(_failures, _pool._random()));
    _retry = _pool._schedule(delay, () {
      _retry = null;
      _failures++;
      _ensureSocket();
    });
  }

  void _detach() {
    _silenceCheck?.call();
    _silenceCheck = null;
    _silence.reset();
    _liveIds.clear();
    _subscriptions.clear();
    _opened = false;
    final channel = _channel;
    _channel = null;
    unawaited(_messages?.cancel());
    _messages = null;
    // Close the underlying socket even if the browser is still connecting.
    channel?.innerWebSocket.close();
  }
}

final class _PendingRead {
  _PendingRead(this.filter);
  final String filter;
  final events = <String, NostrEvent>{};
  final result = Completer<RelayRead>();
  late final void Function() cancelTimeout;
}
