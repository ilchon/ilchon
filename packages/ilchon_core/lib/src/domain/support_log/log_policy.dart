import 'scrub.dart';

/// The source category of a support-log line.
enum SupportLogSource {
  /// General app lifecycle.
  app,

  /// Startup and boot.
  boot,

  /// Relay connectivity.
  relay,

  /// Network connectivity.
  net,

  /// Engine activity.
  engine,

  /// User-started linking.
  link,

  /// Marmot transport activity.
  marmot,

  /// User-interface errors.
  ui,

  /// Lock and unlock activity.
  lock,

  /// Storage activity.
  storage,
}

/// How a support-log event is retained.
enum SupportLogRetentionKind {
  /// Keep every occurrence, folding consecutive identical lines.
  every,

  /// Keep at most one matching line per interval window.
  interval,

  /// Keep the first matching line per session.
  session,
}

/// A safe category for server or transport errors.
enum SupportLogServerCode {
  /// The server refused the request.
  refused,

  /// The request timed out.
  timeout,

  /// The connection closed.
  closed,

  /// Authentication was required or rejected.
  auth,
}

/// A support-log bucket for message kinds.
enum SupportLogMessageBucket {
  /// A linking message.
  link,

  /// Any other message.
  other,
}

/// Classifies a message kind without retaining its value.
SupportLogMessageBucket bucketForMessageKind(String kind) =>
    kind == 'hello' ? SupportLogMessageBucket.link : SupportLogMessageBucket.other;

/// Reduces untrusted server text to a fixed error category.
SupportLogServerCode classifyServerCode(String message, {String phrase = ''}) {
  if (phrase == 'relay rejected authentication') return SupportLogServerCode.auth;
  final text = message.trim().toLowerCase();
  if (text.startsWith('auth-required:')) return SupportLogServerCode.auth;
  if (RegExp(r'^[a-z][a-z-]*:').hasMatch(text)) return SupportLogServerCode.refused;
  if (RegExp(r'time ?out|timed out').hasMatch(text)) return SupportLogServerCode.timeout;
  if (RegExp(r'clos|disconnect|socket').hasMatch(text)) return SupportLogServerCode.closed;
  return SupportLogServerCode.refused;
}

/// The allow-listed support events that may produce a line.
enum AllowedSupportEvent {
  /// A send attempt failed.
  txFailed,

  /// Persisting engine state failed.
  persistFailed,

  /// An engine task failed.
  taskError,

  /// Linking started.
  linkStart,

  /// A relay connection reconnected.
  reconnected,

  /// Linking failed.
  connectFailed,

  /// An invite retry began.
  inviteRetry,

  /// Sending an invite failed.
  inviteFailed,

  /// Accepting an invite failed.
  acceptFailed,

  /// Resetting failed.
  resetFailed,

  /// Unlocking failed.
  unlockFailed,

  /// Stored data was damaged.
  storageDamaged,

  /// Storage was unavailable.
  storageUnavailable,

  /// A room item was damaged.
  roomDamaged,

  /// An inbox item was kept for later.
  inboxKept,

  /// Answer sessions exceeded a safe bound.
  respCapped,

  /// Channel work failed.
  chanFail,

  /// The invite buffer filled.
  inviteBufferFull,

  /// An invite could not be buffered.
  inviteUnbuffered,

  /// Contact-list sync failed or was incomplete.
  listSync,

  /// A contact-list copy could not be read.
  listCopyInvalid,

  /// A restore check completed.
  restoreCheck,

  /// A list changed elsewhere.
  listElsewhere,

  /// A future list copy was encountered.
  listFuture,

  /// A list has only one relay.
  listSingle,

  /// A key was used on another device.
  keyElsewhere,
}

/// A fixed, privacy-safe description of an allowed support event.
final class SupportEventDescriptor {
  /// Creates an event description.
  const SupportEventDescriptor({
    required this.kind,
    required this.source,
    required this.text,
    this.intervalKey,
    this.urgent = false,
  });

  /// The retention behavior.
  final SupportLogRetentionKind kind;

  /// The line source.
  final SupportLogSource source;

  /// The safe line text.
  final String text;

  /// A stable key for interval deduplication.
  final String? intervalKey;

  /// Whether this event should be persisted immediately by a storage adapter.
  final bool urgent;
}

