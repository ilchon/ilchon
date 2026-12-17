import '../../domain/shared/instant.dart';
import 'net_types.dart';
import 'result.dart';

/// 저장된 발행 확인을 다시 알리지 않는 전송기의 재시작 시점 기록.
abstract interface class PublishedOutbox {
  /// 이 프로필에서 중계 서버가 이미 수락한 발송 키.
  Set<OutboxKey> get publishedKeys;
}

// dart format off
/// 방, 초대, 송수신을 다루는 메시지 네트워크 경계.
abstract interface class MessagingNetwork {
  /// 프로필 잠금을 획득한 뒤 시작한다. 잠금이 없으면 즉시 거절한다.
  /// 지정한 일촌과 방에서 아직 발행을 시도하지 않은 hello 이외의 메시지를 먼저 회수한다.
  Future<Result<void, NetFailure>> start({required bool lockHeld, Set<PeerId> recallBeforePublish = const {}, Set<RoomId> recallRoomsBeforePublish = const {}});
  /// 최대 10초 동안 정리를 기다린다. 시간이 초과되면 다음 시작에 페이지를 다시 불러와야 한다.
  Future<void> stop();
  /// 현재 네트워크 상태.
  NetworkStatus get status;
  /// 열린 연결 수가 바뀔 때 새 상태를 알린다.
  Stream<NetworkStatus> get statusChanges;
  /// 방의 현재 상태를 반환한다.
  RoomHealth health(RoomId r);
  /// 상태가 바뀐 방을 알린다.
  Stream<RoomId> get healthChanges;
  /// 보류된 방의 화면을 열 때 한 번 재시도한다.
  Future<Result<void, NetFailure>> retryParked(RoomId r);

  /// 공개한 내 초대 참조. 없으면 null이다.
  InviteRef? get myInviteRef;
  /// 내 초대 참조가 바뀔 때 알린다.
  Stream<void> get myInviteRefChanges;
  /// 내 초대 참조가 게시되도록 한다.
  Future<void> ensureMyInviteRefPublished(PeerPayloadToken t);
  /// 주어진 시각 이후 다른 곳에서 내 신원을 사용했는지 확인한다.
  Future<bool> identityUsedElsewhere({required Instant since});

  /// 상대와 방을 연다. 지정된 초대 참조나 방 태그가 있으면 사용한다.
  Future<Result<RoomId, NetFailure>> openRoomWith(PeerId peer, RoomOpTicket t, {InviteRef? onlyRef, RoomTag? tag});
  /// 받은 방 초대를 전달한다.
  Stream<RoomInvite> get invites;
  /// 상태를 바꾸지 않고 초대 태그를 읽는다.
  Future<RoomTag?> peekInviteTag(InviteId id);
  /// 초대를 수락하고 방 식별자를 반환한다.
  Future<Result<RoomId, NetFailure>> accept(InviteId id, RoomOpTicket t);
  /// 초대를 무시한다.
  Future<void> ignore(InviteId id, RoomOpTicket t);

  /// 메시지를 저장하고 배달 책임을 인수한다. 같은 키에는 같은 영수증을 반환한다.
  Future<Result<SendReceipt, NetFailure>> send(RoomId room, PeerPayload content, OutboxKey key, {required int kind, required List<List<String>> tags, required int createdAtS});
  /// 이미 맡긴 키의 영수증을 읽는다. 새 발송은 만들지 않는다.
  Future<SendReceipt?> lookupReceipt(OutboxKey key);
  /// 맡은 메시지의 발행 상태 변경을 전달한다.
  Stream<SendUpdate> get sendUpdates;
  /// 코어가 재전송하지 않기로 한 요청을 정리한다.
  Future<void> dropResend(SendReceipt r);
  /// 아직 서버에 시도하지 않은 지정 항목을 버리고 그 키를 반환한다.
  /// [allNonHello]가 참이면 키 목록 대신 아직 시도하지 않은 hello 이외의 항목을 모두 회수한다.
  Future<Set<OutboxKey>> recall(RoomId room, Set<OutboxKey> keys, {bool allNonHello = false});
  /// 아직 발행되거나 실패하지 않은 키를 반환한다. 읽기 실패는 예외로 알린다.
  Future<Set<OutboxKey>> pendingOutbox(RoomId room);
  /// 메시지를 적어도 한 번 전달한다. 소비자의 성공적인 완료를 수신 확인으로 처리한다.
  void attachInbox(Future<void> Function(InboundMessage) consumer);

  /// 알려진 방 목록을 반환한다.
  Future<List<RoomEntry>> rooms();
  /// 지정한 방을 잊는다.
  Future<void> forget(RoomId r, RoomOpTicket t);
  /// 상대가 지정한 방에 참여했는지 확인한다.
  bool peerJoined(RoomId r);
}
// dart format on

/// 소비자에게 전달되는 수신 메시지.
final class InboundMessage {
  /// 수신한 메시지와 발신 정보를 기록한다.
  const InboundMessage({
    required this.room,
    required this.sender,
    required this.content,
    required this.claimedAtS,
    required this.messageId,
    required this.seq,
  });

  /// 메시지를 받은 방.
  final RoomId room;

  /// 메시지를 보낸 상대.
  final PeerId sender;

  /// 앱 메시지의 JSON 문자열.
  final String content;

  /// 발신자가 제공한 유닉스 초.
  final int claimedAtS;

  /// 중복 제거에 쓰는 메시지 식별자.
  final String messageId;

  /// 받은 메시지의 순번 태그. 처리 순서를 정하는 데 쓰지 않는다.
  final int seq;

  @override
  bool operator ==(Object other) =>
      other is InboundMessage &&
      room == other.room &&
      sender == other.sender &&
      content == other.content &&
      claimedAtS == other.claimedAtS &&
      messageId == other.messageId &&
      seq == other.seq;

  @override
  int get hashCode => Object.hash(room, sender, content, claimedAtS, messageId, seq);
}
