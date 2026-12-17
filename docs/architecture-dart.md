# Dart/Flutter 아키텍처

ilchon의 현재 개발 대상은 Dart/Flutter 워크스페이스(`packages/ilchon_*`, `apps/ilchon_web`, `tool/`, `core_js/`)다. TypeScript 웹앱(`src/`)은 더 이상 고치지 않으며 동작 명세를 확인하는 참고용으로만 남긴다. 그 구조는 [architecture.md](architecture.md)에 있다.

이 문서는 계층 구조, 수정 보호 구역, 도메인 변경 리포트, 빌드 타임 검증을 정한다. 사람이든 코딩 에이전트든 변경 전에 이 문서의 보호 구역을 확인한다.

## 1. 계층 구조

헥사고날(포트와 어댑터)과 클린 아키텍처를 합친 구조다. 의존은 바깥에서 안쪽으로만 향한다.

```
composition_root            apps/ilchon_web/lib/composition_root.dart (runIlchon, runDeployIlchon),
   │                        apps/ilchon_web/lib/app_composition.dart (composeIlchon, AppPorts)
   │  구체 어댑터와 RealCore를 조립하고 IlchonShell을 띄운다
   ▼
adapters / features         apps/ilchon_web/lib/adapters/**, packages/ilchon_marmot_host/**,
   │  포트를 구현하거나        packages/ilchon_mdk_web/**, packages/ilchon_features/**,
   │  IlchonCore를 호출한다    packages/ilchon_design/**, core_js/**
   ▼
application                 packages/ilchon_core/lib/src/application/
   ├─ facade/               화면이 보는 단일 계약 IlchonCore, ViewStream, View 타입, IlchonFailure, RelockDelay
   ├─ core/                 IlchonCore 구현 RealCore와 CoreState·CoreView,
   │                        영역별 협력자 CoreChannels·CoreOffers·CoreTrades·CoreRecovery
   ├─ lock/                 잠금 상태 기계 LockSession, LockState
   ├─ outbound/             보내기 전에 확인하는 OutboundGate
   ├─ ports/                바깥 세계와의 계약 (clock, entropy, http_port, identity_derivation,
   │                        messaging_network, private_record_store, profile_vault, push_port, secure_kv)
   ├─ storage/              저장 형식(format), 레코드 모양과 키(records, stored_key), lock_store,
   │                        도메인 값 저장 TypedStore, 일괄 원자 쓰기 UnitOfWork
   ├─ failures/             AppFailureCode, policyFor, failureCodeFrom* (실패 정책 파이프라인)
   ├─ usecases/             영역별 유스케이스, 수신함을 처리해 CoreEvent를 내는 InboxDispatcher
   └─ codecs/               Sans-I/O 코덱: 거래소 시세, LNURL-pay, 브라우저 입력 이벤트
   │
   ▼
domain                      packages/ilchon_core/lib/src/domain/**
                            엔티티, 값 객체, 불변식. tool/arch_rules.dart의 zoneMap에 15개 구역
                            (relationship, channel, matching, trade, recovery, payments, lnaddress,
                            identity, protection, preferences, support_log, offer, rates, shared, wire)
```

`failures/`, `usecases/`, `codecs/`, `storage/typed_store.dart`, `storage/unit_of_work.dart`, `ports/push_port.dart`와 `channel`·`matching`·`trade`·`preferences`·`support_log` 구역의 구현이 이 코드베이스에 통합되어 있다. 현재 실제 v1 화면과 배포 흐름은 `core/`의 `RealCore`가 맡고, `RealCore`를 유스케이스별로 점진 전환하는 과정은 `docs/roadmap-backlog.md` Gate A를 따른다(2절).

패키지의 역할:

