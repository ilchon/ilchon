/// The rules of the 1:1 room: who may create it, how often it may move, and what an incoming invite means.
library;

import '../relationship/relationship.dart';
import '../shared/ids.dart';
import '../shared/instant.dart';
import 'channel_state.dart';

/// How many times the room may move within [channelWindow].
const int channelMovesMax = 2;

/// The span in which moves are counted.
const Duration channelWindow = Duration(hours: 24);

/// The shortest time between two tries to reach the other person.
const Duration channelMinGap = Duration(seconds: 60);

/// The wait before each next try to reach the other person; the last entry repeats.
const List<Duration> channelRetrySchedule = [
  Duration(seconds: 60),
  Duration(minutes: 10),
  Duration(hours: 1),
  Duration(hours: 6),
  Duration(hours: 6),
  Duration(hours: 6),
  Duration(hours: 24),
];

/// How long a new room waits for the first message of the other person.
const Duration pendingFirstWait = Duration(hours: 24);

/// How long each later wait for the other person lasts.
const Duration pendingNextWait = Duration(days: 7);

/// After this many failed tries a new scan of the other person's QR is suggested.
const int reopenScanTries = 3;

/// How far ahead of my clock the send time of an invite may be, in seconds, before the invite is not believed.
/// Two phones rarely agree to the second, so some difference is normal.
const int futureSentSkewSeconds = 600;

/// How long a room is protected from being replaced once it is pinned.
const Duration channelPinDuration = Duration(days: 7);

/// Whether the room cannot be used: a move is under way, there is no room, or the room layer cannot use it.
bool isChannelBroken(ChannelState state, ChannelRoomStatus roomStatus) =>
    state.moving != null || state.room == null || roomStatus != ChannelRoomStatus.ok;

/// Whether the room is protected from being replaced at [now].
bool isChannelPinned(ChannelState state, Instant now) {
  final until = state.pinnedUntil;
  return until != null && now.epochMs < until.epochMs;
}

/// Whether an invite sent at [inviteSentAtS] (unix seconds on the sender's clock) claims a time further ahead
/// of [now] than [futureSentSkewSeconds] allows.
bool isFutureInvite({required int inviteSentAtS, required Instant now}) =>
    inviteSentAtS > (now.epochMs ~/ 1000) + futureSentSkewSeconds;

/// Whether a room request sent at [requestSentAtS] was overtaken by something I already know.
///
/// When the other person has shown a message of theirs ([ChannelState.peerSentAtS] or [runtimePeerSentAtS], the
/// earliest wins), a request sent at or before that message is old news. Otherwise a request that was sent
/// clearly before the room I have was created is old; the skew allowance covers clocks that differ a little.
bool isStaleRoomRequest({required ChannelState state, required int requestSentAtS, int? runtimePeerSentAtS}) {
  final recorded = state.peerSentAtS;
  int? earliestPeerS = recorded;
  if (runtimePeerSentAtS != null && (earliestPeerS == null || runtimePeerSentAtS < earliestPeerS)) {
    earliestPeerS = runtimePeerSentAtS;
  }
  if (earliestPeerS != null) return requestSentAtS <= earliestPeerS;
  final roomSentAtS = state.roomSentAtS;
  if (roomSentAtS != null) return requestSentAtS + futureSentSkewSeconds <= roomSentAtS;
  return false;
}

/// The [timestamps] that lie in the span of [window] that ends at [now]: after `now - window`, up to and including
/// [now]. Their order is kept.
List<Instant> recentTimestampsWithin(List<Instant> timestamps, Instant now, {Duration window = channelWindow}) {
  final from = now.epochMs - window.inMilliseconds;
  return [
    for (final t in timestamps)
      if (t.epochMs > from && t.epochMs <= now.epochMs) t,
  ];
}

/// Whether I may move to a new room at [now]: fewer than [channelMovesMax] moves in the last [channelWindow].
bool canMoveChannel(ChannelState state, Instant now) =>
    recentTimestampsWithin(state.moves, now).length < channelMovesMax;

/// Whether I may answer a room request with a new room at [now]. Answers count together with my own moves.
bool canAnswerRoomRequest(ChannelState state, Instant now) =>
    recentTimestampsWithin(state.moves, now).length + recentTimestampsWithin(state.answered, now).length <
    channelMovesMax;

/// How long to wait before try number [tries] + 1: none before the first try, then the schedule, whose last
/// entry repeats.
Duration nextChannelRetryDelay(int tries) {
  if (tries <= 0) return Duration.zero;
  final last = channelRetrySchedule.length - 1;
  final index = tries - 1;
  return channelRetrySchedule[index > last ? last : index];
}

