import '../shared/ascii.dart';
import '../shared/web_text.dart';

/// Relays used when no custom relay list is stored.
const List<String> defaultRelays = [
  'wss://relay.coinos.io',
  'wss://nostr.mom',
  'wss://nostr.self-determined.de',
  'wss://relay.us.whitenoise.chat',
];

/// Minimum number of usable relays in a chosen list.
const int minRelays = 2;

/// Maximum number of usable relays in a chosen list.
const int maxRelays = 8;

/// Minimum subscriptions supported before some chats may stop receiving.
const int minRelaySubscriptions = 100;

/// Minimum message size supported before large invitations may fail.
const int minRelayMessageBytes = 131072;

/// Maximum normalized URL length for a chosen relay.
const int maxRelayUrlLength = 200;

/// A relay list validation failure.
enum RelayListError {
  /// The list has fewer than [minRelays] usable entries.
  tooFewRelays,

  /// The list has more than [maxRelays] usable entries.
  tooManyRelays,
}

/// A relay limitation that may prevent some app features from working.
enum RelayWarning {
  /// Relay information could not be reached.
  noInfo,

  /// The relay supports too few subscriptions.
  fewSubscriptions,

  /// The relay supports messages smaller than required.
  smallMessages,

  /// The relay requires authentication.
  authRequired,

  /// The relay requires payment.
  paymentRequired,

  /// The relay restricts writes.
  restrictedWrites,
}

/// Normalizes a relay URL, or returns null when its syntax or scheme is not allowed.
String? normalizeRelayUrl(String input) {
  var text = trimJsWhitespace(input);
  if (text.isEmpty) return null;
  if (!RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(text)) {
    text = 'wss://$text';
  }

  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
  final scheme = lowerAscii(uri.scheme);
  final host = lowerAscii(uri.host);
  final local = host == 'localhost' || host == '127.0.0.1' || host == '[::1]' || host == '::1';
  if (scheme != 'wss' && !(scheme == 'ws' && local)) return null;

  final authorityStart = text.indexOf('://') + 3;
  final authorityEnd = text.indexOf(RegExp(r'[/\?#]'), authorityStart);
  final authority = text.substring(authorityStart, authorityEnd < 0 ? text.length : authorityEnd);
  if (authority.contains('@') || uri.hasQuery || uri.hasFragment) return null;
  if (!host.contains('.') && !local && !host.startsWith('[') && !host.contains(':')) return null;

  final renderedHost = host.contains(':') && !host.startsWith('[') ? '[$host]' : host;
  final defaultPort = scheme == 'wss' ? 443 : 80;
  final port = uri.hasPort && uri.port != defaultPort ? ':${uri.port}' : '';
  var path = uri.path;
  if (path == '/') {
    path = '';
  } else {
    path = path.replaceFirst(RegExp(r'/+$'), '');
  }
  return '$scheme://$renderedHost$port$path';
}

/// Normalizes and validates a relay URL that may be added to a chosen list.
String? validateChosenRelayUrl(String input) {
  final normalized = normalizeRelayUrl(input);
  if (normalized == null || !normalized.startsWith('wss://') || normalized.length > maxRelayUrlLength) {
    return null;
  }

  final host = Uri.parse(normalized).host;
  final lowerHost = lowerAscii(host);
  if (lowerHost == 'localhost' ||
      lowerHost.startsWith('[') ||
      lowerHost.contains(':') ||
      _isIpv4(lowerHost) ||
      lowerHost.endsWith('.local') ||
      lowerHost.endsWith('.internal') ||
      lowerHost.endsWith('.lan') ||
      lowerHost == 'home.arpa' ||
      lowerHost.endsWith('.home.arpa') ||
      lowerHost.endsWith('.onion')) {
    return null;
  }
  return normalized;
}

/// Cleans a relay list, preserving order and returning null when it equals the defaults.
({List<String>? relays, RelayListError? error}) cleanRelayList(
  List<String> inputs, {
  List<String> defaults = defaultRelays,
}) {
  final cleaned = <String>[];
  final seen = <String>{};
  for (final input in inputs) {
    final relay = validateChosenRelayUrl(input);
    if (relay != null && seen.add(relay)) cleaned.add(relay);
  }
  if (cleaned.length < minRelays) return (relays: null, error: RelayListError.tooFewRelays);
  if (cleaned.length > maxRelays) return (relays: null, error: RelayListError.tooManyRelays);
  if (_sameSet(cleaned, defaults)) return (relays: null, error: null);
  return (relays: List<String>.unmodifiable(cleaned), error: null);
}

/// Whether [relays] contains any of the default relays.
bool sharesDefaultRelay(List<String> relays, {List<String> defaults = defaultRelays}) => relays.any(defaults.contains);

/// Assesses NIP-11 relay limits in a stable warning order.
List<RelayWarning> assessRelayLimits({
  required bool reachable,
  int? maxSubscriptions,
  int? maxMessageLength,
  bool authRequired = false,
  bool paymentRequired = false,
  bool restrictedWrites = false,
}) {
  if (!reachable) return [RelayWarning.noInfo];
  return [
    if (authRequired) RelayWarning.authRequired,
    if (paymentRequired) RelayWarning.paymentRequired,
    if (restrictedWrites) RelayWarning.restrictedWrites,
    if (maxSubscriptions != null && maxSubscriptions < minRelaySubscriptions) RelayWarning.fewSubscriptions,
    if (maxMessageLength != null && maxMessageLength < minRelayMessageBytes) RelayWarning.smallMessages,
  ];
}

bool _sameSet(List<String> left, List<String> right) {
  final leftSet = left.toSet();
  final rightSet = right.toSet();
  return leftSet.length == rightSet.length && leftSet.every(rightSet.contains);
}

bool _isIpv4(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return false;
  return parts.every((part) {
    final value = int.tryParse(part);
    return value != null && value >= 0 && value <= 255 && part.isNotEmpty;
  });
}
