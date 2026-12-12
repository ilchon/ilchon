# 0004. 손상 정책을 품은 `TypedStore`와 `UnitOfWork` 원자 쓰기

## 상태

채택. v9 코어의 `StoredKey`·`DamagePolicy`·`CoreState.commit`과 `TypedStore`·`UnitOfWork`가 함께 통합되었다.

## 맥락

브라우저 저장소는 다른 탭, 지운 사이트 데이터, 이전 버전 앱 때문에 값이 비거나 손상될 수 있다. 손상된 값을 만날 때마다 호출자가 제각각 판단하면 어떤 화면은 오류를 내고 어떤 화면은 조용히 기본값을 쓴다. 특히 조건 노출과 관련된 값이 손상되면 "더 많이 보내는 쪽"으로 잘못 읽힐 위험이 있다.

또 거래 완료 기록과 내 조건의 차감, 수신 메시지 처리와 "이미 받음" 표시처럼 함께 바뀌어야 하는 값이 따로 쓰이면, 중간에 탭이 닫혔을 때 반쯤 쓰인 상태가 남는다. 프로젝트 불변식은 "저장이 보내기보다 먼저, 실패하면 아무것도 바뀌지 않음"이다.

## 결정

- 저장 키의 모양과 손상 정책은 `packages/ilchon_core/lib/src/application/storage/stored_key.dart`의 `StoredKey`에 데이터로 둔다. 각 키는 `DamagePolicy`(`bootError`, `recoverFromRelay`, `safeSide`, `defaultValue`) 하나를 갖는다. 예: `inboxSeen('in:seen', DamagePolicy.defaultValue)`, `outboxPending('ob:pending:<roomId>', DamagePolicy.safeSide)`.
- `TypedStore`(`typed_store.dart`)는 `SecureKv` 위에서 도메인 값(`ContactOffer`, 공지 번호 등)을 읽고 쓴다. 읽다가 손상을 만나면 호출자가 아니라 `TypedStore`가 키의 `DamagePolicy`대로 처리하고, `onDamaged`로 알린다. 손상 정책은 [0003](0003-failure-algebra-and-localization.md)의 `failureCodeFromDamage`로 화면 실패와 이어진다.
- 쓰기는 `SecureKv.write(List<KvOp> ops, {expect})` 한 번의 일괄(batch) 호출이 원자 단위다. `expect`는 `wtokenKey`(`'mdk/wtoken'`)에 저장된 쓰기 토큰과 같은 트랜잭션에서 바이트 단위로 비교된다. 다르면 다른 탭이 먼저 바꾼 것이므로 아무것도 쓰지 않고 `StorageFailure.reloadRequired`로 실패하며 다시 시도하지 않는다.
- 지금은 `application/core/state.dart`의 `CoreState.commit`이 한 동작이나 한 수신 메시지가 바꾸는 모든 키를 모아 단 한 번의 `SecureKv.write(ops)`로 쓰고, 성공한 뒤에만 화면에 보이는 상태를 바꾼다. `RealCore`에서 유스케이스를 추출할 때는 같은 경계를 `UnitOfWork`로 일반화한다. 유스케이스는 `SecureKv`를 여러 번 부르지 않는다.
- 수신 처리에서는 메시지 id를 `in:seen`에 기록하는 일을 같은 커밋에 넣는다(지금은 `RealCore`의 수신 처리, 추출 뒤에는 `UnitOfWork`). 그래서 at-least-once로 같은 메시지가 다시 와도 이미 커밋된 id는 건너뛴다([0006](0006-reactive-domain-events-over-at-least-once-inbox.md)).

## 대안 및 근거

| 대안 | 고르지 않은 이유 |
|---|---|
| 호출자가 `SecureKv`를 직접 읽고 손상을 판단 | 정책이 흩어지고, 조건 관련 값이 위험한 쪽으로 읽힐 수 있다 |
| 손상되면 항상 앱 전체 오류 | 기본값으로 충분한 값(`in:seen` 등)까지 앱을 멈추게 한다 |
| 키마다 따로 쓰고 실패 시 보상 쓰기 | 보상 쓰기 자체가 실패할 수 있고, 다른 탭과 겹치면 순서가 꼬인다 |
| 저장소 수준 트랜잭션 API를 새로 만든다 | `SecureKv.write`가 이미 여러 `KvOp`를 원자적으로 받는다. `CoreState.commit`과 `UnitOfWork`는 그 위에서 모으기만 한다 |

## 결과/트레이드오프

- 반쯤 쓰인 상태가 남지 않고, 저장 실패 시 차감도 기록도 보내기도 없다.
- 한 동작의 모든 쓰기를 한 번에 모아야 하므로 유스케이스는 "읽기 → 계산 → 모으기 → 커밋 → 보내기" 순서를 지켜야 한다.
- 일괄 쓰기 크기가 커지면 브라우저 저장 한도(`StorageFailure.quota`)에 먼저 닿을 수 있다.
- 저장 키의 모양이나 뜻을 바꾸면 업데이트 뒤에도 기존 일촌이 유지되는지 확인해야 한다(🟡 구역 규칙).

## 검증 방법

- `packages/ilchon_core/test/storage/`의 `stored_key_test.dart`, `records_test.dart`: 키 모양과 손상 정책.
- `packages/ilchon_core/test/storage/`의 `format_*_test.dart`, `release_format_test.dart`: 출시된 저장 형식이 업데이트 뒤에도 그대로 읽히는지.
- `packages/ilchon_core/test/security/schema_migration_test.dart`: 저장 형식과 쓰기 토큰 충돌 동작.
- `packages/ilchon_testkit`의 `SecureKv` 적합성 시험: 구현체가 일괄 쓰기와 `reloadRequired`를 같은 약속으로 지키는지.
- `packages/ilchon_core/test/storage/unit_of_work_test.dart`: 한 커밋이 한 번의 `write`인지, 실패 시 아무 키도 바뀌지 않는지, `in:seen`이 같은 커밋에 들어가는지.

```sh
pnpm check:dart
```
