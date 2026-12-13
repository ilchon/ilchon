/// Who a person is to me: a connected contact, a person I deleted, or a stranger.
library;

import '../shared/ids.dart';
import '../shared/instant.dart';
import '../shared/web_text.dart';

/// Which side of a pair I am. The two sides of a pair are told apart by comparing their public keys.
enum PeerRole {
  /// My public key sorts before the other one. This side creates the 1:1 room.
  lower,

  /// My public key sorts after the other one. This side can only ask the lower side for a room.
  higher,
}

/// My role towards [peer]: [PeerRole.lower] when [me] sorts before [peer] by UTF-16 code units,
/// otherwise [PeerRole.higher]. Both sides get opposite answers for the same pair.
///
/// Throws [ArgumentError] when [me] and [peer] are the same key, because nobody pairs with themselves.
PeerRole peerRoleOf(PeerId me, PeerId peer) {
  final order = me.hex.compareTo(peer.hex);
  if (order == 0) throw ArgumentError('A person has no role towards themselves.');
  return order < 0 ? PeerRole.lower : PeerRole.higher;
}

/// How a contact was added.
enum ContactVia {
  /// The other person's QR was scanned with the camera.
  camera,

  /// The other person's connect text was pasted.
  paste,
}

/// The longest contact name, in UTF-16 code units.
const int maxContactNameLength = 40;

/// [raw] without the white space JavaScript's `trim` removes, cut to [maxContactNameLength] UTF-16 units.
/// A cut never leaves half of an emoji: a high surrogate that would lose its pair is dropped too.
String normalizeContactName(String raw) => cutUtf16(trimJsWhitespace(raw), maxContactNameLength);

/// What one person is to me.
sealed class PeerRelation {
  /// Subclasses only.
  const PeerRelation();

  /// The other person's public key.
  PeerId get peer;
}

/// Someone I am connected to.
final class ActiveContact extends PeerRelation {
  /// A contact with these values. [name] is kept as given; use [normalizeContactName] first when it was typed.
  const ActiveContact({required this.peer, required this.name, required this.createdAt, this.via});

  @override
  final PeerId peer;

  /// The name I gave this person.
  final String name;

  /// When the contact was added, on my clock.
  final Instant createdAt;

  /// How the contact was added, or null when that is not known.
  final ContactVia? via;

  /// What this person becomes when I delete the contact at [now].
  DeletedPeer deleteAt(Instant now) => DeletedPeer(peer: peer, deletedAt: now);

  /// The same contact with [newName] as its name, normalized by [normalizeContactName].
  ActiveContact rename(String newName) =>
      ActiveContact(peer: peer, name: normalizeContactName(newName), createdAt: createdAt, via: via);

  @override
  bool operator ==(Object other) =>
      other is ActiveContact &&
      other.peer.hex == peer.hex &&
      other.name == name &&
      other.createdAt.epochMs == createdAt.epochMs &&
      other.via == via;

  @override
  int get hashCode => Object.hash(peer.hex, name, createdAt.epochMs, via);

  @override
  String toString() => 'ActiveContact(<redacted>)';
}

/// Someone I connected to and deleted. They are remembered so a later scan can connect again.
final class DeletedPeer extends PeerRelation {
  /// A deleted person with these values.
  const DeletedPeer({required this.peer, required this.deletedAt});

  @override
  final PeerId peer;

  /// When I deleted the contact, on my clock.
  final Instant deletedAt;

  /// The person as a contact again, after a new scan.
  ActiveContact relink({required String name, required Instant createdAt, ContactVia? via}) =>
      ActiveContact(peer: peer, name: normalizeContactName(name), createdAt: createdAt, via: via);

  @override
  bool operator ==(Object other) =>
      other is DeletedPeer && other.peer.hex == peer.hex && other.deletedAt.epochMs == deletedAt.epochMs;

  @override
  int get hashCode => Object.hash(peer.hex, deletedAt.epochMs);

  @override
  String toString() => 'DeletedPeer(<redacted>)';
}

/// Someone I have never connected to.
final class Stranger extends PeerRelation {
  /// A stranger with this public key.
  const Stranger({required this.peer});

  @override
  final PeerId peer;

  @override
  bool operator ==(Object other) => other is Stranger && other.peer.hex == peer.hex;

  @override
  int get hashCode => Object.hash('Stranger', peer.hex);

  @override
  String toString() => 'Stranger(<redacted>)';
}
