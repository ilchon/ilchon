import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart' show Clock;

import 'history_port.dart';
import 'nav_reducer.dart';
import 'route_table.dart';

/// Holds the [NavState], feeds events to the reducer and runs the history command it answers with.
class NavController extends ChangeNotifier {
  NavController({
    required this._history,
    required this._activation,
    required this._clock,
    NavState initial = const NavState(),
  }) : _state = initial;

  final HistoryPort _history;
  final ActivationClock _activation;
  final Clock _clock;
  NavState _state;

  NavState get state => _state;

  /// Opens [kind] from a user tap, replacing the current layer where the route allows it.
  void open(LayerKind kind) => _dispatch(TapOpen(kind));

  /// Any in-app way of closing the top layer [kind].
  void close(LayerKind kind) => _dispatch(Close(kind));

  /// Closes the top layer if any is open, reporting whether an Ilchon layer consumed the back event.
  bool handleBack() {
    final layers = _state.layers;
    if (layers.isEmpty) return false;
    close(layers.last);
    return true;
  }

  void selectTab(NavTab tab) => _dispatch(TabSelect(tab));

  void boot({required int serial, required String? token, required MemoPlace place, required bool hasIdentity}) =>
      _dispatch(Boot(serial: serial, token: token, place: place, hasIdentity: hasIdentity));

  /// The browser moved to another history entry.
  void onPopState({required int serial, required String? token}) => _dispatch(PopState(serial: serial, token: token));

  void setupDone() => _dispatch(const SetupDone());

  void _dispatch(NavEvent event) {
    final now = _clock.now();
    final activatedAt = _activation.lastActivation;
    var current = _state;
    if (activatedAt != null && activatedAt != current.lastActivationAt) {
      current = reduce(current, Activation(activatedAt), now).$1;
    }
    final (next, command) = reduce(current, event, now);
    // The state is assigned before the command runs so that a history call that answers at once sees it.
    _state = next;
    switch (command) {
      case Push(:final token):
        _history.push(token);
      case Replace(:final token):
        _history.replace(token);
      case Back():
        _history.back();
      case None():
        break;
    }
    notifyListeners();
  }
}
