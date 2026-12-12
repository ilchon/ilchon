# 0003. 실패를 UI 언어로 바꾸는 단일 파이프라인

## 상태

채택. `application/failures/` 파이프라인은 코어에 통합되었고, 지금 v9 화면이 쓰는 `IlchonFailure` → 화면별 Problem enum 변환과 하나로 맞추는 일은 [roadmap-backlog.md](../roadmap-backlog.md) Gate D-4에 있다.

## 맥락

실패는 여러 곳에서 서로 다른 타입으로 생긴다: 네트워크(`NetFailure`), 저장(`StorageFailure`), 손상 정책(`DamagePolicy`), PIN·인보이스·LNURL·주소 검증. 화면마다 이 타입을 직접 문구로 바꾸면 같은 실패가 화면마다 다르게 안내되고, 자동 재시도 여부나 지원 로그 버튼 노출이 흩어진다. 또 한국어·영어 문구가 한쪽만 바뀌는 일이 생긴다.

## 결정

- 실패의 정본은 `packages/ilchon_core/lib/src/application/failures/`다.
  - `AppFailureCode`(`failure_code.dart`): 화면에 보일 수 있는 모든 실패의 단일 열거. 각 코드는 ARB 키(`arbKey`)를 갖는다.
  - `FailurePolicy`와 `policyFor`(`failure_policy.dart`): 분류(`FailureCategory`), 심각도, 복구 액션(`RecoveryAction`), 재시도 정책(`RetryPolicy`: `AutoBackoffRetry`, `WaitForReconnect`, `ManualRetryOnly`, `NoAutoRetry`), 지원 로그 노출.
  - `failureCodeFrom*`(`failure_mappers.dart`): `failureCodeFromNet`, `failureCodeFromStorage`, `failureCodeFromDamage`, `failureCodeFromPinProblem`, `failureCodeFromInvoiceIssue`, `failureCodeFromLnurl`, `failureCodeFromAddressProblem`.
- 화면 쪽 변환은 한 곳에 둔다. 지금 v9에서는 코어가 `IlchonFailure`(`application/facade/ilchon_core.dart`)를 내고, 각 화면이 이를 자기 Problem enum(`BoardProblem`, `RoomProblem` 등)으로 바꿔 문구를 고른다. 실패 키의 정본은 `spec/i18n/failure_keys.tsv`다. 파이프라인을 통합하면 `AppFailureCode`·`policyFor` 결과를 이 변환이 그대로 쓰게 한다.
- 문구는 `packages/ilchon_features/lib/l10n/app_ko.arb`, `app_en.arb`, `app_ja.arb`에 두고, 세 파일의 키가 같아야 한다. 표 형식의 정본 설명은 [failure-catalog.md](../failure-catalog.md)다.
- 자동 재시도는 결과가 같아도 안전한 일(재연결, 방 다시 열기)에만 쓰고, 대화 전송·인보이스 조회·잠금 동작은 사람이 누를 때만 다시 한다.
- 로그에는 실패 코드만 남기고 사용자가 넣은 값이나 금액은 넣지 않는다.

## 대안 및 근거

| 대안 | 고르지 않은 이유 |
|---|---|
| 화면마다 `switch`로 문구 생성 | 같은 실패의 안내가 갈라지고, 재시도·지원 로그 규칙이 화면 코드에 흩어진다 |
| 예외 메시지 문자열을 그대로 표시 | 사용자에게 내부 상세가 새고, 지원 로그에 민감한 값이 들어갈 수 있다 |
| 코어가 현지화 문구까지 갖는다 | 코어가 Flutter·`intl`에 묶인다. 코어는 코드와 정책만, 문구는 `ilchon_features`의 ARB가 갖는다 |

## 결과/트레이드오프

- 새 실패를 더하려면 `AppFailureCode`, `policyFor`, 매퍼, ARB 파일, `spec/i18n/failure_keys.tsv`, 실패 카탈로그를 함께 바꿔야 한다. 이 묶음이 하나라도 빠지면 시험이 실패한다.
- 화면은 실패 원인을 몰라도 같은 안내를 낸다. 반대로 원인별 세밀한 문구가 필요하면 코드를 새로 나눠야 한다.

## 검증 방법

```sh
pnpm check:dart     # 코어의 failures 시험: 모든 원본 값이 코드로, 모든 코드가 정책으로 이어지는지
pnpm check:flutter  # ilchon_features의 화면별 실패 표시·ARB 시험
```

ARB 파일의 키 일치는 `packages/ilchon_features/test/l10n/l10n_test.dart`가 확인한다.
