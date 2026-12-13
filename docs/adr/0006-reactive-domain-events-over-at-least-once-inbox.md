# 0006. at-least-once 수신함 위의 반응형 도메인 이벤트

## 상태

채택. v9에서는 `RealCore`가 `attachInbox`의 소비자로서 아래 순서(중복 확인 → 한 번에 커밋 → 그 뒤 ack)를 이미 지키고, 화면은 `IlchonCore`의 `ViewStream`을 구독한다. 기반 작업의 `InboxDispatcher`와 `CoreEvent`는 유스케이스 추출([roadmap-backlog.md](../roadmap-backlog.md) Gate A)과 함께 이 자리를 넘겨받는다.

## 맥락

`MessagingNetwork.attachInbox(Future<void> Function(InboundMessage) consumer)`는 메시지를 적어도 한 번(at-least-once) 전달하고, 소비자의 `Future`가 성공적으로 끝나야 수신 확인(ack)으로 본다. 그래서 같은 메시지가 다시 올 수 있고, 처리 중 실패하면 다시 온다.

화면이 저장소를 주기적으로 다시 읽거나 수신 콜백에서 직접 ViewModel을 고치면, 저장에 실패한 변경이 화면에 먼저 보이거나 같은 메시지가 두 번 반영된다. 또 다른 탭이 저장소를 바꿔 `StorageFailure.reloadRequired`가 난 뒤에도 처리를 계속하면 그 탭의 변경을 덮어쓴다.

## 결정

- 코어의 수신 처리 하나가 `attachInbox`의 유일한 소비자다. 지금은 `RealCore`(`application/core/real_core.dart`의 수신 처리)이고, 추출 뒤에는 `InboxDispatcher`(`application/usecases/inbox_dispatcher.dart`)다. 전송 쪽 구현은 `ilchon_marmot_host`의 `MarmotNetwork.attachInbox`다. 메시지 하나마다:
  1. `in:seen`을 확인해 이미 커밋된 id면 아무것도 바꾸지 않고 성공으로 끝낸다(중복 ack).
  2. 도메인 규칙으로 새 상태를 계산하고, 바뀐 키와 `in:seen` 기록을 한 커밋(`CoreState.commit`, 추출 뒤에는 `UnitOfWork`)에 모아 한 번에 쓴다.
  3. 커밋이 끝난 뒤에만 화면 상태(`CoreView`, 추출 뒤에는 `CoreEvent`)를 내보내고 소비자 `Future`를 완료해 ack한다.
- UI는 `IlchonCore`의 `ViewStream`(`contacts`, `myOffer`, `contactOffers`, `tradeView` 등)을 구독한다. 각 화면의 ViewModel은 커밋된 스냅숏만 받아 자기 상태를 갱신한다. 위젯은 저장소를 직접 읽지 않는다.
- 커밋이 `StorageFailure.reloadRequired`로 실패하면:
  - 커밋하지 않고 ack하지 않는다. 메시지는 수신함에 남아 새로고침 뒤 다시 온다.
  - 그 뒤 들어오는 메시지도 처리하지 않는다.
  - UI는 새로고침을 요구한다(`IlchonShell`의 잠금 덮개, 실패 코드 `storageReloadRequired`).
- 그 밖의 저장 실패도 ack하지 않는다. 재시도 여부는 [0003](0003-failure-algebra-and-localization.md)의 `policyFor`를 따른다.

## 대안 및 근거

| 대안 | 고르지 않은 이유 |
|---|---|
| UI가 타이머로 저장소를 다시 읽음 | 지연과 불필요한 읽기가 생기고, 코어에 타이머가 필요해진다 |
| 수신 콜백에서 ViewModel을 직접 고침 | 저장 전 상태가 화면에 보이고, 실패하면 화면과 저장이 어긋난다 |
| 메시지를 받자마자 ack하고 나중에 처리 | 처리 전에 탭이 닫히면 메시지를 잃는다 |
| exactly-once 전송을 기대 | 중계 서버 전송에서 보장할 수 없다. 대신 `in:seen`으로 멱등하게 만든다 |
| `reloadRequired` 뒤에도 계속 처리 | 다른 탭의 최신 상태를 덮어쓴다 |

## 결과/트레이드오프

- 화면은 항상 커밋된 상태만 보여 준다. 같은 메시지가 몇 번 와도 결과는 한 번이다.
- 메시지 처리가 커밋 단위로 직렬화되어, 수신이 몰리면 한 메시지씩 저장 왕복을 기다린다.
- `in:seen`은 `DamagePolicy.defaultValue`라 손상되면 빈 집합으로 읽힌다. 이때는 이미 처리한 메시지가 한 번 더 처리될 수 있으므로 각 도메인 상태 전이도 스스로 멱등해야 한다(`ContactOffer.apply`의 공지 번호 비교 등).
- 화면 상태의 종류가 늘면 각 ViewModel이 필요한 `ViewStream`만 구독해야 한다.

## 검증 방법

- `packages/ilchon_core/test/core/real_core_test.dart`: 재전달·중복·순서 바뀐 메시지가 화면에 한 번만 반영되는지, 수신 쓰기가 실패하면 다시 와도 보이는 효과가 겹치지 않는지.
- `packages/ilchon_core/test/usecases/inbox_dispatcher_test.dart`: 같은 메시지 두 번 → 커밋 한 번, 이벤트 한 번. 커밋 실패 → ack 없음, 이벤트 없음. `reloadRequired` → 뒤 메시지 처리 중단.
- `packages/ilchon_marmot_host/test/`의 시험(`inbox_failures_test.dart` 등): 수신 실패와 중복 처리.
- `packages/ilchon_testkit`의 가짜 `MessagingNetwork`로 재전달을 흉내 낸다.

```sh
pnpm check:dart
pnpm check:flutter
```
