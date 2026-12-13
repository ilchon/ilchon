library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';

import '../app/peer_focus.dart';
import '../contacts/contact_renaming.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;

/// The connect screen: shows my QR, takes the other side's code and follows the core's [ConnectView].
///
/// Opening the screen starts connecting and leaving it cancels, which is safe once only the other
/// side's answer is missing.
final class ConnectViewModel extends ChangeNotifier {
  ConnectViewModel({required this._core, required this._focus, required this._dispatch, required this._clock})
    : _state = _core.connect.current,
      _offer = _core.myOffer.current,
      _audience = _core.audience.current {
    _sub = _core.connect.changes.listen((state) {
      _state = state;
      notifyListeners();
    });
    _offerSub = _core.myOffer.changes.listen((offer) {
      _offer = offer;
      notifyListeners();
    });
    _audienceSub = _core.audience.changes.listen((audience) {
      _audience = audience;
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
  late final StreamSubscription<MyOfferView?> _offerSub;
  late final StreamSubscription<Map<PeerId, bool>> _audienceSub;
  late final Timer _tick;
  ConnectView _state;
  MyOfferView? _offer;
  Map<PeerId, bool> _audience;
  bool _disposed = false;

  ConnectView get state => _state;

  /// The offer I have posted now, which a new contact does not receive until I turn them on.
  MyOfferView? get activeOffer => _offer;

  /// Whether [peer] receives my offers.
  bool shareOfferWith(PeerId peer) => _audience[peer] ?? false;

  /// Turns [peer] on or off for my offers. Returns whether the core took the change.
  Future<bool> setShareOffer(PeerId peer, bool share) async {
    final result = share ? await _core.include(peer) : await _core.exclude(peer);
    return result is Ok;
  }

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
  bool _roomBlocked = false;

  /// Whether the core can change names, so the new contact can be named right here.
  bool get canRename => contactRenamingOf(_core) != null;

  bool get saving => _saving;

  /// The last save did not work.
  bool get saveFailed => _saveFailed;

  /// The last save that failed was the one before opening the room, so the room stayed closed.
  bool get roomBlocked => _roomBlocked;

  /// Stores [name] for [contact] and closes the screen when it worked.
  Future<void> saveNameAndClose(ContactView contact, String name) async {
    if (await _save(contact, name, beforeRoom: false)) close();
  }

  /// Stores [name] for [contact] when one is given, then opens the room with [contact] in place of
  /// this screen. A failed save keeps this screen so the name can be tried again.
  Future<void> openRoom(ContactView contact, {String? name}) async {
    final trimmed = name?.trim() ?? '';
    if (canRename && trimmed.isNotEmpty && !await _save(contact, trimmed, beforeRoom: true)) return;
    if (_disposed) return;
    _focus.choose(contact.peer);
    _dispatch(const TapOpen(LayerKind.room));
  }

  Future<bool> _save(ContactView contact, String name, {required bool beforeRoom}) async {
    final renaming = contactRenamingOf(_core);
    if (renaming == null || _saving) return false;
    _saving = true;
    _saveFailed = false;
    notifyListeners();
    final saved = await renaming.rename(contact.peer, name.trim());
    if (_disposed) return false;
    _saving = false;
    _saveFailed = !saved;
    _roomBlocked = beforeRoom && !saved;
    notifyListeners();
    return saved;
  }

  @override
  void dispose() {
    _disposed = true;
    _tick.cancel();
    unawaited(_sub.cancel());
    unawaited(_offerSub.cancel());
    unawaited(_audienceSub.cancel());
    unawaited(_core.cancelConnect());
    super.dispose();
  }
}
