import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';

typedef _Route = ({String relay, String key});
// MDK indexes the room and its history by the address stored in the signed route.
typedef _Subscription = ({JsonMap filter, String? group, String? revision, String sourceRelay});

typedef SessionHistoryCursor = ({int since, String generation});
typedef SessionHistoryAttempt = ({String group, String relay, String generation});

final class _HistoryRun {
  _HistoryRun(this.subscription, int limit) : first = _HistoryPage(limit);

  final _Subscription subscription;
  final _HistoryPage first;
  SessionHistoryCursor? cursor;
  bool waitingForFirstEose = true;
}

final class _HistoryPage {
  _HistoryPage(this.limit);

  final int limit;
  final _ids = <String>{};
  int? oldest;

  bool get full => _ids.length >= limit;

  void add(NostrEvent event) {
    if (full || !_ids.add(event.id)) return;
    final previous = oldest;
    if (previous == null || event.createdAt < previous) oldest = event.createdAt;
  }
}

/// Browser socket adapter for the subscriptions and publication requests issued by MDK.
final class SessionRelayTransport {
  SessionRelayTransport({
    required this.pool,
    required List<String> writeRelays,
    required List<String> lookupRelays,
    required this.nowSeconds,
    required this.onMessage,
    required this.beginHistory,
    required this.endHistory,
    required this.onGroupHistory,
    required this.onConnection,
    this.historyLimit = defaultHistoryLimit,
  }) : _writeRelays = {for (final url in writeRelays) _canonicalRelay(url): url},
       _allRelays = {
         for (final url in [...lookupRelays, ...writeRelays]) _canonicalRelay(url): url,
       } {
    _signals = pool.signals.listen(_onSignal);
  }

  static const defaultHistoryLimit = 500;

  static int configuredHistoryLimit({
    required bool testRelays,
    required bool useProductionHistoryLimit,
    int testLimit = const int.fromEnvironment('ILCHON_TEST_HISTORY_LIMIT', defaultValue: defaultHistoryLimit),
  }) => testRelays && !useProductionHistoryLimit ? testLimit : defaultHistoryLimit;

  final RelayPool pool;
  final Map<String, String> _writeRelays;
  final Map<String, String> _allRelays;
  final int Function() nowSeconds;
  final void Function(String relay, NostrEvent event) onMessage;
  final Future<SessionHistoryCursor?> Function(String group, String relay) beginHistory;
  final Future<bool> Function(SessionHistoryAttempt attempt, bool Function() isCurrent, {required bool stuck})
  endHistory;
  final void Function(String group) onGroupHistory;
  final void Function(bool reopened) onConnection;

  late final StreamSubscription<RelaySignal> _signals;
  final int historyLimit;
  final _subscriptions = <_Route, _Subscription>{};
  final _live = <_Route>{};
  final _history = <_Route, _HistoryRun>{};
  final _saturatedRoutes = <_Route>{};
  final _sequenced = <_Route>{};
  final _settledGroups = <String>{};
  final _refusedRoutes = <_Route>{};
  final _retries = <_Route, Timer>{};
  final _attempts = <(String, String), ({NostrEvent event, Completer<String> reply, bool secondary})>{};

  static String _canonicalRelay(String relay) {
    RelayUrl(relay);
    final uri = Uri.parse(relay).normalizePath();
    return uri
        .replace(scheme: uri.scheme.toLowerCase(), host: uri.host.toLowerCase(), path: uri.path == '/' ? '' : uri.path)
        .toString();
  }

  String? _configuredRelay(String relay, Map<String, String> routes) {
    try {
      return routes[_canonicalRelay(relay)];
    } on FormatException {
      return null;
    }
  }

  /// Resolves peer and room references to the configured write address.
  String? writeRelay(String relay) => _configuredRelay(relay, _writeRelays);

  Future<void> connectConfigured() => pool.connect(_allRelays.values.toSet());

  bool _isRelayListKind(Object? kind) => kind == 10002 || kind == 10050;

  Future<RelayRead> query(List<String> relays, JsonMap filter, {required Duration timeout}) {
    final kinds = filter['kinds'];
    final allowed = kinds is List<Object?> && kinds.isNotEmpty && kinds.every(_isRelayListKind)
        ? _allRelays
        : _writeRelays;
    final routes = {
      for (final raw in relays)
        if (_configuredRelay(raw, allowed) case final String url) url,
    };
    if (routes.isEmpty) return Future.value(const RelayRead([], completed: false));
    return pool.query(routes.toList(), filter, timeout: timeout);
  }

