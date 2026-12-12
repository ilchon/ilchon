library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../app/peer_focus.dart';
import '../contacts/contact_renaming.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;

/// How long after closing the connect screen the room is opened: the close has to land first.
final Duration _roomOpenDelay = IlchonMotion.durationSlow * 2;

/// The connect screen: shows my QR, takes the other side's code and follows the core's [ConnectView].
///
/// Opening the screen starts connecting and leaving it cancels, which is safe once only the other
/// side's answer is missing.
final class ConnectViewModel extends ChangeNotifier {
  ConnectViewModel({required this._core, required this._focus, required this._dispatch, required this._clock})
    : _state = _core.connect.current {
    _sub = _core.connect.changes.listen((state) {
      _state = state;
      notifyListeners();
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state is ConnectShowing) notifyListeners();
    });
    unawaited(_core.startConnect());
  }

  final IlchonCore _core;
  final PeerFocus _focus;
  final NavDispatch _dispatch;
  final Clock _clock;
  late final StreamSubscription<ConnectView> _sub;
  late final Timer _tick;
  ConnectView _state;

  ConnectView get state => _state;

  /// Whole seconds until [view]'s code is replaced, never below zero.
  int secondsLeft(ConnectShowing view) {
    final ms = view.expiresAt.epochMs - _clock.now().epochMs;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  /// Hands a pasted code over; the outcome arrives through [state].
  Future<void> submitPaste(String text) async {
    await _core.submitScan(text.trim(), via: ScanVia.paste);
  }

  Future<void> submitCameraScan(String text) async {
    await _core.submitScan(text, via: ScanVia.camera);
  }

  /// Shows my QR again after a failure.
  Future<void> retry() async {
    await _core.startConnect();
  }

  void close() => _dispatch(const Close(LayerKind.connect));

  bool _saving = false;
  bool _saveFailed = false;

  /// Whether the core can change names, so the new contact can be named right here.
  bool get canRename => contactRenamingOf(_core) != null;

  bool get saving => _saving;

  /// The last save did not work.
  bool get saveFailed => _saveFailed;

  /// Stores [name] for [contact] and closes the screen when it worked.
  Future<void> saveNameAndClose(ContactView contact, String name) async {
    final renaming = contactRenamingOf(_core);
    if (renaming == null || _saving) return;
    _saving = true;
    _saveFailed = false;
    notifyListeners();
    final saved = await renaming.rename(contact.peer, name.trim());
    _saving = false;
    _saveFailed = !saved;
    notifyListeners();
    if (saved) close();
  }

  /// Closes this screen and opens the room with [contact]. The route table opens a room above a tab or
  /// the contact sheet only, so the room waits until this screen is gone.
  void openRoom(ContactView contact) {
    _focus.choose(contact.peer);
    _dispatch(const Close(LayerKind.connect));
    Timer(_roomOpenDelay, () => _dispatch(const TapOpen(LayerKind.room)));
  }

  @override
  void dispose() {
    _tick.cancel();
    unawaited(_sub.cancel());
    unawaited(_core.cancelConnect());
    super.dispose();
  }
}
