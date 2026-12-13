# 단계별 엔지니어링 백로그

이 문서는 다음 단계에서 해야 할 구조 작업을 **착수 조건(Gate)** 별로 모은다. 사용자가 매번 따로 지시하지 않아도, 새 단계나 기능을 설계·착수하는 사람과 AI 에이전트가 이 문서를 점검해 지금 시점에 맞는 항목을 계획에 넣는 것이 목적이다.

구조의 정본은 [architecture-dart.md](architecture-dart.md), 결정의 이유는 [adr/](adr/README.md)에 있다. 개별 작업의 진행 상태는 작업 관리 도구에 두고, 이 문서에는 항목의 존재·Gate·완료 여부만 둔다.

## 에이전트 자동 점검 프로토콜 (Agent Auto-Check Protocol)

새 기능이나 단계를 설계하거나 착수하기 **전에** 다음을 한다.

1. 이 문서(`docs/roadmap-backlog.md`)를 끝까지 읽는다.
2. 지금 하려는 일이 아래 Gate 가운데 어느 착수 조건에 해당하는지 판단한다. 여러 개에 해당하면 모두 본다.
3. 해당 Gate에서 상태가 `todo` 또는 `doing`인 항목 중 지금 작업과 범위가 겹치거나 지금 작업의 전제가 되는 항목을 찾는다.
4. 찾은 항목은 사용자가 따로 재촉하지 않아도 이번 구현 계획에 넣는다. 넣지 않기로 하면 그 이유를 계획에 한 줄 적는다.
5. 항목을 끝내면 같은 변경에서 상태를 `done`으로 바꾸고, 근거(관련 파일 또는 시험)를 `완료 근거` 칸에 적는다. 일부만 끝냈으면 `doing`으로 두고 남은 범위를 적는다.
6. 작업 중 새 구조 과제를 발견하면 맞는 Gate에 `todo`로 추가한다. 어느 Gate에도 맞지 않으면 가장 가까운 Gate에 두고 착수 조건을 적는다.
7. 항목이 구조 결정을 바꾸면 [adr/](adr/README.md)에 새 ADR을 쓴다.

## 현재 기준

- 코드 기준은 통합된 v9 코어다. 지금은 `RealCore`(`packages/ilchon_core/lib/src/application/core/real_core.dart`)가 v1 출시 기능 전체를 맡고, 화면은 `IlchonCore` 계약만 본다.
- 앞선 기반 작업의 `UnitOfWork`·`TypedStore`, 실패 파이프라인(`application/failures/`), 코덱(`application/codecs/`), 유스케이스(`application/usecases/`), `PushPort`·`UnsupportedPushWeb`, 15개 도메인 구역이 v9 코드베이스에 통합되었다. 남은 작업은 점진 추출 및 후속 하드닝 항목이다.
- 1차 출시(v1 웹앱) 범위에는 별도 푸시 알림 서버 제작이 포함되지 않는다. Gate C의 푸시 항목은 1차 출시 이후(Post-v1) 작업이다.

상태 값: `todo`(착수 전) · `doing`(일부 완료) · `done`(완료) · `dropped`(하지 않기로 함, 이유 필수).

## Gate A: 코어 유스케이스 추출·추가 시

착수 조건: `RealCore`에서 절차를 떼어 `packages/ilchon_core/lib/src/application/usecases/`로 옮기거나, 새 유스케이스를 만들거나, 저장·전송 절차를 더할 때.

원칙: 지금은 `RealCore`가 v1 출시 기능을 맡는다. 남은 6개 유스케이스(`IdentityUseCase`, `ConnectUseCase`, `ChannelUseCase`, `TradeRoomUseCase`, `RecoveryUseCase`, `ProtectionUseCase`)와 `SignerPort`는 v9 E2E(`bash tool/remote/e2e_flutter.sh`)를 깨지 않게 한 번에 하나씩 점진적으로 추출한다. 옮길 때마다 `IlchonCore` 계약과 E2E가 그대로 통과해야 한다.

