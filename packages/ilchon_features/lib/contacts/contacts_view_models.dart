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
    _syncRooms();
    _sub = _core.contacts.changes.listen((list) {
      _contacts = list;
      _syncRooms();
      notifyListeners();
    });
    _focus.addListener(notifyListeners);
  }

  final IlchonCore _core;
  final PeerFocus _focus;
  final NavDispatch _dispatch;
  late final StreamSubscription<List<ContactView>> _sub;
  List<ContactView> _contacts;
  String _query = '';
  final _roomSubs = <PeerId, StreamSubscription<TradeView?>>{};
  final _activity = <PeerId, ({Instant at, String? incoming, RoomLine? lastLine})>{};

  void _syncRooms() {
    final peers = _contacts.map((contact) => contact.peer).toSet();
    for (final peer in _roomSubs.keys.toSet().difference(peers)) {
      unawaited(_roomSubs.remove(peer)!.cancel());
      _activity.remove(peer);
    }
    for (final peer in peers) {
      if (_roomSubs.containsKey(peer)) continue;
      final room = _core.tradeView(peer);
      _updateRoom(peer, room.current);
      _roomSubs[peer] = room.changes.listen((view) {
        _updateRoom(peer, view);
        notifyListeners();
      });
    }
  }

  void _updateRoom(PeerId peer, TradeView? view) {
    final entries = view?.entries;
    if (entries == null || entries.isEmpty) {
      _activity.remove(peer);
      return;
    }
    _activity[peer] = (
      at: entries.last.at,
      incoming: entries.reversed.where((entry) => !entry.mine).firstOrNull?.id,
      lastLine: entries.last,
    );
  }

  List<ContactView> get activeRooms =>
      visible.where((contact) => _activity.containsKey(contact.peer)).toList()
        ..sort((a, b) => lastActivity(b.peer).epochMs.compareTo(lastActivity(a.peer).epochMs));

  /// All active 1:1 trade rooms regardless of the contacts search query, newest first.
  List<ContactView> get allActiveRooms =>
      _contacts.where((contact) => _activity.containsKey(contact.peer)).toList()
        ..sort((a, b) => lastActivity(b.peer).epochMs.compareTo(lastActivity(a.peer).epochMs));

  Instant lastActivity(PeerId peer) => _activity[peer]!.at;
  RoomLine? lastLine(PeerId peer) => _activity[peer]?.lastLine;
  bool hasUnread(PeerId peer) => _focus.hasUnread(peer, _activity[peer]?.incoming);
  int get unreadRoomCount => _activity.keys.where(hasUnread).length;
  bool get hasUnreadRooms => unreadRoomCount > 0;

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

  void openRoom(ContactView contact) {
    _focus.choose(contact.peer);
    _dispatch(const TapOpen(LayerKind.room));
  }

  @override
  void dispose() {
    _focus.removeListener(notifyListeners);
    for (final sub in _roomSubs.values) {
      unawaited(sub.cancel());
    }
    unawaited(_sub.cancel());
    super.dispose();
  }
}

/// The sheet about the contact that [PeerFocus] names.
final class ContactSheetViewModel extends ChangeNotifier {
  ContactSheetViewModel({required this._core, required this._focus, required this._dispatch})
    : _contacts = _core.contacts.current,
      _audience = _core.audience.current,
      _defaultAudience = _core.defaultAudience.current,
      _myOffer = _core.myOffer.current {
    _subs = [
      _core.contacts.changes.listen((list) {
        _contacts = list;
        notifyListeners();
      }),
      _core.audience.changes.listen((map) {
        _audience = map;
        notifyListeners();
      }),
      _core.defaultAudience.changes.listen((map) {
        _defaultAudience = map;
        notifyListeners();
      }),
      _core.myOffer.changes.listen((offer) {
        _myOffer = offer;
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
  Map<PeerId, bool> _defaultAudience;
  MyOfferView? _myOffer;

  /// The chosen contact, or null when none is chosen or it is gone from the list.
  ContactView? get contact {
    final peer = _focus.peer;
    if (peer == null) return null;
    for (final c in _contacts) {
      if (c.peer == peer) return c;
    }
    return null;
  }

  /// Whether there is an active posted offer whose recipient list may differ from defaults.
  bool get hasActiveOffer => _myOffer != null;

  /// Whether the contact receives my offers now.
  bool get receivesOffers {
    final selected = contact;
    return selected != null && (_audience[selected.peer] ?? !selected.restored);
  }

  /// Whether new future offers will share with this contact by default.
  bool get receivesNextOffers {
    final selected = contact;
    return selected != null && (_defaultAudience[selected.peer] ?? !selected.restored);
  }

  bool _disposed = false;
  bool _sharing = false;
  bool _deleting = false;
  bool get deleting => _deleting;
  bool get busy => _sharing || _deleting || _saving;
  bool get canDelete => contactDeletingOf(_core) != null;

  Future<bool> setReceivesOffers(bool include) async {
    final peer = contact?.peer;
    if (peer == null || busy || _disposed) return false;
    _sharing = true;
    notifyListeners();
    try {
      final result = include ? await _core.include(peer) : await _core.exclude(peer);
      return result is Ok;
    } finally {
      _sharing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> deleteContact() async {
    final deleting = contactDeletingOf(_core);
    final peer = contact?.peer;
    if (deleting == null || peer == null || busy || _disposed) return false;
    _deleting = true;
    notifyListeners();
    try {
      return await deleting.remove(peer);
    } finally {
      _deleting = false;
      if (!_disposed) notifyListeners();
    }
  }

  void askDelete() {
    if (contact == null) return;
    _dispatch(const TapOpen(LayerKind.deleteContactDialog));
  }

  void close() => _dispatch(const Close(LayerKind.contactSheet));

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
    if (renaming == null || peer == null || busy || _disposed) return false;
    _saving = true;
    _saveFailed = false;
    notifyListeners();
    final saved = await renaming.rename(peer, name.trim());
    _saving = false;
    _saveFailed = !saved;
    if (!_disposed) notifyListeners();
    return saved;
  }

  @override
  void dispose() {
    _disposed = true;
    _focus.removeListener(notifyListeners);
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }
}
