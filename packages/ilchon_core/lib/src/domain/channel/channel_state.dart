/// What I remember about the 1:1 room with one contact.
library;

import '../shared/ids.dart';
import '../shared/instant.dart';

/// What made me move to the current room.
enum ChannelBoundBy {
  /// The other person opened the room and I followed.
  remote,

  /// A valid QR tag from the other person put me in the room.
  tag,
}

/// What the room layer reports about the room I remember.
enum ChannelRoomStatus {
  /// The room exists and I can read it.
  ok,

  /// The room is gone.
  missing,

  /// The room exists but I cannot read it.
  unreadable,

  /// The room exists but its other side is not in it any more.
  stranded,
}

/// What an answer to a room request had reached when it was set aside.
final class AnswerBackup {
  /// A backup with the tries and the last try time it holds.
  const AnswerBackup({this.tries, this.triedAt});

  /// How many tries had been made, or null when none is recorded.
  final int? tries;

  /// When the last try was made, or null when none is recorded.
  final Instant? triedAt;

  @override
  bool operator ==(Object other) =>
      other is AnswerBackup && other.tries == tries && other.triedAt?.epochMs == triedAt?.epochMs;

  @override
  int get hashCode => Object.hash(tries, triedAt?.epochMs);

  @override
  String toString() => 'AnswerBackup(tries: $tries, triedAt: ${triedAt?.epochMs})';
}

/// The room with one contact and the bookkeeping around moving to another one. One value per contact.
final class ChannelState {
  /// A state with these values. The lists are copied and cannot be changed afterwards.
  ChannelState({
    this.room,
    this.roomSentAtS,
    this.roomAt,
    List<Instant> moves = const <Instant>[],
    List<Instant> answered = const <Instant>[],
    this.moving,
    this.answerFrom,
    this.pending = false,
    this.tries = 0,
    this.triedAt,
    this.pinnedUntil,
    this.boundBy,
    this.peerSentAtS,
  }) : moves = List<Instant>.unmodifiable(moves),
       answered = List<Instant>.unmodifiable(answered);

  /// No room and nothing recorded.
  const ChannelState.empty()
    : room = null,
      roomSentAtS = null,
      roomAt = null,
      moves = const <Instant>[],
      answered = const <Instant>[],
      moving = null,
      answerFrom = null,
      pending = false,
      tries = 0,
      triedAt = null,
      pinnedUntil = null,
      boundBy = null,
      peerSentAtS = null;

  /// The room in use, or null when there is none.
  final RoomId? room;

  /// When the room was created, in unix seconds on the clock of the side that created it (the lower side).
  final int? roomSentAtS;

  /// When I started using the room, in unix milliseconds on my clock.
  final Instant? roomAt;

  /// When I moved to a new room lately.
  final List<Instant> moves;

  /// When I moved to a new room because the other person asked, lately.
  final List<Instant> answered;

  /// When I began creating a new room, or null when I am not.
  final Instant? moving;

  /// What an unanswered room request had reached, or null when there is none.
  final AnswerBackup? answerFrom;

  /// Whether I wait for the first message of a room I just entered.
  final bool pending;

  /// How many times I tried to reach the other person in this room.
  final int tries;

  /// When I last tried, or null when I have not.
  final Instant? triedAt;

  /// Until when the room is protected from being replaced, or null when it is not.
  final Instant? pinnedUntil;

  /// What put me in the current room, or null when it is not known.
  final ChannelBoundBy? boundBy;

  /// The earliest send time the other person claimed for a message, in unix seconds on their clock.
  final int? peerSentAtS;

