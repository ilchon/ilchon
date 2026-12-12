library;

import 'package:ilchon_core/ilchon_core.dart';

/// The text typed into the composer of each room and not sent yet. It lives as long as the page does, so
/// leaving a room or switching tabs does not lose it.
final class RoomDrafts {
  final Map<PeerId, String> _texts = {};

  /// The unsent text of the room with [peer], or an empty string.
  String of(PeerId peer) => _texts[peer] ?? '';

  /// Remembers [text] for [peer]; an empty text forgets it.
  void keep(PeerId peer, String text) {
    if (text.isEmpty) {
      _texts.remove(peer);
    } else {
      _texts[peer] = text;
    }
  }
}