| 패키지 | 담는 것 | 의존할 수 있는 것 (`tool/arch_rules.dart`) |
|---|---|---|
| `packages/ilchon_core` | 도메인, `IlchonCore`·`RealCore`, 포트, 저장 형식. 공개 진입점은 `lib/ilchon_core.dart`, 시험용은 `lib/testing.dart` | `meta`, `collection`, `blockchain_utils`, `crypto`, `unorm_dart` (순수 Dart, `pure: true`) |
| `packages/ilchon_testkit` | 코어 시험에 쓰는 가짜 포트와 도우미 | `ilchon_core`, `meta` (순수 Dart) |
| `packages/ilchon_marmot_host` | `MessagingNetwork`를 구현하는 `MarmotNetwork`(`attachInbox`, `retryParked`), 호스트 신호 `RelaySignal`·`LifecycleSignal`, 상태 기계(`doc/statechart.md`) | `ilchon_core`, `meta`, `collection` |
| `packages/ilchon_mdk_web` | 브라우저에서 Marmot 호스트를 돌리는 부분: `WebRelayPool`, `WebHostLifecycle`, `WebStateCodec`·`WebHostDigest`, 중계 프로토콜 | `ilchon_marmot_host`, `web`, `web_socket_channel` |
| `packages/ilchon_design` | 디자인 토큰(`tokens.g.dart`), 테마, `IlchonApp`(`lib/src/pages/ilchon_app.dart`), 재사용 위젯 | `flutter`, `material_ui` |
| `packages/ilchon_features` | 화면과 ViewModel 9개 영역(`app`, `board`, `connect`, `contacts`, `lock`, `room`, `settings`, `setup`, `shell`), 내비게이션(`navigation/`의 `NavController`, `IlchonRouterDelegate`, `ScreenTable`), 앱 쉘 `IlchonShell`과 탭 `RootTabs`, ARB(`lib/l10n/app_ko.arb`, `app_en.arb`, `app_ja.arb`) | `ilchon_core`, `ilchon_design`, `flutter`, `flutter_localizations`, `provider`, `intl` |
| `apps/ilchon_web` | 웹 어댑터(`adapters/`), `core_js` 연결(`adapters/core_js/`), 조립(`composition_root.dart`, `app_composition.dart`), 개발용 데모(`demo/`), 설치·오류 화면(`install_gate.dart`, `run_with_crash_screen.dart`) | `ilchon_core`, `ilchon_features`, `ilchon_marmot_host`, `ilchon_mdk_web`, `flutter`, `http`, `web` (`ilchon_design` 직접 의존 금지) |

