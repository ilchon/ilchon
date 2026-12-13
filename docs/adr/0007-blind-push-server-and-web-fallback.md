# 0007. 별도 Blind Wake-up 푸시 서버와 웹 폴백

## 상태

채택.

- **1차 출시(v1 웹앱) 범위에는 별도 푸시 알림 서버 제작이 포함되지 않으며**, `UnsupportedPushWeb` 폴백을 유지한 채 **1차 출시 이후(Post-v1)** 별도 영지식 Blind Wake-up 서버와 네이티브 어댑터를 추가한다. 1차 출시에는 네이티브 발송 코드도 만들지 않는다. 코어 `PushPort`와 웹의 미지원 구현(`UnsupportedPushPort` / `UnsupportedPushWeb`, `PushSupport.unsupported`)을 통합해 확장 경계를 고정했다.
- **1차 출시 이후(Post-v1)**([roadmap-backlog.md](../roadmap-backlog.md) Gate C): `UnsupportedPushWeb` 폴백을 유지한 채 별도 영지식 Blind Wake-up 서버와 네이티브 어댑터를 추가한다. 프로토콜 구현과 토큰 등록·회수 유스케이스도 이때 한다.

## 맥락

모바일·설치형 앱은 운영체제가 백그라운드에서 앱을 멈추므로, 일촌의 새 메시지가 와도 사용자가 앱을 열기 전까지 받을 수 없다. 운영체제의 푸시(`APNs`, `FCM`, `UnifiedPush`)로 앱을 깨우려면 누군가 푸시를 보내 줘야 한다. 중계 서버는 앱의 푸시 토큰을 모르고, 알게 해서도 안 된다.

한편 ilchon은 메시지 내용·거래 관계·조건을 다루는 서버를 두지 않는다. 푸시 서버가 생기더라도 이 약속이 깨지면 안 된다. 그리고 첫 출시인 Flutter 웹에서는 브라우저·OS마다 웹 푸시 지원이 다르고, 설치하지 않은 웹에서는 믿을 만한 백그라운드 깨우기가 어렵다.

## 결정

1. **1차 출시 이후 별도 푸시 알림 서버를 운영한다.** 지금(1차 출시 웹앱)은 푸시 알림 서버를 제작하지 않으며, 대상은 이후 추가될 모바일·설치형 클라이언트다. 이 서버의 유일한 일은 "깨우기"다. 메시지를 저장하거나 전달하지 않는다. 앱은 깨어난 뒤 기존 경로(`MessagingNetwork`)로 직접 메시지를 가져온다.
2. **영지식(Zero-Knowledge) Blind Wake-up 원칙.** 푸시 서버가 받는 것은 불투명(`opaque`) 값뿐이다.
   - 등록: 기기의 `PushToken`과, 깨울 대상을 가리키는 불투명 해시 `topicHash`.
   - 깨우기 요청: `topicHash`만.
   - 보내지 않는 것: 메시지 본문, 발신자 `PeerId`, 방 `RoomId`, 거래 금액·통화·결제 수단, 조건 상태, 앱 공개키. 서버가 두 `topicHash`가 같은 일촌 관계에 속하는지 추론할 수 없게 만든다.
   - 운영체제 푸시의 내용도 비어 있다. 알림 문구는 앱이 깨어나 로컬에서 복호화한 뒤 만든다.
