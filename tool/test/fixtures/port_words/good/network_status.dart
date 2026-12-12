/// Network status a screen can show.
///
/// The word relay in this comment is not a declared name.
final class NetworkStatus {
  /// Creates a status with the given connection count.
  NetworkStatus({required this.relayCount});

  /// How many connections are up.
  final int relayCount;

  final int _relayCache = 0;

  /// A label that keeps a cached count next to a plain string.
  String get label {
    const note = 'relay';
    return '$note:$relayCount:$_relayCache';
  }
}