  Future<void> applySubscriptions(JsonMap input) async {
    final desired = <_Route, _Subscription>{
      if (input['replace_inbox'] != true)
        for (final MapEntry(key: route, value: subscription) in _subscriptions.entries)
          if (route.key == 'inbox') route: subscription,
    };
    for (final entry in (input['subscriptions']! as List).cast<JsonMap>()) {
      final key = entry['key']! as String;
      final filter = entry['filter']! as JsonMap;
      final group = entry['group'] as String?;
      final revision = entry['history_revision'] as String?;
      for (final raw in (entry['relays']! as List).cast<String>()) {
        if (writeRelay(raw) case final String url) {
          desired[(relay: url, key: key)] = (filter: filter, group: group, revision: revision, sourceRelay: raw);
        }
      }
    }
    for (final route in _subscriptions.keys.where((route) => !desired.containsKey(route))) {
      pool.unsubscribe(route.relay, route.key);
      _live.remove(route);
      _history.remove(route);
      _saturatedRoutes.remove(route);
      _sequenced.remove(route);
      _refusedRoutes.remove(route);
      _retries.remove(route)?.cancel();
      _settledGroups.remove(_subscriptions[route]?.group);
    }
    final previous = Map.of(_subscriptions);
    _subscriptions
      ..clear()
      ..addAll(desired);
    await pool.connect({for (final route in desired.keys) route.relay});
    for (final MapEntry(key: route, value: subscription) in desired.entries) {
      // A requested historical boundary can change without changing the room identifier.
      if (previous[route].toString() == subscription.toString()) continue;
      if (pool.isOpen(route.relay) && _history[route]?.subscription != subscription) _subscribe(route, subscription);
    }
  }

  /// A signed commit is missing only when its approving relay completes an empty ID query.
  Future<bool> commitMissing(String relay, String eventId) async {
    final target = writeRelay(relay);
    if (target == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(eventId)) return false;
    final read = await pool.query(
      [target],
      {
        'ids': [eventId],
      },
      timeout: const Duration(seconds: 15),
    );
    return read.completed && read.events.isEmpty;
  }

  Future<String> publish(String relay, NostrEvent event, {bool secondary = false}) async {
    final allowed = _isRelayListKind(event.kind) ? _allRelays : _writeRelays;
    final target = _configuredRelay(relay, allowed);
    if (target == null || !pool.isOpen(target)) return 'unreachable';
    final key = (target, event.id);
    final running = _attempts[key];
    if (running != null) return running.reply.future;
    final result = Completer<String>();
    _attempts[key] = (event: event, reply: result, secondary: secondary);
    if (!pool.publish(target, event)) {
      _finish(key, 'unreachable');
    }
    final timeout = Timer(const Duration(seconds: 12), () => _finish(key, 'no_acknowledgement'));
    try {
      return await result.future;
    } finally {
      timeout.cancel();
    }
  }

  void _finish((String, String) key, String reply) => _attempts.remove(key)?.reply.complete(reply);

  void _onSignal(RelaySignal signal) {
    switch (signal) {
      case RelayOpened(:final relay):
        for (final MapEntry(key: route, value: subscription) in _subscriptions.entries) {
          if (route.relay != relay) continue;
          _subscribe(route, subscription);
        }
        onConnection(true);
      case RelayDisconnected(:final relay):
        for (final key in _attempts.keys.where((key) => key.$1 == relay).toList()) {
          _finish(key, 'no_acknowledgement');
        }
        _live.removeWhere((route) => route.relay == relay);
        _sequenced.removeWhere((route) => route.relay == relay);
        _history.removeWhere((route, _) => route.relay == relay);
        for (final route in _retries.keys.where((route) => route.relay == relay).toList()) {
          _retries.remove(route)?.cancel();
        }
        _checkHistory();
        onConnection(false);
      case RelayOk(:final relay, :final eventId, :final accepted, :final message):
        final reply = RelayPolicy.outcome(accepted, message);
        _finish(
          (relay, eventId),
          switch (reply['result']) {
            'accepted' => 'accepted',
            'accepted_duplicate' => 'duplicate',
            _ => _refusal(reply['prefix'] as String?),
          },
        );
      case RelayReceived(:final relay, :final subscription, :final event):
        final route = (relay: relay, key: subscription);
        final desired = _subscriptions[route];
        if (desired != null && _matches(event, desired.filter)) {
          final page = _history[route];
          if (page != null &&
              page.waitingForFirstEose &&
              page.cursor != null &&
              event.createdAt >= page.cursor!.since) {
            page.first.add(event);
          }
          _receive(relay, event, sourceRelay: desired.sourceRelay);
        }
      case RelayEose(:final relay, :final subscription):
        final route = (relay: relay, key: subscription);
        final desired = _subscriptions[route];
        if (desired != null) {
          final wasRefused = _refusedRoutes.remove(route);
          final page = _history[route];
          if (page == null) {
            if (desired.group == null) _sequence(route);
          } else if (page.waitingForFirstEose && page.cursor != null) {
            page.waitingForFirstEose = false;
            if (page.first.full) {
              unawaited(_readOlder(route, page, page.first.oldest!));
            } else {
              unawaited(_finishHistory(route, page));
            }
          }
          if (wasRefused) onConnection(false);
        }
      case RelayClosed(:final relay, :final subscription):
        final route = (relay: relay, key: subscription);
        if (_subscriptions.containsKey(route)) {
          _live.remove(route);
          _refusedRoutes.add(route);
          _restartHistory(route);
          _checkHistory();
          onConnection(false);
        }
    }
  }

