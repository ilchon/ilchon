import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';

/// The contact the room and its sheets are about. The navigation keeps no arguments, so a screen sets
/// this before it opens a layer for one contact.
final class PeerFocus extends ChangeNotifier {
  PeerId? _peer;
  final Map<PeerId, String> _lastSeenEntry = {};

  /// The chosen contact, or null before any was chosen.
  PeerId? get peer => _peer;

  String? _opening;

  /// Sets the line the room puts in its composer when it opens next.
  void prefillOpening(String text) => _opening = text;

  /// Returns the pending opening line once and forgets it.
  String? takeOpening() {
    final text = _opening;
    _opening = null;
    return text;
  }

  /// Makes [peer] the contact the next layer is about.
  void choose(PeerId peer) {
    if (_peer == peer) return;
    _peer = peer;
    notifyListeners();
  }

  /// Records [entryId] as seen in the room with [peer] on this device.
  void markSeen(PeerId peer, String entryId) {
    if (_lastSeenEntry[peer] == entryId) return;
    _lastSeenEntry[peer] = entryId;
    notifyListeners();
  }

  /// Whether [lastIncomingEntryId] for [peer] has not been opened on this device yet.
  bool hasUnread(PeerId peer, String? lastIncomingEntryId) =>
      lastIncomingEntryId != null && _lastSeenEntry[peer] != lastIncomingEntryId;
}
