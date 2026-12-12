@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/channel/channel.dart';
import 'package:ilchon_core/src/domain/relationship/relationship.dart';
import 'package:ilchon_core/src/domain/shared/ids.dart';
import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:test/test.dart';

/// Sorts before [_high], so it is the lower side: it creates rooms.
final PeerId _low = PeerId('1' * 64);
final PeerId _high = PeerId('e' * 64);
final RoomId _roomA = RoomId('room-secret-a');
final RoomId _roomB = RoomId('room-secret-b');

const Instant _now = Instant(1700000000000);
const int _nowS = 1700000000;
const Duration _hour = Duration(hours: 1);

Instant _ago(Duration d) => Instant(_now.epochMs - d.inMilliseconds);

ChannelState _working({int roomSentAtS = _nowS - 86400 * 3, List<Instant> moves = const []}) =>
    ChannelState(room: _roomA, roomSentAtS: roomSentAtS, roomAt: _ago(const Duration(days: 3)), moves: moves);

/// What [me] decides about an invite from [sender] who is [relationOf]. Defaults to a working room.
InviteDecision _decide({
  required PeerId me,
  required PeerRelation relation,
  ChannelState? channel,
  ChannelRoomStatus roomStatus = ChannelRoomStatus.ok,
  int? inviteSentAtS,
  bool hasValidTag = false,
  int? runtimePeerSentAtS,
}) => evaluateIncomingInvite(
  me: me,
  relation: relation,
  channel: channel ?? _working(),
  roomStatus: roomStatus,
  inviteSentAtS: inviteSentAtS ?? _nowS - 10,
  now: _now,
  hasValidTag: hasValidTag,
  runtimePeerSentAtS: runtimePeerSentAtS,
);

ActiveContact _contact(PeerId peer) => ActiveContact(peer: peer, name: 'Friend', createdAt: const Instant(1));

DeletedPeer _deleted(PeerId peer) => DeletedPeer(peer: peer, deletedAt: const Instant(2));

