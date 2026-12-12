# 도메인 용어집 (Dart/Flutter)

ilchon의 업무 용어, Dart 식별자, 화면 문구를 한곳에서 맞춘다. 계층 구조와 보호 구역은 [architecture-dart.md](architecture-dart.md), 실패와 안내 문구는 [failure-catalog.md](failure-catalog.md)를 따른다. 새 이름을 만들 때는 이 표의 말을 쓴다.

표의 도메인·실패 식별자는 `packages/ilchon_core/lib/ilchon_core.dart`에서 공개한다. 화면 지원 언어는 한국어·영어·일본어(`app_ko.arb`, `app_en.arb`, `app_ja.arb`), 거래 통화는 KRW·USD다. `Currency.jpy`는 확장 자리만 두고 오퍼 입력에서는 받지 않는다.

> **통합 상태:** 아래 이름 중 다음은 기반 작업의 도메인 모델에 있고 통합 코어로 옮기는 중이다. 지금 통합 코어에서는 같은 뜻을 `RealCore`와 `IlchonCore`의 View 타입이 맡는다. 새 코드는 이 표의 말을 쓰되, 아직 없는 이름을 통합 코어에서 참조하지 않는다.
> `ActiveContact`, `DeletedPeer`, `Stranger`, `PeerRelation`, `PeerRole`, `selfScan`, `ConnectPhase`, `ConnectScanned`, `ConnectAlreadyLinked`, `ConnectFailureReason`, `ChannelState`, `ChannelBoundBy`, `canMoveChannel`, `ReopenWait`, `deriveReopenWait`, `MyOffer`, `AudienceState`, `OfferAudienceEntry`, `CounterpartyCompatibility`, `isMatched`, `isExcluded`, `planOfferDelivery`, `SendWithdrawNotice`, `TradeStep`, `TradeStepProgress`, `TradeCardStatus`, `canAnswerRoomRequest`, `MarkDoneOutcome`, `DeductionResult`, `DoneRoomEntry`, `ScamCheckRoomEntry`, `requireSelfCheck`, `AppSettings`, `LnurlPayTerms`, `RelayWarning`, `RelayListError`, `cleanRelayList`, `validateChosenRelayUrl`, `SupportLogBuffer`, `AllowedSupportEvent`, `scrubSupportText`.

## 1. 업무 용어 ↔ Dart 식별자 ↔ 화면 문구

| 업무 용어 | 뜻 | Dart 식별자 | 화면 문구 (한 / 영, 일본어 표기는 해당 행에 병기) |
|---|---|---|---|
| 일촌 | 직접 만나 서로 QR을 찍은 상대 | `PeerId`, `PeerRelation`, `ActiveContact`, `DeletedPeer`, `Stranger` | 일촌 / contact(s) |
| 역할 | 두 공개키의 크기로 정해지는 방 만들기 순서 | `PeerRole.lower`·`PeerRole.higher` | 화면에 없음 |
| 일촌 추가 | 직접 만나 서로의 QR을 찍어 일촌이 되는 일 | `ConnectPayload`, `ConnectPhase` | 일촌 추가 / Add contact / つながりを追加 |
| 거래방 | 한 일촌과의 대화·거래 공간 | `RoomId`, `ChannelState`, `ChannelBoundBy`, `ReopenWait` | 대화방 / chat |
| 조건(오퍼) | 사거나 파는 금액·통화·수수료·결제 수단 | `MyOffer`, `ContactOffer`(`NoOffer`·`ShownOffer`·`GoneOffer`) | 조건 / offer |
| 올리기·내리기 | 내 조건을 알리거나 거둠 | `OfferNotice` | 올리기·내리기 / Post·Withdraw |
| 대상 | 내 조건을 받을 일촌 | `OfferAudienceEntry`, `AudienceState` | 화면에 없음 |
| 맞는 일촌 | 방향·통화·결제 수단이 서로 맞는 상대 | `CounterpartyCompatibility`, `OfferNotice.matchesCounterparty` | 맞는 일촌 / matches |
| 사기 주의 자가 확인 | 돈을 보내기 전에 스스로 확인한 내용의 로컬 기록 | `ScamCheckRoomEntry` | 자가 확인 / self-check |
| 거래 단계 | 거래방에서 지금 할 일의 안내 | `TradeStep`, `TradeStepProgress` | 거래 단계 / trade steps |
| 청구서(인보이스) | 라이트닝 결제 요청 | `Invoice`, `PaymentRequest`, `LnurlPayTerms` | 청구서 / Lightning invoice |
| 온체인 주소 | 비트코인 메인넷 주소로 받는 요청 | `OnchainRequest` | 온체인 주소 / on-chain address |
| 거래 완료·차감 | 한 금액을 끝냈다고 표시하고 내 조건에서 뺌 | `DoneRoomEntry`, `MarkDoneOutcome`, `DeductionResult` | 완료로 표시 / Mark done |
| 잠금 | 이 기기의 키를 보호 | `PinProblem`, `RelockState` | 잠금·패스키·PIN / lock, passkey, PIN |
| 12단어 | 키를 복구하는 단어 | `Mnemonic` | 12단어 / 12 words |
| 중계 서버 | 암호화된 메시지를 전달하는 Nostr 서버 | `NetworkStatus`, `cleanRelayList`, `validateChosenRelayUrl`, `RelayWarning`, `RelayListError`, `AppSettings` | 중계 서버 / relay |
| 지원 기록 | 문제를 알릴 때 복사하는 기록 | `SupportLogBuffer`, `AllowedSupportEvent`, `scrubSupportText` | 지원 로그 / support log |

