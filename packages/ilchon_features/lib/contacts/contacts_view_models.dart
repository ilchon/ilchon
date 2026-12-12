library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';

import '../app/peer_focus.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'contact_renaming.dart';

/// The contacts tab: the list, newest first, and where its taps lead.
final class ContactsViewModel extends ChangeNotifier {
  ContactsViewModel({required this._core, required this._focus, required this._dispatch})
    : _contacts = _core.contacts.current {
    _sub = _core.contacts.changes.listen((list) {
      _contacts = list;
      notifyListeners();
    });
  }

  final IlchonCore _core;
  final PeerFocus _focus;
  final NavDispatch _dispatch;
  late final StreamSubscription<List<ContactView>> _sub;
  List<ContactView> _contacts;
  String _query = '';

  /// Newest first, as the core gives them.
  List<ContactView> get contacts => _contacts;

  /// What the search field holds, trimmed.
  String get query => _query;

  /// [contacts] whose name contains [query], ignoring case. All of them while [query] is empty.
  List<ContactView> get visible {
    if (_query.isEmpty) return _contacts;
    final needle = _query.toLowerCase();
    return [
      for (final c in _contacts)
        if (c.name.toLowerCase().contains(needle)) c,
    ];
  }

  void search(String text) {
    _query = text.trim();
    notifyListeners();
  }

  void connect() => _dispatch(const TapOpen(LayerKind.connect));

  void open(ContactView contact) {
    _focus.choose(contact.peer);
    _dispatch(const TapOpen(LayerKind.contactSheet));
  }

  @override
  void dispose() {
    unawaited(_sub.cancel());
    super.dispose();
  }
}

/// The sheet about the contact that [PeerFocus] names.
final class ContactSheetViewModel extends ChangeNotifier {
  ContactSheetViewModel({required this._core, required this._focus, required this._dispatch})
    : _contacts = _core.contacts.current,
      _audience = _core.audience.current {
    _subs = [
      _core.contacts.changes.listen((list) {
        _contacts = list;
        notifyListeners();
      }),
      _core.audience.changes.listen((map) {
        _audience = map;
        notifyListeners();
      }),
    ];
    _focus.addListener(notifyListeners);
  }

  final IlchonCore _core;
  final PeerFocus _focus;
  final NavDispatch _dispatch;
  late final List<StreamSubscription<Object?>> _subs;
  List<ContactView> _contacts;
  Map<PeerId, bool> _audience;

  /// The chosen contact, or null when none is chosen or it is gone from the list.
  ContactView? get contact {
    final peer = _focus.peer;
    if (peer == null) return null;
    for (final c in _contacts) {
      if (c.peer == peer) return c;
    }
    return null;
  }

  /// Whether the contact receives my offers.
  bool get receivesOffers => _audience[_focus.peer] ?? false;

  void openRoom() {
    if (contact == null) return;
    _dispatch(const TapOpen(LayerKind.room));
  }

  bool _saving = false;
  bool _saveFailed = false;

  /// Whether the core can change names at all.
  bool get canRename => contactRenamingOf(_core) != null;

  bool get saving => _saving;

  /// The last save did not work.
  bool get saveFailed => _saveFailed;

  /// Stores [name] for the chosen contact. Returns whether it was saved.
  Future<bool> rename(String name) async {
    final renaming = contactRenamingOf(_core);
    final peer = _focus.peer;
    if (renaming == null || peer == null || _saving) return false;
    _saving = true;
    _saveFailed = false;
    notifyListeners();
    final saved = await renaming.rename(peer, name.trim());
    _saving = false;
    _saveFailed = !saved;
    notifyListeners();
    return saved;
  }

  @override
  void dispose() {
    _focus.removeListener(notifyListeners);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }
}
