import '../ports/net_types.dart';

/// An observable outcome from the core.
sealed class CoreEvent {
  /// Creates the base event.
  const CoreEvent();
}

/// An offer notice has been applied to the board.
final class OfferBoardChanged extends CoreEvent {
  /// Identifies the board entry affected by the notice.
  const OfferBoardChanged({required this.room, required this.sender, this.offerNumber});

  /// The room that carried the notice.
  final RoomId room;

  /// The contact that sent the notice.
  final PeerId sender;

  /// The resulting notice number, when known.
  final int? offerNumber;

  @override
  bool operator ==(Object other) =>
      other is OfferBoardChanged && room == other.room && sender == other.sender && offerNumber == other.offerNumber;

  @override
  int get hashCode => Object.hash(room, sender, offerNumber);
}

/// Storage requires the profile to be reloaded.
final class StorageReloadRequiredEvent extends CoreEvent {
  /// Signals that storage requires a reload.
  const StorageReloadRequiredEvent();

  @override
  bool operator ==(Object other) => other is StorageReloadRequiredEvent;

  @override
  int get hashCode => (StorageReloadRequiredEvent).hashCode;
}

/// Why an inbound message was left unapplied.
enum InboundIgnoreReason {
  /// The message was already handled.
  duplicate,

  /// The content could not be decoded.
  malformed,

  /// The notice violates a domain rule.
  invalidDomain,

  /// The decoded message kind has no handler.
  unsupportedWire,

  /// A storage operation failed and delivery can be retried.
  storageError,
}

/// An inbound message was left unapplied.
final class InboundMessageIgnored extends CoreEvent {
  /// Records the message and why it was left unapplied.
  const InboundMessageIgnored({required this.room, required this.messageId, required this.reason});

  /// The room that carried the message.
  final RoomId room;

  /// The delivery identifier.
  final String messageId;

  /// The reason the message was left unapplied.
  final InboundIgnoreReason reason;

  @override
  bool operator ==(Object other) =>
      other is InboundMessageIgnored && room == other.room && messageId == other.messageId && reason == other.reason;

  @override
  int get hashCode => Object.hash(room, messageId, reason);
}

/// A push provider requested a wakeup.
final class PushWakeupReceived extends CoreEvent {
  /// Records an opaque topic hash.
  const PushWakeupReceived({required this.topicHash});

  /// The opaque topic hash sent by the provider.
  final String topicHash;

  @override
  bool operator ==(Object other) => other is PushWakeupReceived && topicHash == other.topicHash;

  @override
  int get hashCode => Object.hash(PushWakeupReceived, topicHash);
}