그 밖의 말은 삽니다·팝니다(Buying·Selling), 구매자·판매자(buyer·seller), 조건 목록(Offers), 시세(market price), 수수료(시세 대비 %, fee), 지갑(wallet), 계좌이체(bank transfer)다.

## 2. 아키텍처의 말 가두기 규칙

### 구역 의존

`domain/` 아래 구역은 `tool/arch_rules.dart`의 `zoneMap`에 적힌 구역만, `<구역>/<구역>.dart`를 통해서만 본다. `shared`와 `wire`는 모두가 쓴다.

| 구역 | 볼 수 있는 구역 |
|---|---|
| `relationship`, `payments`, `identity`, `protection`, `preferences`, `support_log`, `offer`, `rates` | 없음 |
| `channel` | `relationship` |
| `matching` | `relationship`, `channel` |
| `trade` | `relationship`, `channel`, `matching` |
| `recovery` | `relationship`, `channel` |
| `lnaddress` | `payments` |

`domain`은 `application`을 가져오지 않는다. `application`은 구역의 입구 파일만 가져온다.

### 포트의 말

`application/ports`의 공개 이름에는 전송·암호 용어를 쓰지 않는다. `tool/check_port_words.dart`가 `epoch`, `mls`, `marmot`, `mdk`, `commit`, `welcome`, `keypackage`, `fanout`, `relay`를 막는다. `relay`는 `NetworkStatus`의 멤버에만 허용한다. 포트에서는 "방", "초대", "보냄"처럼 업무의 말을 쓴다.

### 식별자와 주석

- `tool/arch_rules.dart`의 금지 목록에 있는 말(맞음 확인·조건 공개를 뜻하는 옛 이름, 화면을 떠날 때의 처리기 이름, 클립보드 읽기)은 식별자에 쓸 수 없다. 정확한 목록은 그 파일을 본다.
- 주석에는 내부 추적 번호를 쓰지 않는다. 그 자리에서 읽히는 이유나 공개 이슈 번호(`#N`)를 쓴다.
- `domain`과 `application`은 시계·난수·타이머를 직접 부르지 않는다. 시간은 `Clock` 포트나 `Instant` 인자로 받는다.

## 3. 상태와 불변식

### 일촌 추가

- 단계(`ConnectPhase`): `ConnectIdle` → `ConnectShowing` 또는 `ConnectScanned` → `ConnectLinking` → `ConnectDone` | `ConnectFailed` | `ConnectAlreadyLinked`.
- QR의 코드는 한 번만 쓴다. 화면에 30초 보이고 120초까지 받아들인다.
- 실패(`ConnectFailureReason`)는 `expired`(만료), `invalid`(일촌 QR 아님), `selfScan`(내 QR), `timeout`(시간 초과), `network`(네트워크)로 나눈다.

### 거래방(통로)

- 두 공개키 가운데 낮은 쪽(L)이 방을 만들고, 높은 쪽(H)은 요청한다.
- 한 방은 한 상대만 섬긴다.
- 방을 잃거나 읽을 수 없으면 뒤에서 새 방을 연다. 일촌을 새로 만들지 않는다.
- 옮기기는 상대 하나에 24시간 동안 내 이동은 최대 2번(`canMoveChannel`), 상대 요청 응답은 내 이동과 합쳐 최대 2번(`canAnswerRoomRequest`)이다.
- 화면에 보이는 "다시 연결하는 중"(`deriveReopenWait`)은 내 사실로만 만든다.
- **구별할 수 없는 두 세계:** 상대가 나를 지운 경우와 지우지 않은 경우에 내 화면에 보이는 것은 같아야 한다. 다시 열림 안내 줄을 만들지 않는다.

### 조건과 대상

- 내 조건은 많아야 하나다(`MyOffer`).
- 조건 내용은 활성 일촌에게만 보낸다. 일촌이 아닌 사람(`stranger`), 뺀 일촌(`isExcluded`), 지운 일촌(`deleted`)에게는 어떤 조건 정보도 보내지 않는다(`planOfferDelivery`).
- 대상 상태(`AudienceState`)는 `pending`(전달 대기)·`active`(조건 노출 중)·`withdrawn`(거둠 전달됨)·`excluded`(제외됨)다. 이미 노출된 조건을 내리거나 상대를 제외할 때만 거둠 알림(`SendWithdrawNotice`)을 1회 보낸다.
- 지운 일촌과 모르는 사람의 메시지에는 반응하지 않는다.

### 거래

- 거래 카드는 `MyOffer`를 기준으로 계산하며, 현재 거래에서 구매자가 보낸 유효 카드 중 마지막 1개만 활성(`TradeCardStatus.active`)이 된다. 판매자 결제 버튼(`canPay`)은 현재 매칭이 성립(`isMatched`)하고 메인넷·미만료 조건을 충족할 때만 열린다.
- **저장이 보내기보다 먼저:** 완료 기록과 내 조건의 차감은 한 번의 원자 저장으로 쓰고, 그 저장이 끝난 뒤에만 상대에게 보낸다. 저장에 실패하면 기록도 차감도 없다.
- 자가 확인 답(`ScamCheckRoomEntry`)은 내 기록에만 남고 보내지 않는다. `requireSelfCheck` 정책 플래그로 결제 버튼 차단 여부를 제어한다.

### 다시 잠금

- 단계: `starting` → `setup` | `locked` | `ready` | `error`.
- 화면이 가려지면 내용을 덮고 잠금 시간을 잰다. 시간은 1·5·15·30분(기본 5분)이다.
- 포커스를 잃었을 때의 흐림 덮개는 터치 기기에서만 쓴다.
- PIN은 시도 횟수를 먼저 저장한 뒤에 키를 만든다. 틀린 횟수가 늘면 기다리는 시간이 길어진다.