  /// A copy with the given values replaced. A nullable value is only cleared by its `clear` flag;
  /// a null argument keeps the current value.
  ChannelState copyWith({
    RoomId? room,
    bool clearRoom = false,
    int? roomSentAtS,
    bool clearRoomSentAtS = false,
    Instant? roomAt,
    bool clearRoomAt = false,
    List<Instant>? moves,
    List<Instant>? answered,
    Instant? moving,
    bool clearMoving = false,
    AnswerBackup? answerFrom,
    bool clearAnswerFrom = false,
    bool? pending,
    int? tries,
    Instant? triedAt,
    bool clearTriedAt = false,
    Instant? pinnedUntil,
    bool clearPinnedUntil = false,
    ChannelBoundBy? boundBy,
    bool clearBoundBy = false,
    int? peerSentAtS,
    bool clearPeerSentAtS = false,
  }) => ChannelState(
    room: clearRoom ? null : (room ?? this.room),
    roomSentAtS: clearRoomSentAtS ? null : (roomSentAtS ?? this.roomSentAtS),
    roomAt: clearRoomAt ? null : (roomAt ?? this.roomAt),
    moves: moves ?? this.moves,
    answered: answered ?? this.answered,
    moving: clearMoving ? null : (moving ?? this.moving),
    answerFrom: clearAnswerFrom ? null : (answerFrom ?? this.answerFrom),
    pending: pending ?? this.pending,
    tries: tries ?? this.tries,
    triedAt: clearTriedAt ? null : (triedAt ?? this.triedAt),
    pinnedUntil: clearPinnedUntil ? null : (pinnedUntil ?? this.pinnedUntil),
    boundBy: clearBoundBy ? null : (boundBy ?? this.boundBy),
    peerSentAtS: clearPeerSentAtS ? null : (peerSentAtS ?? this.peerSentAtS),
  );

  @override
  bool operator ==(Object other) =>
      other is ChannelState &&
      other.room?.value == room?.value &&
      other.roomSentAtS == roomSentAtS &&
      other.roomAt?.epochMs == roomAt?.epochMs &&
      _sameInstants(other.moves, moves) &&
      _sameInstants(other.answered, answered) &&
      other.moving?.epochMs == moving?.epochMs &&
      other.answerFrom == answerFrom &&
      other.pending == pending &&
      other.tries == tries &&
      other.triedAt?.epochMs == triedAt?.epochMs &&
      other.pinnedUntil?.epochMs == pinnedUntil?.epochMs &&
      other.boundBy == boundBy &&
      other.peerSentAtS == peerSentAtS;

  @override
  int get hashCode => Object.hash(
    room?.value,
    roomSentAtS,
    roomAt?.epochMs,
    Object.hashAll(moves.map((m) => m.epochMs)),
    Object.hashAll(answered.map((a) => a.epochMs)),
    moving?.epochMs,
    answerFrom,
    pending,
    tries,
    triedAt?.epochMs,
    pinnedUntil?.epochMs,
    boundBy,
    peerSentAtS,
  );

  @override
  String toString() => 'ChannelState(<redacted>)';
}

bool _sameInstants(List<Instant> a, List<Instant> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].epochMs != b[i].epochMs) return false;
  }
  return true;
}

/// Why a room cannot be used right now and when to try again.
final class ReopenWait {
  /// A wait that began at [since].
  const ReopenWait({required this.since, this.retryAt, required this.suggestRescan});

  /// When the room stopped working for me.
  final Instant since;

  /// When moving to a new room is allowed again, or null when it is allowed now.
  final Instant? retryAt;

  /// Whether to suggest scanning the other person's QR again, because the tries so far did not help.
  final bool suggestRescan;

  @override
  bool operator ==(Object other) =>
      other is ReopenWait &&
      other.since.epochMs == since.epochMs &&
      other.retryAt?.epochMs == retryAt?.epochMs &&
      other.suggestRescan == suggestRescan;

  @override
  int get hashCode => Object.hash(since.epochMs, retryAt?.epochMs, suggestRescan);

  @override
  String toString() =>
      'ReopenWait(since: ${since.epochMs}, retryAt: ${retryAt?.epochMs}, suggestRescan: $suggestRescan)';
}