- `domain`은 아무것도 참조하지 않는다.
- `application`은 `domain`만 참조하고, 구역은 입구 파일(`<구역>/<구역>.dart`)로만 가져온다.
- `codecs`는 `domain`과 `application`의 추상을 참조할 수 있지만 I/O를 하지 않는다(3절). `usecases`는 `codecs`를 직접 참조하지 않는다.
- `adapters`와 `features`는 포트를 구현하거나 `IlchonCore`를 부른다. 도메인 규칙을 다시 구현하지 않는다.
- 화면은 `IlchonCore`의 `ViewStream`을 구독하고 `IlchonFailure`를 화면별 Problem enum(`BoardProblem`, `RoomProblem` 등)으로 바꿔 보여 준다.
- `apps/ilchon_web`은 `ilchon_design`을 직접 가져오지 않는다. 화면 구성은 `ilchon_features`가 맡는다([ADR 0005](adr/0005-design-tokens-and-app-shell-encapsulation.md)).
- 조립 지점만 구체 구현을 고르고 연결한다. `composition_root.dart`의 `_openWebPorts`가 웹 어댑터를 `AppPorts`로 묶고, `app_composition.dart`의 `composeIlchon`이 `DeployProfile`과 `WebDeployNetwork`로 `RealCore`를 만들어 `IlchonShell`에 넘긴다. 개발·시험 빌드는 `DemoPorts`(`DemoCore`)를 쓴다.
- `WebDeployNetwork.openForIdentity`는 프로필 잠금을 획득하고 저장소를 연 뒤 통신 방식을 고른다. 새 프로필은 출시 후보의 `BrowserSession`으로 MDK의 세션 처리와 재전송을 사용한다. `SessionMessaging`이 앱의 수신 확인 계약을 연결하고, 웹 어댑터가 중계 연결과 저장을 맡는다. 계정 키는 `core_js`에 두고 서명 결과만 전달한다.
- 중계가 받지 못한 이벤트와 다음 재시도 시각은 MDK에서 확인한다. 웹은 기존 타이머로 세션을 깨우고 연결이 복구되면 즉시 재개한다. 앱은 메시지별 전송 결과와 중단된 요청을 연결하고, 사용자가 재발송할 때 수신 대상이 여전히 유효한지 확인한다.
- 방에 참여한 직후의 첫 기록 조회는 MDK가 기한과 결과를 관리한다. 웹은 중계마다 받은 페이지를 처리하고 저장한 뒤에만 완료를 알린다. 한 중계의 응답으로 다른 중계까지 완료 처리하지 않는다. 첫 조회가 만료돼도 중계별로 남은 구간은 이후에 다시 요청한다.
- 이전 `MarmotNetwork`의 저장 상태가 남은 프로필은 해당 방식을 유지한다. 직접 연결을 지원하지 않는 이전 모듈에서도 기존 방식을 쓸 수 있다. `mdk/session/` 자료가 있는데 모듈이 이를 지원하지 않거나 두 형식이 섞여 있으면 열기를 중단한다. 다른 방식으로 재시도하거나 저장 자료를 초기화하지 않는다. [출시 후보 모듈 확인 방법](../apps/ilchon_web/README.md#배포용-웹-빌드)
- `ilchon_core`의 공개 진입점은 `lib/ilchon_core.dart`와 `lib/testing.dart`(`coreEntryPoints`) 둘이다.

패키지 단위 의존 규칙은 `tool/arch_rules.dart`에 데이터로 있고 `tool/check_arch.dart`가 강제한다. `ilchon_core`는 순수 Dart 패키지라서 `dart:io`, `dart:html`, `dart:js_interop`, `package:http`, Flutter를 가져올 수 없다.

코덱을 별도 `infrastructure/` 계층이 아니라 `application/codecs/`에 두는 이유:

- `tool/arch_rules.dart`의 `coreLayers = {'domain', 'application'}`에 따라 `ilchon_core/lib/src/` 바로 아래에는 이 두 폴더만 올 수 있다. 다른 폴더나 파일은 `check_arch.dart`가 `layout` 위반으로 막는다.
- `application/` 아래에 두면 `domain`이 코덱을 가져오는 일(안쪽이 바깥을 참조하는 일)이 새 규칙 없이 곧바로 `check_arch.dart`의 기존 `domain → application` 금지에 걸린다.

새 계층이나 패키지를 만들 때는 이 문서와 `tool/arch_rules.dart`의 규칙을 함께 갱신한다.

### 런타임 구성

| 구성 | 위치 | 하는 일 | 상태 | ADR |
|---|---|---|---|---|
| `RealCore` | `ilchon_core` `application/core/real_core.dart` | `IlchonCore`의 구현. 잠금 해제, 연결, 방, 조건, 거래, 복구를 맡고 `ViewStream`으로 화면 상태를 낸다 | 동작 중 | [0001](adr/0001-pure-core-and-ast-boundaries.md) |
| `CoreState.commit` | `application/core/state.dart` | 한 동작이 바꾸는 키를 모아 한 번의 `SecureKv.write(ops)`로 쓴다 | 동작 중 | [0004](adr/0004-typed-store-damage-policy-and-unit-of-work.md) |
| `wtokenKey` | `application/ports/secure_kv.dart` (`'mdk/wtoken'`) | 쓰기 토큰을 두는 키. `SecureKv.write(ops, expect:)`가 같은 트랜잭션에서 이 키의 바이트를 비교하고, 다른 페이지가 먼저 바꿨으면 아무것도 쓰지 않고 `StorageFailure.reloadRequired`로 실패한다 | 동작 중 | [0004](adr/0004-typed-store-damage-policy-and-unit-of-work.md) |
| `StoredKey.inboxSeen` (`in:seen`) | `application/storage/stored_key.dart` | 이미 처리한 수신 메시지 id. at-least-once 재전달을 걸러 낸다 | 동작 중 | [0004](adr/0004-typed-store-damage-policy-and-unit-of-work.md), [0006](adr/0006-reactive-domain-events-over-at-least-once-inbox.md) |
| `MarmotNetwork` | `ilchon_marmot_host` `lib/src/marmot_network.dart` | `MessagingNetwork` 구현. `attachInbox`로 메시지를 적어도 한 번 넘기고, 소비자가 끝난 뒤에만 수신을 확인한다 | 동작 중 | [0002](adr/0002-sans-io-ports-and-web-adapters.md), [0006](adr/0006-reactive-domain-events-over-at-least-once-inbox.md) |
| `LockSession` / `RelockDelay` | `application/lock/lock_session.dart`, `facade/ilchon_core.dart`, `apps/ilchon_web/lib/adapters/page_web.dart` | 잠금 상태와 다시 잠그는 시간. 페이지 숨김·복귀 신호는 웹 어댑터가 넘긴다 | 동작 중 | [0005](adr/0005-design-tokens-and-app-shell-encapsulation.md) |
| `IlchonShell` / `RootTabs` | `ilchon_features` `lib/shell/`, `lib/app/root_tabs.dart` | 최상위 쉘(시작 실패·오프라인·설치·충돌 화면 포함)과 게시판·일촌·설정 탭 | 동작 중 | [0005](adr/0005-design-tokens-and-app-shell-encapsulation.md) |
| `UnitOfWork` / `TypedStore` | `application/storage/unit_of_work.dart`, `typed_store.dart` | `CoreState.commit`과 유스케이스가 같은 원자적 쓰기를 쓰게 한다 | 구현됨 | [0004](adr/0004-typed-store-damage-policy-and-unit-of-work.md) |
| `InboxDispatcher` / `CoreEvent` | `application/usecases/inbox_dispatcher.dart`, `events.dart` | 유스케이스로 나눈 뒤 `attachInbox`의 유일한 소비자가 된다. 지금은 `RealCore`가 직접 받는다 | 기반 구현됨 (유스케이스 전환 대기) | [0006](adr/0006-reactive-domain-events-over-at-least-once-inbox.md) |
| `PushPort` / `UnsupportedPushPort` / `UnsupportedPushWeb` | `application/ports/push_port.dart`, `apps/ilchon_web/lib/adapters/push_web_noop.dart` | 푸시 지원 여부(`PushSupport`)와 토큰 등록·회수 계약. 1차 출시 웹앱은 미지원 폴백으로 동작한다 | 동작 중 | [0007](adr/0007-blind-push-server-and-web-fallback.md) |

## 2. 엔티티와 유스케이스

| | 엔티티 (Enterprise Business Rules) | 유스케이스 (Application Business Rules) |
|---|---|---|
| 위치 | `domain/**` | `application/usecases/**` (지금은 `application/core/**`) |
| 담는 것 | 항상 참이어야 하는 규칙과 불변식. 예: 오퍼 금액 범위, 매칭 라벨이 같아지는 조건, 보호 수준 판단 | 한 사용자 동작의 순서. 예: 저장 → 전송 → 재시도, 여러 포트 호출의 조합 |
| 시간·I/O | 모른다. 필요한 값은 인자로 받는다 | 포트(`Clock`, `MessagingNetwork`, `SecureKv` …)로 얻는다 |
| 검증 | `spec/vectors/**` 벡터로 Dart VM·JS·Wasm에서 같은 결과를 확인한다 | 포트를 가짜로 바꾼 시나리오 시험, `tool/e2e_web/`의 브라우저 E2E |

판단 기준: 앱이 아니라 사람이 손으로 거래해도 지켜야 하는 규칙이면 엔티티다. "이 순서로, 이 포트를 써서"가 붙으면 유스케이스다.

### RealCore와 점진적 유스케이스 추출

지금은 `RealCore`가 v1 출시 기능 전체를 맡는다. `RealCore`는 `CoreState`(저장·커밋)와 영역별 협력자(`CoreChannels`, `CoreOffers`, `CoreTrades`, `CoreRecovery`)로 이미 나뉘어 있고, 화면은 `IlchonCore` 계약만 본다. 그래서 내부를 바꿔도 화면과 E2E는 그대로다.

TypeScript판의 `src/engine/index.ts`처럼 한 클래스가 모든 절차를 끌어안는 상태로 굳히지 않는다. 남은 여섯 유스케이스(`IdentityUseCase`, `ConnectUseCase`, `ChannelUseCase`, `TradeRoomUseCase`, `RecoveryUseCase`, `ProtectionUseCase`)와 `SignerPort`는 Gate A에서 v9 E2E(`bash tool/remote/e2e_flutter.sh`)를 깨지 않게 하나씩 점진적으로 추출한다. 한 번에 하나를 옮기고, 옮긴 뒤에도 `IlchonCore` 계약과 E2E가 그대로 통과해야 다음으로 넘어간다([roadmap-backlog.md](roadmap-backlog.md) Gate A).

| 유스케이스 | 상태 | 맡는 절차 | 지금 맡는 곳 | 주로 쓰는 도메인 |
|---|---|---|---|---|
| `IdentityUseCase` | 추출 예정 | 앱 키 생성·잠금 해제, 12단어 백업 확인 | `RealCore`, `LockSession` | `identity` |
| `ConnectUseCase` | 추출 예정 | 상호 QR 스캔, 일회용 코드 검증, 연결 증명 교환 | `RealCore` | `relationship`, `identity` |
| `ChannelUseCase` | 추출 예정 | 일촌별 방 유지, 끊긴 방 다시 열기, 메시지 송수신 순서 | `CoreChannels` | `relationship`, `channel`, `wire` |
| `OfferBoardUseCase` | 기반 구현됨 (`CoreOffers`와 점진 합병) | 받은 오퍼 공지 저장, 일촌 오퍼 목록 정렬·필터, 공지 번호 할당 | `CoreOffers` | `offer`, `wire` |
| `FetchRatesUseCase` | 기반 구현됨 (`_DeployShell`과 점진 합병) | 시세 조회, 소스별 대체 요청, 신선한 가격 제공 | `app_composition.dart`의 `_DeployShell` (`ReferenceRates`) | `rates` |
| `ResolveLightningInvoiceUseCase` | 기반 구현됨 (`RealCore`와 점진 합병) | Lightning 주소 확인, 인보이스 요청과 검증 | `RealCore` | `lnaddress`, `payments` |
| `TradeRoomUseCase` | 추출 예정 | 거래 방의 대화, 금액 표시, 완료 처리 | `CoreTrades` | `trade`, `offer`, `payments` |
| `RecoveryUseCase` | 추출 예정 | 12단어로 복구, 일촌 관계 복원 | `CoreRecovery` | `recovery`, `identity` |
| `ProtectionUseCase` | 추출 예정 | 보호 수준 점검과 안내 | `RealCore` | `protection` |

`OfferBoardUseCase`는 저장을 `application/storage/typed_store.dart`의 `TypedStore`에 맡긴다. `TypedStore`는 `SecureKv` 위에서 `ContactOffer`와 공지 번호를 도메인 값으로 읽고 쓰며, 손상된 값은 `StoredKey`의 `DamagePolicy`(`bootError`, `recoverFromRelay`, `safeSide`, `defaultValue`)대로 처리한다. 오퍼 상태 전이와 공지 해석은 `domain/offer/`에 있다.

## 3. Sans-I/O 코덱 (`application/codecs/`)

거래소 시세 응답, LNURL·Lightning 주소 응답, 웹 DOM에서 오는 값처럼 바깥 형식은 자주 바뀌고 지저분하다. 이 형식을 도메인에 직접 넣으면 도메인이 특정 서비스의 JSON 모양에 묶인다.

`application/codecs/`는 이런 형식을 도메인 값으로 바꾸는 코덱만 둔다. 코덱은 I/O를 하지 않는다. 바이트나 문자열을 받아 도메인 값이나 오류를 돌려주고, 요청을 만들 때도 보낼 내용만 만든다. 실제 HTTP·저장·DOM 접근은 어댑터가 포트를 통해 한다.

| 도메인 (규칙) | 코덱 (바깥 형식) |
|---|---|
| `domain/rates/`: 새로고침 간격, 소스 순서, 가격 유효 시간 | `codecs/rates_codec.dart`: 거래소별 고정 URL과 응답 JSON 해석, `ExchangeRateBook`, `ExchangeRateSession` |
| `domain/lnaddress/`: 주소 해석, 공개 호스트 판정, LNURL 금액·인보이스 검증 | `codecs/lnurl_codec.dart`: LNURL-pay 요청 해석(콜백 URL·경계값·메타데이터 크기 검사)과 판정 단계 |
| `domain/payments/`: `AmountInputMode`, 금액 정리 | `codecs/web_input_mode.dart`: 브라우저 `inputType`·`data`·`isComposing`을 `AmountInputMode`로 바꾼다 |

유스케이스는 구체 코덱을 모른다. 의존 역전으로 유스케이스가 필요한 추상을 정의하고 코덱이 그것을 구현한다.

- `FetchRatesUseCase`는 `RateSession`만 안다. 거래소 URL과 JSON 모양은 `ExchangeRateSession`이 맡는다. 유스케이스는 `HttpPort`와 `Clock`으로 요청을 보내고 시간을 읽는다.
- `ResolveLightningInvoiceUseCase`는 함수 타입 `LnurlJudge`만 받는다. LNURL 코덱의 판정 단계가 이 자리에 들어간다.
- 구체 코덱은 조립 지점에서 유스케이스에 주입한다.

이렇게 나누면:

- 도메인은 외부 서비스의 형식 변화와 무관하게 유지된다.
- 코덱이 순수 함수라서 같은 입력에 Dart VM·dart2js·dart2wasm이 같은 출력을 내는지 벡터로 확인할 수 있다.
- 서비스를 바꿀 때는 코덱과 어댑터만 교체하고, 유스케이스는 가짜 세션·가짜 판정으로 따로 시험한다.

## 4. 수정 보호 구역

| 구역 | 경로 | 규칙 |
|---|---|---|
| 🔴 핵심 도메인·포트 | `packages/ilchon_core/lib/src/domain/**`, `packages/ilchon_core/lib/src/application/ports/**`, `packages/ilchon_core/lib/src/application/facade/**`, `packages/ilchon_core/lib/src/application/storage/**`, `spec/vectors/**`, `tool/arch_rules.dart`, `tool/check_arch.dart`, `tool/check_port_words.dart` | 어댑터·UI 작업 중에 고치지 않는다. 꼭 고쳐야 하면 5절의 도메인 변경 리포트를 쓰고, 규칙의 뜻이 바뀌면 먼저 승인을 받는다. 저장 키 모양·뜻을 바꾸면 업데이트 후에도 기존 일촌이 유지되는지 확인한다 |
| 🟡 애플리케이션 | `packages/ilchon_core/lib/src/application/core/**`, `lock/**`, `outbound/**`, `usecases/**`, `codecs/**`, `failures/**` | 도메인 규칙과 포트 계약을 지킨다. God-class 금지. `usecases`에서 `codecs` 직접 참조 금지. `RealCore`에서 유스케이스를 떼어 낼 때는 E2E를 함께 통과시킨다 |
| 🟡 전송 호스트 | `packages/ilchon_marmot_host/**`, `packages/ilchon_mdk_web/**` | `MessagingNetwork` 계약(적어도 한 번 전달, 커밋 뒤 수신 확인)을 지킨다. 바꾸면 해당 원격 통합 시험을 확인한다 |
| 🟢 어댑터·UI | `apps/ilchon_web/lib/**`, `packages/ilchon_design/**`, `packages/ilchon_features/**`, `core_js/**` | 포트 계약 안에서 자유롭게 바꿀 수 있다. 컴파일과 `tool/check_arch.dart`가 자동으로 확인한다 |
| ⚪ 레거시 참고 | `src/**` | 고치지 않는다. 동작 명세 참고용이다 |

🔴 구역의 변경은 현재 5절의 리포트와 6절의 검사로 지킨다. CI·저장소 유지관리자는 필요하면 `.github/CODEOWNERS`와, 풀 리퀘스트의 `domain/`·`application/ports/` 변경을 요약하는 CI 스텝을 추가해 리뷰 알림을 자동화할 수 있다.

## 5. 도메인 변경 리포트

🔴 구역을 고치는 풀 리퀘스트(또는 에이전트의 응답)는 맨 위에 다음 네 항목을 쓴다.

1. **바뀐 비즈니스 규칙**: 무엇이 어떻게 달라졌는가.
2. **변경 이유**: 왜 지금 바꿔야 하는가. 공개 이슈가 있으면 번호를 적는다.
3. **영향 범위**: 개발자가 아닌 사람도 이해할 수 있는 말로, 사용자와 기존 일촌에게 무엇이 달라지는가.
4. **통과한 검증**: 실행한 벡터·아키텍처 검사와 결과.

```markdown
## 도메인 변경 리포트
- 바뀐 규칙: 오퍼 최소 금액을 1,000 sat에서 5,000 sat로 올린다.
- 이유: 너무 작은 거래가 수수료보다 작아진다 (#123).
- 영향: 5,000 sat 미만 오퍼는 새로 올릴 수 없다. 이미 올린 오퍼는 그대로 보인다.
- 검증: `pnpm check:dart` 통과, `spec/vectors/offer.json` 벡터 갱신 후 VM·JS·Wasm 일치.
```

규칙의 뜻이 바뀌는 변경(위 예처럼)은 리포트를 쓴 뒤 유지관리자의 승인을 먼저 받는다. 이름 바꾸기처럼 뜻이 그대로인 변경은 리포트만 쓴다.

## 6. 빌드 타임 검증

규칙은 문서보다 검사로 지킨다. 어기면 빌드나 검사가 실패한다.

| 검사 | 확인하는 것 |
|---|---|
| `tool/check_arch.dart` (`pnpm check:dart`에 포함) | 패키지 의존 규칙(`tool/arch_rules.dart`), 코어의 계층·구역 배치, 순수 패키지의 금지 라이브러리, 디자인 토큰 사용, 주석의 내부 추적 번호(`internal-id`), 금지된 이름(`banned-name`: unload 처리기, 클립보드 읽기 등), `no_compile/` 기대 오류 |
| `packages/ilchon_core/test/no_compile/*.dart` | 첫 줄 `// expect: <오류 코드>`에 적은 컴파일 오류가 실제로 나는지. 포트 계약과 값 타입·엔티티 생성자 우회 코드가 컴파일되지 않음을 고정한다. 12종(`room_op_ticket_ctor.dart`, `peer_payload_token_ctor.dart`, `money_from_raw_int.dart`, `instant_from_raw_int.dart`, `invoice_direct_ctor.dart`, `mnemonic_direct_ctor.dart`, `my_offer_direct_ctor.dart`, `peer_id_from_raw_string.dart`, `room_id_from_raw_string.dart`, `sats_direct_ctor.dart`, `sats_from_raw_int.dart`, `trade_done_raw_int_amount.dart`)이 있다 |
| `tool/check_port_words.dart` | `application/ports`의 공개 이름에 전송·암호 용어(`relay`, `mls`, `epoch` 등)가 새지 않는지 |
| `packages/ilchon_core/test/support/vector_runner.dart` | `spec/vectors/**`의 벡터를 Dart VM과 Chrome의 dart2js·dart2wasm에서 같은 결과로 재현하는지 |
| `tool/check_parity.dart` | `spec/scenarios`의 시나리오 ID마다 이름이 같은 Dart 시험이 있는지 |
| `tool/e2e_web/`, `bash tool/remote/e2e_flutter.sh` | 배포 빌드를 브라우저 두 개로 띄워 연결·조건·거래 흐름이 끝까지 되는지 |

### 실행

```sh
pnpm check:dart
pnpm check:flutter
bash tool/pinned.sh dart run tool/check_arch.dart
bash tool/pinned.sh dart run tool/check_port_words.dart
bash tool/pinned.sh dart run tool/check_parity.dart --zone all
```

`bash tool/pinned.sh dart|flutter`는 `.fvmrc`에 고정된 SDK를 쓴다. 시험 작업자는 최대 둘이다(`--concurrency=2`).

### 그 밖의 규약

- 공개 멤버에는 문서 주석을 단다(`public_member_api_docs`).
- 주석에는 그 자리에서 읽히는 이유나 공개 이슈 번호(`#N`)를 쓴다.
- 커밋 메시지는 [CONTRIBUTING.md](../CONTRIBUTING.md)를 따른다.

## 7. ADR과 단계별 백로그

- [`docs/adr/`](adr/README.md): 이 구조를 정한 결정과 그 이유(맥락, 대안, 트레이드오프, 검증 방법). 0001~0007이 순수 코어, 포트·어댑터, 실패 파이프라인, 저장·`UnitOfWork`, 디자인·쉘, 반응형 수신함, Blind Wake-up 푸시 서버와 웹 폴백을 다룬다. 구조 결정을 바꾸면 새 ADR을 쓴다.
- [`docs/roadmap-backlog.md`](roadmap-backlog.md): 다음 단계의 구조 작업을 착수 조건(Gate A~D)별로 모은 백로그.

**자동 점검 규칙:** 사람이든 코딩 에이전트든 새 기능이나 단계를 설계·착수하기 전에 `docs/roadmap-backlog.md`를 읽고, 지금 작업이 해당하는 Gate의 `todo`·`doing` 항목을 사용자 재촉 없이 구현 계획에 넣는다. 항목을 끝내면 같은 변경에서 상태를 `done`으로 바꾸고 근거를 적는다. 자세한 절차는 그 문서의 "에이전트 자동 점검 프로토콜"을 따른다.