3. **코어는 플랫폼 I/O와 SDK를 모른다.** `PushPort`(코어 `application/ports/`)는 지원 여부(`PushSupport`), 대상 구분(`PushPlatform`), 불투명 `PushToken`, 토큰 등록(`register`)·회수(`unregister`)·깨우기 스트림(`wakeups`) 계약만 선언하고 플랫폼 푸시 SDK·네트워크 구현·전송 어휘를 들이지 않는다([0002](0002-sans-io-ports-and-web-adapters.md)의 포트 어휘 규칙).
4. **웹은 미지원이 기본(graceful degradation).** `apps/ilchon_web`은 `UnsupportedPushWeb`(코어의 `UnsupportedPushPort` 계약)을 조립하고 `PushSupport.unsupported`를 보고한다. 앱은 푸시 없이도 모든 기능이 동작하고, 화면을 열면 수신함에서 밀린 메시지를 받는다. 푸시가 없다는 이유로 오류나 막힘을 보여 주지 않는다.
5. **설치 전환과 네이티브 확장.** 설치하면 깨우기를 받을 수 있는 환경(PWA 설치 전 등)은 `PushSupport.requiresInstall`로 알린다. iOS·Android·설치형 PWA 지원은 `apps/*`에 `APNs`·`FCM`·`UnifiedPush` 어댑터를 더하는 것으로 끝나고 코어는 고치지 않는다.

## 대안 및 근거

| 대안 | 고르지 않은 이유 |
|---|---|
| 푸시 없이 앱을 열 때만 받기 | 웹 첫 출시에는 이렇게 한다(위 4번). 모바일에서는 상대가 오래 기다리게 되어 거래가 성립하지 않는다 |
| 중계 서버(Nostr)가 푸시까지 보냄 | 중계 서버가 푸시 토큰과 방·발신 관계를 함께 알게 된다 |
| 푸시 서버가 메시지를 보관했다가 전달 | 서버가 내용·관계 메타데이터를 쥔다. "내용을 다루는 서버 없음" 약속과 충돌한다 |
| 푸시 내용에 발신자·요약 포함 | `APNs`·`FCM` 운영자와 푸시 서버가 거래 관계와 활동을 본다 |
| 웹에서도 Web Push를 기본으로 | 브라우저·OS별 지원이 고르지 않고, 설치하지 않은 웹에서는 약속하기 어렵다. 지원할 때도 같은 `PushPort` 뒤에 어댑터로 넣는다 |

## 결과/트레이드오프

- 서버가 하나 생긴다. 이 서버는 내용·관계를 모르지만, 기기의 푸시 토큰과 깨우기 시각, 요청 IP는 관찰할 수 있다. 이 한계는 푸시 서버를 실제로 연동하는 단계에서 `README.md`의 프라이버시 표와 [security.md](../security.md)의 비보장 목록에 적는다.
- `topicHash`의 회전·회수와 남용(깨우기 폭주) 제한, 방해 금지(quiet hours), 서버 장애 시 격리를 별도로 설계해야 한다(Gate C).
- 웹 사용자는 앱을 열어야 새 메시지를 받는다. 이는 화면 안내로 알린다.
- 코어는 `PushPort`를 알지만 웹에서는 언제나 미지원 구현만 쓰므로, 실제 등록 흐름은 네이티브 어댑터가 생길 때까지 시험 구현으로만 확인한다.

## 검증 방법

- `bash tool/pinned.sh dart run tool/check_port_words.dart`: `PushPort` 공개 이름에 전송·플랫폼 용어가 없는지.
- `bash tool/pinned.sh dart run tool/check_arch.dart`: 코어가 플랫폼 푸시 라이브러리를 가져오지 않는지.
- 코어 시험(`packages/ilchon_core/test/application/push_port_test.dart`) 및 웹 어댑터 시험(`apps/ilchon_web/test/push_web_noop_test.dart`): `UnsupportedPushPort`·`UnsupportedPushWeb`이 `PushSupport.unsupported`를 보고하고 등록 요청이 아무 값도 내보내지 않는지.
- 웹 시험(`pnpm check:flutter`): 조립 지점(`composeIlchon`)이 미지원 구현으로 조립되고 푸시 없이도 게시판이 뜨는지.
- Gate C에서: 푸시 서버로 나가는 요청 본문이 `topicHash`·`PushToken` 외의 필드를 갖지 않는지 확인하는 누출 시험.