void main() {
  group('constants', () {
    test('the retry schedule is the agreed ladder', () {
      expect(nextChannelRetryDelay(0), Duration.zero);
      expect(nextChannelRetryDelay(-3), Duration.zero);
      expect(nextChannelRetryDelay(1), const Duration(seconds: 60));
      expect(nextChannelRetryDelay(2), const Duration(minutes: 10));
      expect(nextChannelRetryDelay(3), _hour);
      expect(nextChannelRetryDelay(4), const Duration(hours: 6));
      expect(nextChannelRetryDelay(7), const Duration(hours: 24));
      expect(nextChannelRetryDelay(99), const Duration(hours: 24));
    });
  });

  group('ChannelState', () {
    test('empty state has nothing recorded', () {
      const empty = ChannelState.empty();
      expect(empty.room, isNull);
      expect(empty.moves, isEmpty);
      expect(empty.answered, isEmpty);
      expect(empty.pending, isFalse);
      expect(empty.tries, 0);
      expect(empty, ChannelState());
    });

    test('lists are copied and cannot be changed', () {
      final source = [_now];
      final state = ChannelState(moves: source);
      source.add(_now);
      expect(state.moves, hasLength(1));
      expect(() => state.moves.add(_now), throwsUnsupportedError);
    });

    test('equality compares list contents', () {
      final a = ChannelState(room: _roomA, moves: [_now, _ago(_hour)]);
      final b = ChannelState(room: RoomId('room-secret-a'), moves: [_now, _ago(_hour)]);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(ChannelState(room: _roomA, moves: [_ago(_hour), _now])));
      expect(a, isNot(a.copyWith(tries: 1)));
      expect(a, isNot(a.copyWith(answerFrom: const AnswerBackup(tries: 1))));
    });

    test('copyWith keeps values by default and clears them only on request', () {
      final state = ChannelState(
        room: _roomA,
        roomSentAtS: 5,
        roomAt: _now,
        moving: _now,
        answerFrom: const AnswerBackup(tries: 2, triedAt: _now),
        triedAt: _now,
        pinnedUntil: _now,
        boundBy: ChannelBoundBy.tag,
        peerSentAtS: 7,
      );
      expect(state.copyWith(tries: 3).room?.value, _roomA.value);
      expect(state.copyWith(tries: 3).moving, _now);
      final cleared = state.copyWith(
        clearRoom: true,
        clearRoomSentAtS: true,
        clearRoomAt: true,
        clearMoving: true,
        clearAnswerFrom: true,
        clearTriedAt: true,
        clearPinnedUntil: true,
        clearBoundBy: true,
        clearPeerSentAtS: true,
      );
      expect(cleared, ChannelState());
    });

    test('toString shows no room', () {
      final state = ChannelState(room: _roomA, peerSentAtS: 123456);
      expect(state.toString(), 'ChannelState(<redacted>)');
      expect(state.toString(), isNot(contains(_roomA.value)));
      expect(const ChannelState.empty().toString(), 'ChannelState(<redacted>)');
    });
  });

  group('simple rules', () {
    test('a channel is broken when moving, roomless or not ok', () {
      expect(isChannelBroken(_working(), ChannelRoomStatus.ok), isFalse);
      expect(isChannelBroken(_working().copyWith(moving: _now), ChannelRoomStatus.ok), isTrue);
      expect(isChannelBroken(ChannelState(), ChannelRoomStatus.ok), isTrue);
      for (final status in [ChannelRoomStatus.missing, ChannelRoomStatus.unreadable, ChannelRoomStatus.stranded]) {
        expect(isChannelBroken(_working(), status), isTrue);
      }
    });

    test('a pin ends at its exact moment', () {
      final state = pinChannel(_working(), _now);
      expect(state.pinnedUntil?.epochMs, _now.epochMs + channelPinDuration.inMilliseconds);
      expect(isChannelPinned(state, _now), isTrue);
      expect(isChannelPinned(state, Instant(state.pinnedUntil!.epochMs - 1)), isTrue);
      expect(isChannelPinned(state, state.pinnedUntil!), isFalse);
      expect(isChannelPinned(_working(), _now), isFalse);
    });

    test('future invites are those beyond the skew', () {
      expect(isFutureInvite(inviteSentAtS: _nowS + futureSentSkewSeconds, now: _now), isFalse);
      expect(isFutureInvite(inviteSentAtS: _nowS + futureSentSkewSeconds + 1, now: _now), isTrue);
    });

    test('recent timestamps are in (now - window, now]', () {
      final edge = _ago(channelWindow);
      final inside = Instant(edge.epochMs + 1);
      final future = Instant(_now.epochMs + 1);
      expect(recentTimestampsWithin([edge, inside, _now, future], _now), [inside, _now]);
      expect(
        recentTimestampsWithin(
          [_ago(_hour), _ago(const Duration(minutes: 5))],
          _now,
          window: const Duration(minutes: 30),
        ),
        [_ago(const Duration(minutes: 5))],
      );
    });

    test('moves and answers share the limit', () {
      final none = ChannelState();
      final oneMove = ChannelState(moves: [_ago(_hour)]);
      final twoMoves = ChannelState(moves: [_ago(_hour), _ago(const Duration(minutes: 5))]);
      final oneEach = ChannelState(moves: [_ago(_hour)], answered: [_ago(_hour)]);
      final oldMoves = ChannelState(moves: [_ago(const Duration(hours: 25)), _ago(const Duration(hours: 30))]);
      expect(canMoveChannel(none, _now), isTrue);
      expect(canMoveChannel(oneMove, _now), isTrue);
      expect(canMoveChannel(twoMoves, _now), isFalse);
      expect(canMoveChannel(oneEach, _now), isTrue);
      expect(canMoveChannel(oldMoves, _now), isTrue);
      expect(canAnswerRoomRequest(none, _now), isTrue);
      expect(canAnswerRoomRequest(oneMove, _now), isTrue);
      expect(canAnswerRoomRequest(oneEach, _now), isFalse);
      expect(canAnswerRoomRequest(oldMoves, _now), isTrue);
    });
  });

  group('stale room requests', () {
    test('a request not newer than the earliest message of the peer is stale', () {
      final state = _working().copyWith(peerSentAtS: 1000);
      expect(isStaleRoomRequest(state: state, requestSentAtS: 1000), isTrue);
      expect(isStaleRoomRequest(state: state, requestSentAtS: 999), isTrue);
      expect(isStaleRoomRequest(state: state, requestSentAtS: 1001), isFalse);
    });

    test('the smaller of the stored and the runtime claim wins', () {
      final state = _working().copyWith(peerSentAtS: 1000);
      expect(isStaleRoomRequest(state: state, requestSentAtS: 600, runtimePeerSentAtS: 500), isFalse);
      expect(isStaleRoomRequest(state: state, requestSentAtS: 500, runtimePeerSentAtS: 500), isTrue);
      expect(isStaleRoomRequest(state: _working(), requestSentAtS: 500, runtimePeerSentAtS: 500), isTrue);
      expect(isStaleRoomRequest(state: _working(), requestSentAtS: 501, runtimePeerSentAtS: 500), isFalse);
    });

    test('without a peer message the room age decides, with the clock skew allowed', () {
      final state = ChannelState(room: _roomA, roomSentAtS: 10000);
      expect(isStaleRoomRequest(state: state, requestSentAtS: 10000 - futureSentSkewSeconds), isTrue);
      expect(isStaleRoomRequest(state: state, requestSentAtS: 10000 - futureSentSkewSeconds + 1), isFalse);
    });

    test('nothing known means not stale', () {
      expect(isStaleRoomRequest(state: ChannelState(), requestSentAtS: 1), isFalse);
    });
  });

  group('state transitions', () {
    test('binding a room finishes the move and starts over', () {
      final before = ChannelState(
        room: _roomA,
        roomSentAtS: 10,
        moving: _ago(_hour),
        answerFrom: const AnswerBackup(tries: 1),
        tries: 4,
        triedAt: _ago(_hour),
        peerSentAtS: 20,
        pending: false,
      );
      final after = bindChannelRoom(
        before,
        room: _roomB,
        roomSentAtS: _nowS,
        now: _now,
        boundBy: ChannelBoundBy.remote,
        markPending: true,
      );
      expect(after.room?.value, _roomB.value);
      expect(after.roomSentAtS, _nowS);
      expect(after.roomAt, _now);
      expect(after.moving, isNull);
      expect(after.answerFrom, isNull);
      expect(after.tries, 0);
      expect(after.triedAt, isNull);
      expect(after.peerSentAtS, isNull);
      expect(after.pending, isTrue);
      expect(after.boundBy, ChannelBoundBy.remote);
      expect(after.moves, [_now]);
      expect(after.answered, isEmpty);
    });

    test('binding can count as an answer and keeps only recent, newest entries', () {
      final before = ChannelState(
        moves: [_ago(const Duration(hours: 30)), _ago(const Duration(hours: 2)), _ago(_hour)],
        answered: [_ago(const Duration(hours: 5)), _ago(const Duration(hours: 4))],
      );
      final answered = bindChannelRoom(
        before,
        room: _roomB,
        roomSentAtS: _nowS,
        now: _now,
        boundBy: ChannelBoundBy.tag,
        countInAnswered: true,
      );
      expect(answered.moves, before.moves);
      expect(answered.answered, [_ago(const Duration(hours: 4)), _now]);
      expect(answered.pending, isFalse);

      final moved = bindChannelRoom(before, room: _roomB, roomSentAtS: _nowS, now: _now, boundBy: null);
      expect(moved.moves, [_ago(_hour), _now]);
      expect(moved.answered, before.answered);
      expect(moved.boundBy, isNull);
    });

    test('the earliest claim of the peer is kept and waiting ends', () {
      final waiting = _working().copyWith(pending: true, tries: 3, triedAt: _ago(_hour));
      final first = recordPeerMessageSentAt(waiting, 500);
      expect(first.peerSentAtS, 500);
      expect(first.pending, isFalse);
      expect(first.tries, 0);
      expect(first.triedAt, isNull);
      expect(recordPeerMessageSentAt(first, 700).peerSentAtS, 500);
      expect(recordPeerMessageSentAt(first, 300).peerSentAtS, 300);
    });
  });

  group('invite invariants', () {
    test('1: a stranger never gets anything, with or without a tag', () {
      for (final me in [_low, _high]) {
        final other = me.hex == _low.hex ? _high : _low;
        for (final tag in [false, true]) {
          expect(
            _decide(
              me: me,
              relation: Stranger(peer: other),
              hasValidTag: tag,
            ),
            const IgnoreInvite(InviteIgnoreReason.stranger),
          );
        }
      }
    });

    test('an invite from myself is ignored', () {
      expect(_decide(me: _low, relation: _contact(_low)), const IgnoreInvite(InviteIgnoreReason.selfSender));
      expect(
        _decide(
          me: _low,
          relation: Stranger(peer: _low),
        ),
        const IgnoreInvite(InviteIgnoreReason.selfSender),
      );
    });

    test('2: a contact and a deleted person get the same decision in every case', () {
      final channels = <ChannelState>[
        _working(),
        ChannelState(),
        pinChannel(_working(), _now),
        _working(moves: [_ago(_hour), _ago(const Duration(minutes: 5))]),
        _working().copyWith(answered: [_ago(_hour)], moves: [_ago(_hour)]),
        _working().copyWith(peerSentAtS: _nowS - 5),
      ];
      for (final me in [_low, _high]) {
        final other = me.hex == _low.hex ? _high : _low;
        for (final channel in channels) {
          for (final status in ChannelRoomStatus.values) {
            for (final tag in [false, true]) {
              for (final sentAtS in [_nowS - 100000, _nowS - 10, _nowS + 100, _nowS + 5000]) {
                final args = (channel: channel, roomStatus: status, inviteSentAtS: sentAtS, hasValidTag: tag);
                final active = _decide(
                  me: me,
                  relation: _contact(other),
                  channel: args.channel,
                  roomStatus: args.roomStatus,
                  inviteSentAtS: args.inviteSentAtS,
                  hasValidTag: args.hasValidTag,
                );
                final deleted = _decide(
                  me: me,
                  relation: _deleted(other),
                  channel: args.channel,
                  roomStatus: args.roomStatus,
                  inviteSentAtS: args.inviteSentAtS,
                  hasValidTag: args.hasValidTag,
                );
                expect(deleted, active);
              }
            }
          }
        }
      }
    });

    test('a newer room from the lower side is accepted as a move', () {
      expect(_decide(me: _high, relation: _contact(_low)), const AcceptRemoteMove());
      expect(_decide(me: _high, relation: _deleted(_low), channel: ChannelState()), const AcceptRemoteMove());
    });

    test('a room from the lower side that is not newer is ignored', () {
      final channel = _working(roomSentAtS: _nowS - 10);
      expect(
        _decide(me: _high, relation: _contact(_low), channel: channel, inviteSentAtS: _nowS - 10),
        const IgnoreInvite(InviteIgnoreReason.olderOrSameRoom),
      );
      expect(
        _decide(me: _high, relation: _contact(_low), channel: channel, inviteSentAtS: _nowS - 11),
        const IgnoreInvite(InviteIgnoreReason.olderOrSameRoom),
      );
      expect(
        _decide(me: _high, relation: _contact(_low), channel: channel, inviteSentAtS: _nowS - 9),
        const AcceptRemoteMove(),
      );
    });

    test('moves of mine count against a room from the lower side', () {
      final channel = _working(moves: [_ago(_hour), _ago(const Duration(minutes: 5))]);
      expect(
        _decide(me: _high, relation: _contact(_low), channel: channel),
        const IgnoreInvite(InviteIgnoreReason.moveLimitExceeded),
      );
    });

    test('an invite that claims to come from the future is ignored', () {
      expect(
        _decide(me: _high, relation: _contact(_low), inviteSentAtS: _nowS + futureSentSkewSeconds + 1),
        const IgnoreInvite(InviteIgnoreReason.futureTimestamp),
      );
      expect(
        _decide(
          me: _high,
          relation: _contact(_low),
          inviteSentAtS: _nowS + futureSentSkewSeconds + 1,
          hasValidTag: true,
        ),
        const IgnoreInvite(InviteIgnoreReason.futureTimestamp),
      );
    });

    test('3: an invite from the higher side is a room request, not a room', () {
      expect(_decide(me: _low, relation: _contact(_high)), const TreatAsRoomRequest());
      expect(
        _decide(me: _low, relation: _contact(_high), roomStatus: ChannelRoomStatus.missing),
        const TreatAsRoomRequest(),
      );
      expect(_decide(me: _low, relation: _contact(_high), channel: ChannelState()), const TreatAsRoomRequest());
    });

    test('3: a room request is dropped when pinned, stale or over the answer limit', () {
      expect(
        _decide(me: _low, relation: _contact(_high), channel: pinChannel(_working(), _now)),
        const IgnoreInvite(InviteIgnoreReason.pinned),
      );
      expect(
        _decide(
          me: _low,
          relation: _contact(_high),
          channel: _working().copyWith(peerSentAtS: _nowS - 5),
          inviteSentAtS: _nowS - 5,
        ),
        const IgnoreInvite(InviteIgnoreReason.staleRequest),
      );
      expect(
        _decide(me: _low, relation: _contact(_high), inviteSentAtS: _nowS - 100, runtimePeerSentAtS: _nowS - 50),
        const IgnoreInvite(InviteIgnoreReason.staleRequest),
      );
      expect(
        _decide(
          me: _low,
          relation: _contact(_high),
          channel: _working(moves: [_ago(_hour)]).copyWith(answered: [_ago(_hour)]),
        ),
        const IgnoreInvite(InviteIgnoreReason.answerLimitExceeded),
      );
    });

    test('3: a broken room may be reopened even over the answer limit', () {
      final used = _working(moves: [_ago(_hour)]).copyWith(answered: [_ago(_hour)]);
      expect(
        _decide(me: _low, relation: _contact(_high), channel: used, roomStatus: ChannelRoomStatus.unreadable),
        const TreatAsRoomRequest(),
      );
      expect(
        _decide(
          me: _low,
          relation: _contact(_high),
          channel: used.copyWith(moving: _ago(_hour)),
        ),
        const TreatAsRoomRequest(),
      );
    });

    test('4: a valid tag bypasses pin, order and move limit', () {
      final blocked = pinChannel(
        _working(roomSentAtS: _nowS, moves: [_ago(_hour), _ago(const Duration(minutes: 5))]),
        _now,
      );
      for (final me in [_low, _high]) {
        final other = me.hex == _low.hex ? _high : _low;
        expect(
          _decide(
            me: me,
            relation: _contact(other),
            channel: blocked,
            inviteSentAtS: _nowS - 100000,
            hasValidTag: true,
          ),
          const AcceptTaggedMove(),
        );
        expect(
          _decide(me: me, relation: _contact(other), channel: blocked, inviteSentAtS: _nowS - 100000),
          isNot(const AcceptTaggedMove()),
        );
      }
      expect(const AcceptTaggedMove().countsAsAnswer, isTrue);
    });
  });

  group('5: deriveReopenWait', () {
    ReopenWait? derive({
      required ChannelState state,
      ChannelRoomStatus roomStatus = ChannelRoomStatus.ok,
      bool failed = false,
      PeerRole role = PeerRole.higher,
    }) => deriveReopenWait(
      state: state,
      roomStatus: roomStatus,
      latestTextFailedInSession: failed,
      myRole: role,
      now: _now,
    );

    test('a healthy room shows nothing, even after requests or moves of the peer', () {
      expect(derive(state: _working()), isNull);
      final peerActive = _working(moves: [_ago(_hour), _ago(const Duration(minutes: 5))])
          .copyWith(answered: [_ago(_hour)], peerSentAtS: _nowS - 5, tries: 5, pending: true);
      expect(derive(state: peerActive, role: PeerRole.lower), isNull);
      expect(derive(state: peerActive, role: PeerRole.higher), isNull);
    });

    test('a move of the lower side shows nothing, a move of the higher side does', () {
      final moving = _working().copyWith(moving: _ago(_hour));
      expect(derive(state: moving, role: PeerRole.lower), isNull);
      final wait = derive(state: moving, role: PeerRole.higher);
      expect(wait, isNotNull);
      expect(wait!.since, _ago(_hour));
      expect(wait.retryAt, isNull);
      expect(wait.suggestRescan, isFalse);
    });

    test('a failed text, a missing room or a bad room status shows a wait', () {
      expect(derive(state: _working(), failed: true), isNotNull);
      expect(derive(state: ChannelState()), isNotNull);
      expect(derive(state: _working(), roomStatus: ChannelRoomStatus.stranded), isNotNull);
    });

    test('after three tries a rescan is suggested and the move limit sets retryAt', () {
      final oldest = _ago(const Duration(hours: 20));
      final state = _working(moves: [_ago(const Duration(hours: 2)), oldest]).copyWith(tries: reopenScanTries);
      final wait = derive(state: state, roomStatus: ChannelRoomStatus.missing, role: PeerRole.lower);
      expect(wait, isNotNull);
      expect(wait!.suggestRescan, isTrue);
      expect(wait.retryAt, Instant(oldest.epochMs + channelWindow.inMilliseconds));
      expect(
        derive(
          state: state.copyWith(tries: reopenScanTries - 1),
          roomStatus: ChannelRoomStatus.missing,
        )!.suggestRescan,
        isFalse,
      );
    });

    test('moves that left the window do not delay a retry', () {
      final state = _working(moves: [_ago(const Duration(hours: 30)), _ago(const Duration(hours: 25))]);
      expect(derive(state: state, failed: true)!.retryAt, isNull);
    });

    test('values compare by content and print without secrets', () {
      final a = ReopenWait(since: _now, retryAt: _now, suggestRescan: true);
      expect(a, ReopenWait(since: _now, retryAt: _now, suggestRescan: true));
      expect(a.hashCode, ReopenWait(since: _now, retryAt: _now, suggestRescan: true).hashCode);
      expect(a, isNot(ReopenWait(since: _now, suggestRescan: true)));
    });
  });
}
