# 0001. 순수 Dart 코어와 AST 기반 경계 강제

## 상태

채택. 기반 작업에서 도입했고 통합된 v9 코어(`RealCore`)에도 그대로 적용한다.

## 맥락

거래 조건이 맞는 일촌에게만 보이는지, 저장이 보내기보다 먼저인지 같은 규칙은 웹·모바일·시험 어디서 돌든 같아야 한다. 규칙이 Flutter 위젯이나 브라우저 API와 섞이면 Dart VM에서 빠르게 시험할 수 없고, dart2js·dart2wasm 결과가 같은지도 확인하기 어렵다. 또 문서로만 적은 계층 규칙은 사람과 코딩 에이전트가 바쁠 때 쉽게 어긴다.

## 결정

- 도메인과 애플리케이션 규칙은 순수 Dart 패키지 `packages/ilchon_core`에만 둔다. 화면이 보는 계약은 `application/facade/`의 `IlchonCore` 하나이고, 지금 구현은 `application/core/`의 `RealCore`다. 전송 호스트(`ilchon_marmot_host`)는 코어 밖 패키지로 두고 `MessagingNetwork` 포트로만 이어진다. `tool/arch_rules.dart`의 `packageRules['ilchon_core']`는 `pure: true`이고 `forbiddenInPure`(`dart:io`, `dart:html`, `dart:js_interop`, `package:flutter`, `package:http`, `package:web` 등)를 가져올 수 없다.
- `ilchon_core/lib/src/` 바로 아래에는 `coreLayers = {'domain', 'application'}`만 둔다. 공개 진입점은 `coreEntryPoints`(`ilchon_core.dart`, `testing.dart`)뿐이다.
- `domain/` 아래 15개 구역(`relationship`, `channel`, `matching`, `trade`, `recovery`, `payments`, `lnaddress`, `identity`, `protection`, `preferences`, `support_log`, `offer`, `rates`, `shared`, `wire`)은 `zoneMap`에 등록되어 있고, 각 구역은 `zoneMap`에 적힌 구역만 `<구역>/<구역>.dart` 입구로 본다. `shared`와 `wire`는 `openZones`라 모두가 쓴다.
- `domain`·`application`은 시계·난수·타이머를 직접 부르지 않는다(`forbiddenInDomain`, `forbiddenInApplication`, `forbiddenClockIdentifiers`).
- 금지 이름(`bannedIdentifierWords`, `bannedEventNames`, `bannedHandlerNames`, `bannedMemberUses`)과 주석의 내부 추적 번호(`internalIdPatterns`)도 같은 데이터에 둔다.
- 이 데이터는 `tool/check_arch.dart`가 analyzer AST로 해석해 강제한다. 문자열 검색이 아니라 해석된 import·식별자를 보므로 주석이나 우회 export로 빠져나가기 어렵다.
- 타입으로만 막을 수 있는 약속은 `packages/ilchon_core/test/no_compile/*.dart`에 "컴파일되면 안 되는 코드"로 고정한다. 각 파일의 첫 줄 `// expect: <오류 코드>`가 실제로 나는지 `check_arch.dart`가 확인한다. 기반 작업의 12개(`room_op_ticket_ctor.dart`, `money_from_raw_int.dart`, `peer_id_from_raw_string.dart` 등)를 통합하는 중이다.

## 대안 및 근거

| 대안 | 고르지 않은 이유 |
|---|---|
| Flutter 패키지 하나에 모두 둔다 | 규칙 시험에 Flutter 엔진이 필요해지고, 웹 전용 API가 규칙 코드에 섞이는 것을 막을 수단이 없다 |
| 문서와 코드 리뷰로만 계층을 지킨다 | 리뷰는 놓친다. 위반이 빌드에서 바로 실패해야 사람·에이전트 모두 같은 기준을 받는다 |
| `import_lint` 같은 외부 린트 패키지 | 구역 입구 규칙, `no_compile` 기대 오류, 금지 이름처럼 이 프로젝트에만 있는 규칙을 한곳에서 표현하기 어렵다. 규칙을 데이터(`arch_rules.dart`)로 두고 검사기는 analyzer만 쓴다 |
| `infrastructure/` 계층을 따로 둔다 | 코덱은 I/O가 없으므로 `application/codecs/`로 충분하다. 계층을 늘리면 `coreLayers`와 검사도 늘어난다 |

## 결과/트레이드오프

- 코어는 Dart VM·dart2js·dart2wasm에서 같은 벡터(`spec/vectors/**`)로 확인된다.
- 새 패키지·구역을 추가하려면 `tool/arch_rules.dart`에 행을 먼저 더해야 한다. 이 수고는 의도한 것이다.
- `check_arch.dart`는 analyzer 버전에 묶인다. analyzer를 올릴 때 검사기 자체의 시험(`tool/test/`)도 함께 돈다.
- AST 검사는 의미적 위반(예: 도메인 규칙을 어댑터에서 다시 구현)은 잡지 못한다. 이 부분은 [architecture-dart.md](../architecture-dart.md) 5절의 도메인 변경 리포트와 리뷰로 지킨다.

## 검증 방법

```sh
pnpm check:dart
bash tool/pinned.sh dart run tool/check_arch.dart
```

`no_compile` 기대 오류, 패키지 의존, 구역 입구, 금지 이름, 내부 번호 주석이 모두 이 검사에 포함된다.