/// Formats an allowed event, or returns null when the event must remain indistinguishable.
SupportEventDescriptor? formatAllowedSupportEvent(AllowedSupportEvent event, {String detail = ''}) {
  switch (event) {
    case AllowedSupportEvent.txFailed:
      final bucket = bucketForMessageKind(detail);
      return _descriptor(
        SupportLogRetentionKind.interval,
        SupportLogSource.engine,
        'send failing (${bucket.name}), retrying',
      );
    case AllowedSupportEvent.persistFailed:
      return _descriptor(SupportLogRetentionKind.session, SupportLogSource.engine, 'save failed');
    case AllowedSupportEvent.taskError:
      return _descriptor(
        SupportLogRetentionKind.interval,
        SupportLogSource.engine,
        'task error${_errorReason(detail)}',
        intervalKey: 'task error',
      );
    case AllowedSupportEvent.linkStart:
      return _descriptor(SupportLogRetentionKind.every, SupportLogSource.link, 'started');
    case AllowedSupportEvent.reconnected:
      return _descriptor(SupportLogRetentionKind.every, SupportLogSource.relay, 'reconnected');
    case AllowedSupportEvent.connectFailed:
      if (detail == 'already') return null;
      return _descriptor(SupportLogRetentionKind.every, SupportLogSource.link, 'failed: ${scrubSupportText(detail)}');
    case AllowedSupportEvent.inviteRetry:
      return _descriptor(SupportLogRetentionKind.every, SupportLogSource.link, 'invite retry');
    case AllowedSupportEvent.inviteFailed:
      return _descriptor(SupportLogRetentionKind.every, SupportLogSource.link, 'invite failed${_errorReason(detail)}');
    case AllowedSupportEvent.acceptFailed:
      return _descriptor(SupportLogRetentionKind.every, SupportLogSource.link, 'join failed${_errorReason(detail)}');
    case AllowedSupportEvent.resetFailed:
      return _descriptor(SupportLogRetentionKind.every, SupportLogSource.engine, 'reset failed', urgent: true);
    case AllowedSupportEvent.unlockFailed:
      const allowed = {
        'wrong-pin',
        'pin-wait',
        'passkey-cancelled',
        'passkey-confirm',
        'prf-unsupported',
        'corrupt',
        'storage-unavailable',
        'storage-damaged',
      };
      return _descriptor(
        SupportLogRetentionKind.every,
        SupportLogSource.lock,
        'unlock failed: ${allowed.contains(detail) ? detail : 'other'}',
      );
    case AllowedSupportEvent.storageDamaged:
      const allowed = {'memo', 'identity', 'app', 'lock', 'contact-list'};
      return _descriptor(
        SupportLogRetentionKind.every,
        SupportLogSource.storage,
        'damaged: ${allowed.contains(detail) ? detail : 'app'}',
      );
    case AllowedSupportEvent.storageUnavailable:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.storage, 'unavailable');
    case AllowedSupportEvent.roomDamaged:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.storage, 'room item damaged');
    case AllowedSupportEvent.inboxKept:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'inbox kept');
    case AllowedSupportEvent.respCapped:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'answer sessions capped');
    case AllowedSupportEvent.chanFail:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'channel reopen failing');
    case AllowedSupportEvent.inviteBufferFull:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'invite buffer full');
    case AllowedSupportEvent.inviteUnbuffered:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'invite unbuffered');
    case AllowedSupportEvent.listSync:
      final text = switch (detail) {
        'unreachable' => 'contact list sync failed: no relay answered or accepted',
        'partial' => 'contact list sync incomplete',
        'too-big' => 'contact list too big to save',
        _ => null,
      };
      return text == null ? null : _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, text);
    case AllowedSupportEvent.listCopyInvalid:
      return _descriptor(
        SupportLogRetentionKind.interval,
        SupportLogSource.engine,
        'contact list copy could not be read',
      );
    case AllowedSupportEvent.restoreCheck:
      const allowed = {'ok', 'network', 'invalid'};
      return _descriptor(
        SupportLogRetentionKind.every,
        SupportLogSource.engine,
        'restore check: ${allowed.contains(detail) ? detail : 'other'}',
      );
    case AllowedSupportEvent.listElsewhere:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'list changed elsewhere');
    case AllowedSupportEvent.listFuture:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'list future copy');
    case AllowedSupportEvent.listSingle:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'list single relay');
    case AllowedSupportEvent.keyElsewhere:
      return _descriptor(SupportLogRetentionKind.interval, SupportLogSource.engine, 'key used on another device');
  }
}

SupportEventDescriptor _descriptor(
  SupportLogRetentionKind kind,
  SupportLogSource source,
  String text, {
  String? intervalKey,
  bool urgent = false,
}) => SupportEventDescriptor(kind: kind, source: source, text: text, intervalKey: intervalKey, urgent: urgent);

String _errorReason(String message) {
  final text = message.trim();
  const errorKeys = {
    'profile-locked',
    'reset-failed',
    'halted',
    'locked',
    'not_ready',
    'not-allowed',
    'busy',
    'corrupt',
    'identity-exists',
    'reauth-required',
    'invalid-mnemonic',
    'not-prepared',
    'wrong-pin',
    'pin-wait',
    'weak-pin',
    'storage-damaged',
    'storage-unavailable',
    'invalid-choice',
    'invalid_offer',
    'invalid_amount',
    'no_contact',
    'no_offer',
    'offline',
    'group-unreadable',
  };
  if (errorKeys.contains(text)) return ': $text';

  const heads = [
    'transport is stopped',
    'relay unreachable',
    'relay authentication rejected',
    'no relay answered the request',
    'relay list (kind',
    'KeyPackage could not be created',
    'KeyPackage is not available on any relay',
    'peer pubkey must be 64 lowercase hex',
    'cannot invite myself',
    'peer KeyPackage is not eligible',
    'no relay accepted the group commit',
    'Welcome was not delivered',
    'peer is not a member after the invite commit',
    'no KeyPackage found for peer',
    'invite not found',
    'Welcome is not for a two-member group with its inviter',
    'invite refused (shape)',
    'group is ',
    'no relay accepted the message',
    'at least one relay is required',
  ];
  String? head;
  for (final candidate in heads) {
    if (text.startsWith(candidate)) {
      head = candidate;
      break;
    }
  }
  if (head == null) {
    final code = classifyServerCode(text.replaceAll(RegExp(r'''wss?://[^\s"'<>()]+''', caseSensitive: false), ' '));
    return ' (${code.name})';
  }
  final label = head == 'relay list (kind'
      ? 'relay list not accepted'
      : head == 'group is '
      ? 'group not active'
      : head;
  final rest = text
      .substring(head.length)
      .replaceAll(RegExp(r'''wss?://[^\s"'<>()]+''', caseSensitive: false), ' ')
      .replaceFirst(RegExp(r'^[\s:;,()]+'), '')
      .trim();
  if (rest.isEmpty || head == 'group is ' || head == 'relay unreachable') return ': $label';
  return ': $label (${classifyServerCode(rest).name})';
}