| ID | 항목 | 상태 | 관련 ADR | 완료 근거 |
|---|---|---|---|---|
| A-1 | 남은 6개 유스케이스 점진 추출: `IdentityUseCase`, `ConnectUseCase`, `ChannelUseCase`(`CoreChannels`에서), `TradeRoomUseCase`(`CoreTrades`에서), `RecoveryUseCase`(`CoreRecovery`에서), `ProtectionUseCase`. 각 유스케이스는 [architecture-dart.md](architecture-dart.md) 2절의 분할을 따르고 God-class를 만들지 않는다. `OfferBoardUseCase`·`FetchRatesUseCase`·`ResolveLightningInvoiceUseCase` 기반 구현은 통합되었으며 `CoreOffers`·`_DeployShell`·`RealCore`와 점진 합친다 | doing | [0001](adr/0001-pure-core-and-ast-boundaries.md) | `OfferBoardUseCase`·`FetchRatesUseCase`·`ResolveLightningInvoiceUseCase`·`InboxDispatcher` 반영, 남은 범위: 6개 유스케이스 추출 및 `RealCore` 교체 |
| A-2 | 원자적 쓰기 경계: "읽기 → 계산 → 모으기 → 커밋 → 보내기" 순서와 커밋 실패 시 보내기 없음. `CoreState.commit`(`StorageBatch` 스테이징)과 `UnitOfWork`·`TypedStore`가 함께 동작하며, 다른 페이지 충돌은 `wtokenKey` 비교로 막는다 | doing | [0004](adr/0004-typed-store-damage-policy-and-unit-of-work.md) | `application/core/state.dart`, `storage/unit_of_work.dart`, `storage/typed_store.dart`, `test/storage/unit_of_work_test.dart`. 남은 범위: 추출될 유스케이스별 시험 |
| A-3 | 보내는 쪽 Outbox와 재시도: `MessagingNetwork`의 `OutboxKey`·`SendReceipt`·`sendUpdates`·`recall`·`dropResend`·`pendingOutbox`를 쓰는 전송 처리. 자동 재시도는 `Clock.after`로 예약하고 코어에 타이머를 두지 않는다 | doing | [0003](adr/0003-failure-algebra-and-localization.md), [0006](adr/0006-reactive-domain-events-over-at-least-once-inbox.md) | `RealCore`·`CoreTrades`·`OutboundGate`(`application/outbound/mint.dart`)가 처리, `apps/ilchon_web/test/deploy_composition_test.dart`. 남은 범위: 유스케이스 추출 뒤 전송 코디네이터로 정리, `RetryPolicy` 연결 |
| A-4 | `SignerPort` 추출: 지금은 조립 지점이 `SignerWeb`(`apps/ilchon_web/lib/adapters/signer_web.dart`)을 구체 타입으로 `WebDeployNetwork`에 넘긴다. 서명을 쓰는 유스케이스를 추출할 때 코어에 `SignerPort`를 두고 `SignerWeb`이 구현하게 한다 | todo | [0002](adr/0002-sans-io-ports-and-web-adapters.md) | |

## Gate B: Flutter 화면·라우팅 변경 시

착수 조건: `packages/ilchon_features`에 화면을 더하거나, 내비게이션·생명주기 동작을 바꿀 때.

| ID | 항목 | 상태 | 관련 ADR | 완료 근거 |
|---|---|---|---|---|
| B-1 | v1 화면과 ViewModel: 9개 영역(`app`, `board`, `connect`, `contacts`, `lock`, `room`, `settings`, `setup`, `shell`). `IlchonCore`의 `ViewStream` 구독으로 갱신하고 저장소를 직접 읽지 않는다 | done | [0005](adr/0005-design-tokens-and-app-shell-encapsulation.md), [0006](adr/0006-reactive-domain-events-over-at-least-once-inbox.md) | `packages/ilchon_features/lib/*`, `test/board/board_widget_test.dart`, `test/room/room_widget_test.dart`, `test/settings/settings_widget_test.dart`, `test/connect/connect_contacts_test.dart`, `test/widgets/shell_widget_test.dart` |
| B-2 | 딥 링크와 내비게이션 상태 복원: 선언형 `Navigator(pages: ...)` 상태를 URL·브라우저 기록과 연결. `arch:nav-*` 규칙 유지 | doing | [0005](adr/0005-design-tokens-and-app-shell-encapsulation.md) | `lib/navigation/`(`NavController`, `IlchonRouterDelegate`, `nav_reducer.dart`, `route_table.dart`), `apps/ilchon_web/lib/adapters/history_web.dart`, `test/navigation/nav_reducer_test.dart`, `test/navigation/route_table_test.dart`. 남은 범위: 새로고침 뒤 복원 범위 확정 |
| B-3 | 잠금·가림·백그라운드 타이머의 플랫폼 바인딩: 다시 잠그는 시간(`RelockDelay`)과 페이지 숨김·복귀를 실제 플랫폼 이벤트와 연결 | doing | [0005](adr/0005-design-tokens-and-app-shell-encapsulation.md) | `application/lock/lock_session.dart`, `apps/ilchon_web/lib/adapters/page_web.dart`, `packages/ilchon_core/test/lock/lock_session_test.dart`, `packages/ilchon_features/test/lock/unlock_view_model_test.dart`. 남은 범위: 터치 기기 흐림 덮개 |
| B-4 | 골든·위젯 회귀 시험과 접근성 자동 검증: 주요 화면의 골든, `Semantics` 라벨, 텍스트 확대에서 잘림 없음 | todo | [0005](adr/0005-design-tokens-and-app-shell-encapsulation.md) | |

## Gate C: 실제 네트워크·1차 출시 이후 별도 푸시 서버 연동 시

착수 조건: `MessagingNetwork` 구현을 바꾸거나, 1차 출시(v1 웹앱) 이후 별도 푸시 알림 서버·네이티브 푸시 어댑터 작업을 시작할 때.

**1차 출시(v1 웹앱) 범위에는 별도 푸시 알림 서버 제작이 포함되지 않으며**, `UnsupportedPushWeb` 폴백을 유지한 채 **1차 출시 이후(Post-v1)** 별도 영지식 Blind Wake-up 서버와 네이티브 어댑터를 추가한다.

