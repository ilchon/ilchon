import 'dart:typed_data';

import '../../domain/shared/ids.dart' show PeerId, RoomId;
import '../../domain/shared/instant.dart';
import '../outbound/mint.dart' show PublicationAuthorization, RoomAuthorization;
import 'profile_vault.dart';

export '../../domain/shared/ids.dart' show PeerId, RoomId;

/// 받은 방 초대의 식별자.
extension type const InviteId(String value) {}

/// 공개한 키 패키지의 식별자.
extension type const InviteRef(String value) {}

/// 방을 열거나 읽을 때 사용하는 태그.
extension type const RoomTag(String value) {}

/// 맡긴 발송의 영수증 식별자.
extension type const SendReceipt(String value) {}

/// 코어가 발송 항목마다 하나씩 배정하는 키.
extension type const OutboxKey(String value) {
  /// 일촌을 삭제한 뒤에도 허용되는 등록 메시지의 키인지 판별한다.
  bool get isHello => value.startsWith('hello:');
}

/// 상대에게 보낼 페이로드 바이트.
extension type const PeerPayload(Uint8List bytes) {}

/// 방 작업에 필요한 표식.
final class RoomOpTicket {
  RoomOpTicket._();
}

/// 내 초대 참조를 게시하는 데 필요한 표식.
final class PeerPayloadToken {
  PeerPayloadToken._();
}

/// Internal bridge: only outbound can construct the validated authorization.
RoomOpTicket mintRoomOpTicketForOutbound(RoomAuthorization authorization) => RoomOpTicket._();

/// Internal bridge: only outbound can construct the validated authorization.
PeerPayloadToken mintPeerPayloadTokenForOutbound(PublicationAuthorization authorization) => PeerPayloadToken._();

/// Internal bridge for the package's testing entry point.
RoomOpTicket issueTestRoomOpTicket() => RoomOpTicket._();

/// Internal bridge for the package's testing entry point.
PeerPayloadToken issueTestPeerPayloadToken() => PeerPayloadToken._();

/// 메시지 네트워크 작업이 실패한 이유.
enum NetFailure {
  /// 네트워크에 연결할 수 없다.
  offline,

  /// 다른 곳에서 프로필을 열고 있다.
  profileOpenElsewhere,

  /// 환경이 프로필 잠금을 지원하지 않는다.
  lockUnsupported,

  /// 저장 공간이 가득 찼다.
  storageFull,

  /// 저장소를 사용할 수 없다.
  storageUnavailable,

  /// 저장 형식을 읽을 수 없다.
  storageFormat,

  /// 저장 데이터가 손상되었다.
  storageCorrupt,

  /// 사용 중인 버전이 맞지 않는다.
  versionMismatch,

  /// 방을 찾을 수 없다.
  roomMissing,

  /// 방을 읽을 수 없다.
  roomUnreadable,

  /// 방이 다른 작업을 처리 중이다.
  roomBusy,

  /// 상대 초대 참조를 찾을 수 없다.
  peerInviteRefNotFound,

  /// 상대 초대 참조가 유효하지 않다.
  peerInviteRefInvalid,

  /// 초대가 전달되지 않았다.
  inviteNotDelivered,

  /// 초대가 만료되었다.
  inviteExpired,

  /// 계속하려면 페이지를 다시 불러와야 한다.
  reloadRequired;

  /// Profile recovery screen used when opening the session during unlock.
  VaultFailure get vaultFailureOnOpen => switch (this) {
    NetFailure.storageFormat || NetFailure.versionMismatch => VaultFailure.storageFormat,
    NetFailure.storageCorrupt => VaultFailure.storageDamaged,
    NetFailure.storageFull => VaultFailure.storageQuota,
    _ => VaultFailure.storageUnavailable,
  };
}

/// 방의 상태.
enum RoomHealth {
  /// 정상 상태.
  ok,

  /// 전송 진행 중.
  sending,

  /// 전송이 정체됨.
  stuck,

  /// 발행 응답이 정체됐지만 기존 방에서 재시도할 수 있음.
  publicationStuck,

  /// 방을 찾을 수 없음.
  missing,

  /// 방을 읽을 수 없음.
  unreadable,

  /// 방이 제거됨.
  removed,
}

/// 개별 발송의 진행 상태.
enum SendState {
  /// 발행됨.
  published,

  /// 발행에 실패함.
  failed,

  /// 발행이 정체됨.
  stuck,

  /// 코어의 재전송이 필요함.
  resendNeeded,
}

/// 열린 네트워크 연결 수의 스냅샷.
final class NetworkStatus {
  /// 전체 상태와 방별 연결 수의 스냅샷을 만든다.
  NetworkStatus({required this.myOpen, required Map<RoomId, int> roomOpen}) : roomOpen = Map.unmodifiable(roomOpen);

  /// 내 열린 연결 수.
  final int myOpen;

  /// 방별 열린 연결 수.
  final Map<RoomId, int> roomOpen;

  @override
  bool operator ==(Object other) =>
      other is NetworkStatus &&
      myOpen == other.myOpen &&
      roomOpen.length == other.roomOpen.length &&
      roomOpen.entries.every((entry) => other.roomOpen[entry.key] == entry.value);

  @override
  int get hashCode => Object.hash(
    myOpen,
    Object.hashAllUnordered(roomOpen.entries.map((entry) => Object.hash(entry.key, entry.value))),
  );
}

/// 받은 방 초대.
final class RoomInvite {
  /// 초대 식별자, 발신자, 받은 시각을 기록한다.
  const RoomInvite({required this.id, required this.inviter, required this.receivedAt});

  /// 초대 식별자.
  final InviteId id;

  /// 초대를 보낸 상대.
  final PeerId inviter;

  /// 초대를 받은 시각.
  final Instant receivedAt;

  @override
  bool operator ==(Object other) =>
      other is RoomInvite && id == other.id && inviter == other.inviter && receivedAt == other.receivedAt;

  @override
  int get hashCode => Object.hash(id, inviter, receivedAt);
}

/// 네트워크가 알고 있는 방.
final class RoomEntry {
  /// 방 식별자와 상대를 기록한다.
  const RoomEntry({required this.id, required this.peer});

  /// 방 식별자.
  final RoomId id;

  /// 상대 식별자. 방을 읽지 못했으면 null이다.
  final PeerId? peer;

  @override
  bool operator ==(Object other) => other is RoomEntry && id == other.id && peer == other.peer;

  @override
  int get hashCode => Object.hash(id, peer);
}

/// 맡긴 발송의 상태 변경.
final class SendUpdate {
  /// 발송 영수증과 새 상태를 기록한다.
  const SendUpdate({required this.r, required this.s, this.key});

  /// 발송 영수증.
  final SendReceipt r;

  /// 새 발송 상태.
  final SendState s;

  /// 발송을 맡길 때 사용한 키. 재시작 후 완료되거나 갈래가 무효화된 발송을 식별한다.
  final OutboxKey? key;

  @override
  bool operator ==(Object other) => other is SendUpdate && r == other.r && s == other.s && key == other.key;

  @override
  int get hashCode => Object.hash(r, s, key);
}