  void _subscribe(_Route route, _Subscription subscription) {
    _sequenced.remove(route);
    _saturatedRoutes.remove(route);
    _retries.remove(route)?.cancel();
    _settledGroups.remove(subscription.group);
    _history.remove(route);
    if (subscription.group case final group?) {
      final run = _history[route] = _HistoryRun(subscription, historyLimit);
      // The subscriptions callback can itself be part of a Rust command. The
      // group request waits for its durable gap without keeping that callback open.
      unawaited(_openHistory(route, run, group));
      return;
    }
    _live.add(route);
    pool.subscribe(route.relay, route.key, {
      ...subscription.filter,
      'since': max(0, nowSeconds() - const Duration(days: 8).inSeconds),
    });
  }

  bool _isCurrent(_Route route, _HistoryRun run) => identical(_history[route], run) && pool.isOpen(route.relay);

  Future<void> _openHistory(_Route route, _HistoryRun run, String group) async {
    SessionHistoryCursor? cursor;
    try {
      cursor = await beginHistory(group, run.subscription.sourceRelay);
    } on Object {
      // A failed write must leave the old cursor in effect.
    }
    if (!_isCurrent(route, run)) return;
    if (cursor == null) {
      _restartHistory(route);
      return;
    }
    run.cursor = cursor;
    // A new logical request needs a new wire id so a late EOSE cannot close this gap.
    if (_live.remove(route)) pool.unsubscribe(route.relay, route.key);
    _live.add(route);
    pool.subscribe(route.relay, route.key, {...run.subscription.filter, 'since': cursor.since, 'limit': historyLimit});
    onConnection(false);
  }

  void _retry(_Route route, void Function() work) {
    _retries.remove(route)?.cancel();
    _retries[route] = Timer(const Duration(seconds: 5), () {
      _retries.remove(route);
      if (pool.isOpen(route.relay)) work();
    });
  }

  void _restartHistory(_Route route) {
    _history.remove(route);
    _sequenced.remove(route);
    _settledGroups.remove(_subscriptions[route]?.group);
    _retry(route, () {
      if (_subscriptions[route] case final desired?) _subscribe(route, desired);
    });
  }

  /// A valid group frame that could not be retained leaves this relay's gap open.
  void retryHistory(String relay, NostrEvent event) {
    final target = writeRelay(relay);
    for (final MapEntry(key: route, value: subscription) in _subscriptions.entries) {
      if (route.relay == target && subscription.group != null && _matches(event, subscription.filter)) {
        _restartHistory(route);
      }
    }
  }

  void _receive(String relay, NostrEvent event, {required String sourceRelay}) {
    final key = (relay, event.id);
    final attempt = _attempts[key];
    if (attempt != null && _wireIdentity(event) == _wireIdentity(attempt.event)) {
      _finish(key, 'observed');
    }
    onMessage(sourceRelay, event);
  }

  void _sequence(_Route route) {
    _history.remove(route);
    _sequenced.add(route);
    _checkHistory();
  }

  Future<void> _finishHistory(_Route route, _HistoryRun run, {bool stuck = false}) async {
    bool current() => _isCurrent(route, run);
    var applied = false;
    try {
      applied = await endHistory(
        (group: run.subscription.group!, relay: run.subscription.sourceRelay, generation: run.cursor!.generation),
        current,
        stuck: stuck,
      );
    } on Object {
      // Failed or stale completion cannot retire the relay's durable gap.
    }
    if (!current()) return;
    if (!applied) {
      _restartHistory(route);
      return;
    }
    if (stuck) {
      _saturatedRoutes.add(route);
      onConnection(false);
      return;
    }
    _sequence(route);
  }

