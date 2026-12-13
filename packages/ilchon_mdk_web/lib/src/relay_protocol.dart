import 'dart:convert';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';

/// A recognized inbound frame. A NOTICE counts as activity without a signal.
final class RelayFrame {
  const RelayFrame._(this.signal);

  final RelaySignal? signal;

  static RelayFrame? parse(String relay, String text) {
    try {
      final value = jsonDecode(text);
      if (value is! List<Object?>) return null;
      final RelaySignal? signal;
      switch (value) {
        case ['OK', final String eventId, final bool accepted, final String message, ...final params]:
          Hex32(eventId);
          final prefix = _prefix(message);
          final retry = params.firstOrNull;
          signal = RelayOk(
            relay,
            eventId,
            accepted,
            prefix,
            retryAfterMs: prefix == 'rate-limited:' && retry is int && retry >= 0 && retry <= 9007199254740991
                ? retry
                : null,
          );
        case ['CLOSED', final String subscription, final String message, ...]:
          final prefix = _prefix(message);
          signal = RelayClosed(relay, subscription, prefix.isEmpty ? '' : prefix.substring(0, prefix.length - 1));
        case ['EVENT', final String subscription, final JsonMap event]:
          signal = RelayReceived(relay, subscription, NostrEvent.fromJson(event));
        case ['EOSE', final String subscription]:
          signal = RelayEose(relay, subscription);
        case ['NOTICE', String()]:
          signal = null;
        default:
          return null;
      }
      return RelayFrame._(signal);
    } on FormatException {
      return null;
    }
  }

  static String _prefix(String message) {
    final colon = message.indexOf(':');
    if (colon < 0) return '';
    final prefix = message.substring(0, colon + 1);
    return RelayPolicy.outcome(false, prefix)['prefix'] == 'none' ? '' : prefix;
  }
}

/// Transport activity is tracked separately from the host's publication deadline.
final class RelaySilence {
  final _events = <String, int>{};
  final _requests = <String>{};
  int _activityAt = 0;

  bool get awaitingReply => _events.isNotEmpty || _requests.isNotEmpty;

  void sentEvent(String eventId, int now) {
    if (!awaitingReply) _activityAt = now;
    _events[eventId] = now;
  }

  void sentRequest(String subscription, int now) {
    if (!awaitingReply) _activityAt = now;
    _requests.add(subscription);
  }

  void cancelRequest(String subscription) => _requests.remove(subscription);

  void received(RelayFrame frame, int now) {
    _activityAt = now;
    switch (frame.signal) {
      case RelayOk(:final eventId):
        _events.remove(eventId);
      case RelayEose(:final subscription) || RelayClosed(:final subscription):
        _requests.remove(subscription);
      default:
        break;
    }
    // The host's deadline has passed for these writes and the relay still answers.
    _events.removeWhere((_, sentAt) => now - sentAt > 12000);
  }

  bool shouldReconnect(int now) =>
      RelayPolicy.shouldReconnect(awaitingReply: awaitingReply, silenceMs: now - _activityAt);

  void reset() {
    _events.clear();
    _requests.clear();
  }
}
