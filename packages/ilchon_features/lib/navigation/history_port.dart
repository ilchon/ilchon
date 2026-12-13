import 'package:ilchon_core/ilchon_core.dart' show Instant;

/// The browser history as the navigation layer sees it. Only layer tokens are ever written to it;
/// the address never changes.
abstract interface class HistoryPort {
  /// The `serialCount` of the current history entry.
  int get serial;

  /// Adds a history entry that carries [token].
  void push(String token);

  /// Rewrites the current entry. A null [token] is the root.
  void replace(String? token);

  /// Steps back one entry. The resulting traversal arrives later as a pop event.
  void back();
}

/// When the user last touched the page. Browsers only allow adding history entries shortly after that.
abstract interface class ActivationClock {
  Instant? get lastActivation;
}