/// [state] with the room protected from being replaced for [channelPinDuration] from [now].
ChannelState pinChannel(ChannelState state, Instant now) =>
    state.copyWith(pinnedUntil: Instant(now.epochMs + channelPinDuration.inMilliseconds));

/// [state] after I entered [room], created at [roomSentAtS] (unix seconds on the creator's clock), at [now].
///
/// Any move under way and any open room request are finished, the tries start over, and what the other person
/// claimed about their messages belongs to the old room, so it is forgotten. [now] is recorded as an answer when
/// [countInAnswered] is set, otherwise as a move; either list keeps only the newest [channelMovesMax] of the
/// last [channelWindow]. [markPending] makes me wait for the other person's first message in the new room.
ChannelState bindChannelRoom(
  ChannelState state, {
  required RoomId room,
  required int roomSentAtS,
  required Instant now,
  required ChannelBoundBy? boundBy,
  bool countInAnswered = false,
  bool markPending = false,
}) {
  final moves = countInAnswered ? state.moves : _withNewest(state.moves, now);
  final answered = countInAnswered ? _withNewest(state.answered, now) : state.answered;
  return ChannelState(
    room: room,
    roomSentAtS: roomSentAtS,
    roomAt: now,
    moves: moves,
    answered: answered,
    pending: markPending,
    pinnedUntil: state.pinnedUntil,
    boundBy: boundBy,
  );
}

List<Instant> _withNewest(List<Instant> timestamps, Instant now) {
  final kept = [...recentTimestampsWithin(timestamps, now), now];
  return kept.length > channelMovesMax ? kept.sublist(kept.length - channelMovesMax) : kept;
}

/// [state] after the other person showed a message they claim to have sent at [claimedAtS] (unix seconds on their
/// clock). The earliest claim is kept. The message ends any waiting for them and the tries start over.
ChannelState recordPeerMessageSentAt(ChannelState state, int claimedAtS) {
  final known = state.peerSentAtS;
  return state.copyWith(
    peerSentAtS: known == null || claimedAtS < known ? claimedAtS : known,
    pending: false,
    tries: 0,
    clearTriedAt: true,
  );
}

/// What to tell me about a room that does not work, or null when nothing is wrong on my side.
///
/// Only my own facts count: a failed text of mine, no room, a room the room layer cannot use, or, as the higher
/// side, a move that I started. A request or move of the other person never shows a wait while my room works.
/// When moving is not allowed yet, [ReopenWait.retryAt] is when the oldest recent move leaves [channelWindow].
ReopenWait? deriveReopenWait({
  required ChannelState state,
  required ChannelRoomStatus roomStatus,
  required bool latestTextFailedInSession,
  required PeerRole myRole,
  required Instant now,
}) {
  final mine =
      latestTextFailedInSession ||
      state.room == null ||
      roomStatus != ChannelRoomStatus.ok ||
      (myRole == PeerRole.higher && state.moving != null);
  if (!mine) return null;

  Instant? retryAt;
  if (!canMoveChannel(state, now)) {
    final recent = recentTimestampsWithin(state.moves, now);
    var oldest = recent.first.epochMs;
    for (final move in recent) {
      if (move.epochMs < oldest) oldest = move.epochMs;
    }
    retryAt = Instant(oldest + channelWindow.inMilliseconds);
  }
  return ReopenWait(
    since: state.moving ?? state.triedAt ?? state.roomAt ?? now,
    retryAt: retryAt,
    suggestRescan: state.tries >= reopenScanTries,
  );
}

/// What to do with an invite that came in.
sealed class InviteDecision {
  /// Subclasses only.
  const InviteDecision();
}

/// Why an invite is ignored.
enum InviteIgnoreReason {
  /// The sender is nobody I connected to. An invite never makes a contact.
  stranger,

  /// The invite is from myself.
  selfSender,

  /// The invite claims a send time further ahead than clocks can differ.
  futureTimestamp,

  /// The invite is not newer than the room I have.
  olderOrSameRoom,

  /// My room is pinned.
  pinned,

  /// I moved too often lately.
  moveLimitExceeded,

  /// I answered too many room requests lately.
  answerLimitExceeded,

  /// The room request is older than what I already know.
  staleRequest,
}

/// The invite carries a valid QR tag: enter its room whatever the pin, the order and the move limit say.
final class AcceptTaggedMove extends InviteDecision {
  /// A tagged move. It counts as an answer, not as a move of mine, because the other person's scan asked for it.
  const AcceptTaggedMove({this.countsAsAnswer = true});

