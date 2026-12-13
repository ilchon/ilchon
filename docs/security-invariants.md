# 보안 불변식과 검증 위치

[`docs/security.md`](security.md)의 보장과 비보장은 아래 테스트 및 정적 검사에서 확인한다. 테스트는 보장된 경계의 회귀를 막으며, 전체 앱이나 외부 네트워크의 안전성을 증명하지 않는다.

경로는 저장소 루트 기준이다. `core`는 `packages/ilchon_core`, `features`는 `packages/ilchon_features`를 줄여 쓴 것이다. **도입 예정** 표시는 UI 기반 작업이나 후속 Gate에서 추가할 시험이다.

| 보안 약속 또는 한계 | 불변식 | 검증 위치 |
| --- | --- | --- |
| 서로 거래할 상대에게만 제안 전달 | 같은 방향, 다른 통화, 공통 결제 수단이 없는 상대에게 금액·프리미엄·결제 수단을 전달하지 않는다. 삭제한 연락처는 계속 침묵한다. | `core/test/offer/`, `core/test/core/real_core_test.dart`, `core/test/security/zero_leakage_test.dart`, `core/test/matching/matching_state_test.dart` |
| 직접 스캔한 사람만 연락처가 됨 | 공개 키만으로 관계를 신뢰하거나 연결하지 않는다. | `core/test/relationship/connect_vectors_test.dart`, `core/test/relationship/relationship_state_test.dart`, `core/test/no_compile/*.dart` |
| 릴레이와 외부인에게 내용 비공개 | 민감한 값이 도메인 모델의 문자열 표현이나 지원 로그에 나타나지 않으며 릴레이 표시는 자격 증명과 URL 경로를 제거한다. | `core/test/security/zero_leakage_test.dart`, `core/test/support_log/support_log_test.dart`. 도입 예정(Gate B/D): UI 문자열·접근성 비노출 회귀 시험 |
| 앱 키는 다른 Nostr 신원과 분리 | 복구 단어에서 유도되는 키는 전용 앱 계정 규칙을 따른다. | `core/test/identity/identity_vectors_test.dart`, `core/test/identity/words_test.dart` |
| 기기 데이터 암호화 및 잠금 | 저장소는 손상된 레코드의 정책을 따르고 동시 수정 충돌 시 오래된 쓰기를 거부한다. 실제 브라우저 키 보호는 앱 통합 계층(`ilchon_web`)의 책임이다. | `core/test/storage/records_test.dart`, `core/test/storage/stored_key_test.dart`, `core/test/lock/lock_session_test.dart`, `core/test/security/schema_migration_test.dart` |
| 지원 로그는 거래·사람 정보를 보유하지 않음 | 키, 금액, 주소, 링크, 복구 단어와 임의 오류 상세를 제거하거나 안전한 고정 범주로 축소한다. | `core/test/support_log/support_log_test.dart`, `core/test/security/zero_leakage_test.dart`. 도입 예정(Gate D-1): `RealCore`/UI 로그 자동 연동 |
| Lightning 결제 및 LNURL 요청 제한 | 인보이스 금액·만료·네트워크·설명 해시를 검증하고, LNURL 호스트와 응답 크기 및 HTTP 전송 옵션을 제한한다. | `core/test/bolt11_vectors_test.dart`, `core/test/pay_vectors_test.dart`, `core/test/lnaddress/lnaddress_cases_test.dart`, `core/test/lnaddress/lnaddress_bounds_test.dart`, `core/test/security/invoice_tamper_test.dart` |
| 저장 형식과 백업 무결성 | 저장 레코드의 허용 필드·변형·스키마 숫자를 엄격히 검사하고, 백업 키 맵의 개수와 SHA-256을 확인한다. 저장 키별 손상 정책(`DamagePolicy`)과 `wtokenKey`(`'mdk/wtoken'`) 비교로 오래된 쓰기를 `StorageFailure.reloadRequired`로 거부하는 동작을 유지한다. | `core/test/storage/` (format, records, records_golden, release_format, stored_key, unit_of_work), `core/test/security/schema_migration_test.dart` |
| 컴파일·정적 경계 | 내부 생성자를 우회하거나 원시 타입을 경계 타입에 전달하는 코드를 거부하고, 아키텍처와 포트 어휘 규칙을 검사한다. | `tool/check_arch.dart`, `tool/check_port_words.dart`, `tool/test/check_arch_test.dart`, `core/test/no_compile/*.dart` 12종 |

## 보장하지 않는 항목

에스크로·분쟁 해결, 변조된 상대 앱의 거짓 매칭 판정, 상대가 자신의 제안을 반복 변경하는 탐색, 릴레이의 IP·연결 시각·방 정보 관찰, 잠금 해제된 기기나 변조·루팅된 기기, 복구 단어를 아는 사람, 가격·주소·프로필 외부 서비스에 대한 보호는 보장하지 않는다. 세부 한계는 [`docs/security.md`](security.md)의 비보장 목록을 기준으로 한다.
