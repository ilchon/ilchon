# 아키텍처 결정 기록 (ADR)

ilchon Dart/Flutter판의 구조를 정한 결정을 한 결정에 한 파일로 남긴다. 현재 구조의 정본은 [architecture-dart.md](../architecture-dart.md)이고, 이 폴더는 "왜 그렇게 정했는가"를 남긴다. 다음 단계에서 할 일은 [roadmap-backlog.md](../roadmap-backlog.md)에 있다.

## 작성 원칙

- 파일 이름은 `NNNN-짧은-영문-설명.md`다. 번호는 늘기만 하고 다시 쓰지 않는다.
- 각 ADR은 아래 절을 이 순서로 둔다.
  1. **제목**: `# NNNN. 결정 한 줄`
  2. **상태**: `제안` · `채택` · `대체됨(→ NNNN)` · `폐기` 중 하나와 해당 단계
  3. **맥락**: 어떤 문제와 제약 때문에 결정이 필요했는가
  4. **결정**: 무엇을 하기로 했는가. 실제 코드 경로와 식별자로 쓴다
  5. **대안 및 근거**: 검토한 다른 길과 고르지 않은 이유
  6. **결과/트레이드오프**: 얻는 것과 치르는 비용, 남는 한계
  7. **검증 방법**: 이 결정이 지켜지는지 확인하는 검사·시험·명령
- 코드에 없는 이름을 만들어 쓰지 않는다. 앞으로 도입할 이름은 "도입 예정"이라고 표시한다.
- 내부 추적 번호, 개인 경로, 작업 도구 이름은 쓰지 않는다. 공개 이슈는 `#N`으로 적는다.
- 채택된 ADR의 뜻을 바꿀 때는 고치지 않고 새 ADR을 쓴 뒤 옛 ADR의 상태를 `대체됨`으로 바꾼다. 오타·경로 갱신은 그대로 고친다.
- 결정이 검사로 옮겨질 수 있으면 `tool/arch_rules.dart`나 시험으로 옮기고, ADR에는 그 검사를 적는다.

## 목차

| 번호 | 제목 | 상태 |
|---|---|---|
| [0001](0001-pure-core-and-ast-boundaries.md) | 순수 Dart 코어와 AST 기반 경계 강제 | 채택 |
| [0002](0002-sans-io-ports-and-web-adapters.md) | Sans-I/O 포트 경계와 웹 어댑터 분리 | 채택 |
| [0003](0003-failure-algebra-and-localization.md) | 실패를 UI 언어로 바꾸는 단일 파이프라인 | 채택 (`application/failures/` 반영 완료, 화면 통합은 Gate D-4) |
| [0004](0004-typed-store-damage-policy-and-unit-of-work.md) | 손상 정책을 품은 `TypedStore`와 `UnitOfWork` 원자 쓰기 | 채택 |
| [0005](0005-design-tokens-and-app-shell-encapsulation.md) | 디자인 토큰·컴포넌트·앱 쉘 캡슐화 | 채택 |
| [0006](0006-reactive-domain-events-over-at-least-once-inbox.md) | at-least-once 수신함 위의 반응형 도메인 이벤트 | 채택 (`RealCore` 동작 중, `InboxDispatcher` 반영 완료) |
| [0007](0007-blind-push-server-and-web-fallback.md) | 별도 Blind Wake-up 푸시 서버와 웹 폴백 | 채택 (1차 출시는 웹 폴백만, 서버는 Post-v1) |