  /// Whether the move is recorded in [ChannelState.answered] instead of [ChannelState.moves].
  final bool countsAsAnswer;

  @override
  bool operator ==(Object other) => other is AcceptTaggedMove && other.countsAsAnswer == countsAsAnswer;

  @override
  int get hashCode => Object.hash('AcceptTaggedMove', countsAsAnswer);

  @override
  String toString() => 'AcceptTaggedMove(countsAsAnswer: $countsAsAnswer)';
}

/// The lower side opened a newer room: move to it.
final class AcceptRemoteMove extends InviteDecision {
  /// A move to the room of the other person.
  const AcceptRemoteMove();

  @override
  bool operator ==(Object other) => other is AcceptRemoteMove;

  @override
  int get hashCode => (AcceptRemoteMove).hashCode;

  @override
  String toString() => 'AcceptRemoteMove()';
}

/// The higher side cannot create a room. Its invite is not entered; it is a request that I, the lower side,
/// create a new room.
final class TreatAsRoomRequest extends InviteDecision {
  /// A request for a new room.
  const TreatAsRoomRequest();

  @override
  bool operator ==(Object other) => other is TreatAsRoomRequest;

  @override
  int get hashCode => (TreatAsRoomRequest).hashCode;

  @override
  String toString() => 'TreatAsRoomRequest()';
}

/// The invite is dropped.
final class IgnoreInvite extends InviteDecision {
  /// An ignored invite and why.
  const IgnoreInvite(this.reason);

  /// Why the invite is dropped.
  final InviteIgnoreReason reason;

  @override
  bool operator ==(Object other) => other is IgnoreInvite && other.reason == reason;

  @override
  int get hashCode => Object.hash('IgnoreInvite', reason);

  @override
  String toString() => 'IgnoreInvite(${reason.name})';
}

/// What an invite from [relation]'s person means for me, at [now].
///
/// A stranger's invite is always dropped: moving or reopening a room never creates a contact. A contact and a
/// deleted person get the same answer, so the sender cannot tell whether I deleted them. An invite with a valid
/// QR tag is accepted whatever the pin, the order and the move limit say.
///
/// Without a tag the lower side creates rooms: its invite is a move to a newer room, as long as my room is not
/// pinned and I did not move too often. The higher side cannot create a room, so its invite is a request to me,
/// the lower side, for a new one; it is dropped when it is old news or pinned, and when my room works it also
/// counts against the answer limit.
InviteDecision evaluateIncomingInvite({
  required PeerId me,
  required PeerRelation relation,
  required ChannelState channel,
  required ChannelRoomStatus roomStatus,
  required int inviteSentAtS,
  required Instant now,
  required bool hasValidTag,
  int? runtimePeerSentAtS,
}) {
  if (me.hex == relation.peer.hex) return const IgnoreInvite(InviteIgnoreReason.selfSender);
  if (relation is Stranger) return const IgnoreInvite(InviteIgnoreReason.stranger);
  if (isFutureInvite(inviteSentAtS: inviteSentAtS, now: now)) {
    return const IgnoreInvite(InviteIgnoreReason.futureTimestamp);
  }
  if (hasValidTag) return const AcceptTaggedMove();

  // The role of the sender, not mine: the lower side creates rooms.
  final senderRole = peerRoleOf(relation.peer, me);
  if (isChannelPinned(channel, now)) return const IgnoreInvite(InviteIgnoreReason.pinned);

  if (senderRole == PeerRole.lower) {
    final roomSentAtS = channel.roomSentAtS;
    if (roomSentAtS != null && inviteSentAtS <= roomSentAtS) {
      return const IgnoreInvite(InviteIgnoreReason.olderOrSameRoom);
    }
    if (!canMoveChannel(channel, now)) return const IgnoreInvite(InviteIgnoreReason.moveLimitExceeded);
    return const AcceptRemoteMove();
  }

  if (isStaleRoomRequest(state: channel, requestSentAtS: inviteSentAtS, runtimePeerSentAtS: runtimePeerSentAtS)) {
    return const IgnoreInvite(InviteIgnoreReason.staleRequest);
  }
  if (isChannelBroken(channel, roomStatus)) return const TreatAsRoomRequest();
  if (canAnswerRoomRequest(channel, now)) return const TreatAsRoomRequest();
  return const IgnoreInvite(InviteIgnoreReason.answerLimitExceeded);
}