| ID | 항목 | 상태 | 관련 ADR | 완료 근거 |
|---|---|---|---|---|
| C-0 | `PushPort` 경계와 웹 폴백: 코어의 `PushPort`·`UnsupportedPushPort`와 `apps/ilchon_web/lib/adapters/push_web_noop.dart`의 `UnsupportedPushWeb`을 통합해 `composition_root.dart`·`app_composition.dart`에 연결했다. 1차 출시 웹앱은 이 폴백으로 동작한다 | done | [0007](adr/0007-blind-push-server-and-web-fallback.md) | `application/ports/push_port.dart`, `apps/ilchon_web/lib/adapters/push_web_noop.dart`, `test/application/push_port_test.dart`, `apps/ilchon_web/test/push_web_noop_test.dart` |
| C-1 | `MessagingNetwork` 실제 어댑터: Marmot(MLS)·MDK·Nostr 중계 서버 통합. `sendUpdates` 처리와 재연결·`retryParked` 복구. 포트 이름에 전송 용어를 들이지 않는다 | done | [0002](adr/0002-sans-io-ports-and-web-adapters.md), [0006](adr/0006-reactive-domain-events-over-at-least-once-inbox.md) | `packages/ilchon_marmot_host/lib/src/marmot_network.dart`(`MarmotNetwork`), `packages/ilchon_mdk_web/`(`WebRelayPool`, `WebHostLifecycle`), `apps/ilchon_web/lib/adapters/deploy_network_web.dart`, `apps/ilchon_web/test/test_realtime/deploy_network_test.dart` |
| C-2 | (Post-v1) 별도 영지식 Blind Wake-up 푸시 서버 제작과 프로토콜 사양: 등록·깨우기·회수 요청 형식, `topicHash` 도출·회전, 남용 제한. 요청에 `topicHash`·`PushToken` 외의 필드가 없음을 확인하는 누출 시험 | todo | [0007](adr/0007-blind-push-server-and-web-fallback.md) | |
| C-3 | (Post-v1) `PushPort` 토큰 등록·회수 유스케이스: 잠금 해제·일촌 삭제·초기화 시 회수, 실패해도 다른 기능을 막지 않는 실패 격리, 방해 금지(quiet hours) | todo | [0007](adr/0007-blind-push-server-and-web-fallback.md) | |
| C-4 | (Post-v1) 네이티브 푸시 어댑터: `APNs`·`FCM`·`UnifiedPush`를 `apps/*`에 추가하고 `PushSupport.requiresInstall` 안내 화면 연결. 코어 무수정 확인 | todo | [0007](adr/0007-blind-push-server-and-web-fallback.md) | |
| C-5 | (Post-v1) 푸시 서버 연동 시 `README.md` 프라이버시 표와 [security.md](security.md) 비보장 목록에 푸시 서버가 관찰할 수 있는 것(토큰, 시각, IP) 추가 | todo | [0007](adr/0007-blind-push-server-and-web-fallback.md) | |

## Gate D: 프로덕션 릴리스·운영 하드닝 전

착수 조건: 공개 배포 후보를 만들거나, 운영 중 문제 진단 흐름을 설계할 때.

| ID | 항목 | 상태 | 관련 ADR | 완료 근거 |
|---|---|---|---|---|
| D-1 | 도메인 텔레메트리·지원 로그: `support_log` 구역이 통합되었으므로 실패 코드와 주요 사건을 지원 로그(`SupportLogBuffer`)에 남기고 `scrubSupportText`를 거치게 연결한다. 키·금액·주소·복구 단어가 남지 않음을 누출 시험으로 확인 | todo | [0003](adr/0003-failure-algebra-and-localization.md), [0006](adr/0006-reactive-domain-events-over-at-least-once-inbox.md) | `domain/support_log/`, `test/support_log/support_log_test.dart` 존재; `RealCore`/UI 로그 자동 기록 연결 남음 |
| D-2 | Wasm/JS 번들 크기 예산: `flutter build web` 결과 크기를 CI에서 재고 예산을 넘으면 실패 | todo | [0005](adr/0005-design-tokens-and-app-shell-encapsulation.md) | |
| D-3 | CI 상시 검사 확인: `tool/check_arch.dart`(`no_compile` 12종 포함), `tool/check_port_words.dart`, Chrome(dart2js·dart2wasm) 시험이 모든 풀 리퀘스트에서 필수 검사로 도는지 확인하고 빠진 것을 채운다 | doing | [0001](adr/0001-pure-core-and-ast-boundaries.md) | `no_compile/` 12종 통합 완료. 남은 범위: 모든 풀 리퀘스트 필수 검사 목록 최종 확인 |
| D-4 | 실패 파이프라인 통합: 기반 구현의 `AppFailureCode`·`policyFor`·`failureCodeFrom*`과 지금 화면의 `IlchonFailure` → 화면별 Problem enum 변환을 하나로 맞춘다. 실패 키 정본은 `spec/i18n/failure_keys.tsv`다 | todo | [0003](adr/0003-failure-algebra-and-localization.md) | |