  Future<void> _readOlder(_Route route, _HistoryRun run, int until) async {
    // The live REQ keeps receiving while this relay's stored pages are read separately.
    final filter = {...run.subscription.filter, 'since': run.cursor!.since, 'limit': historyLimit};
    while (_isCurrent(route, run)) {
      final read = await pool.query([route.relay], {...filter, 'until': until}, timeout: const Duration(seconds: 15));
      if (!_isCurrent(route, run)) return;
      final page = _HistoryPage(historyLimit);
      for (final event in read.events) {
        if (event.createdAt < run.cursor!.since || event.createdAt > until || !_matches(event, filter)) continue;
        page.add(event);
        _receive(route.relay, event, sourceRelay: run.subscription.sourceRelay);
      }
      if (!read.completed) {
        final retryUntil = until;
        _retry(route, () => unawaited(_readOlder(route, run, retryUntil)));
        return;
      }
      if (!page.full) {
        await _finishHistory(route, run);
        return;
      }
      final oldest = page.oldest!;
      // NIP-01 'until' is inclusive. A full second has no portable continuation cursor.
      if (oldest == until) {
        await _finishHistory(route, run, stuck: true);
        return;
      }
      until = oldest;
    }
  }

  String _refusal(String? prefix) => switch (prefix) {
    'blocked' ||
    'invalid' ||
    'pow' ||
    'restricted' ||
    'unsupported' ||
    'rate_limited' ||
    'auth_required' ||
    'error' => prefix!,
    _ => 'refused',
  };

  void _checkHistory() {
    final connectedGroups = <String, List<_Route>>{};
    for (final MapEntry(key: route, value: subscription) in _subscriptions.entries) {
      final group = subscription.group;
      if (group != null && pool.isOpen(route.relay) && !_refusedRoutes.contains(route)) {
        (connectedGroups[group] ??= []).add(route);
      }
    }
    for (final MapEntry(key: group, value: routes) in connectedGroups.entries) {
      if (routes.every(_sequenced.contains) && _settledGroups.add(group)) onGroupHistory(group);
    }
  }

  /// Whether this relay's bounded history was stored before its live events.
  bool caughtUp(String relay, NostrEvent event) {
    final target = writeRelay(relay);
    return _sequenced.any((route) {
      final subscription = _subscriptions[route];
      return route.relay == target && subscription?.group != null && _matches(event, subscription!.filter);
    });
  }

  bool groupOpenOn(String group, String relay) {
    final target = writeRelay(relay);
    return target != null &&
        pool.isOpen(target) &&
        _live.any(
          (route) => route.relay == target && _subscriptions[route]?.group == group && !_refusedRoutes.contains(route),
        );
  }

  bool groupHistoryStuck(String group) {
    final routes = _subscriptions.entries.where((entry) => entry.value.group == group).map((entry) => entry.key);
    return routes.any(_saturatedRoutes.contains) || (routes.isNotEmpty && routes.every(_refusedRoutes.contains));
  }

  String _wireIdentity(NostrEvent event) =>
      jsonEncode([event.pubkey, event.createdAt, event.kind, event.tags, event.content, event.fields['sig']]);

  bool _matches(NostrEvent event, JsonMap filter) {
    if (filter['kinds'] case final List<Object?> kinds when !kinds.contains(event.kind)) return false;
    for (final tag in const ['p', 'h']) {
      if (filter['#$tag'] case final List<Object?> values) {
        if (!event.tags.any((field) => field.length >= 2 && field.first == tag && values.contains(field[1]))) {
          return false;
        }
      }
    }
    return true;
  }

  /// Gives a foreground send the socket time spent on already accepted fanouts.
  void yieldSecondaryPublishes() {
    final secondary = _attempts.entries.where((attempt) => attempt.value.secondary).map((attempt) => attempt.key);
    for (final key in secondary.toList()) {
      _finish(key, 'no_acknowledgement');
    }
  }

  void interruptPublishes() {
    for (final key in _attempts.keys.toList()) {
      _finish(key, 'no_acknowledgement');
    }
  }

  Future<void> close() async {
    for (final key in _attempts.keys.toList()) {
      _finish(key, 'no_acknowledgement');
    }
    _subscriptions.clear();
    _live.clear();
    _history.clear();
    _saturatedRoutes.clear();
    _sequenced.clear();
    _settledGroups.clear();
    _refusedRoutes.clear();
    for (final timer in _retries.values) {
      timer.cancel();
    }
    _retries.clear();
    await _signals.cancel();
    await pool.close();
  }
}
