# 검수용 사용자 여정

이 표는 화면이 준비된 곳과 규칙만 구현된 곳을 구분해, 현재 직접 확인할 수 있는 범위를 안내합니다. 자동 테스트는 규칙을 확인하는 수단이며, 아직 없는 화면이 완료되었다는 뜻은 아닙니다.

## 상태를 읽는 법

- **화면·자동 시험 완료**: 통합 코어의 실제 화면에서 따라갈 수 있고, 위젯 시험이나 브라우저 E2E(`tool/e2e_web/scenarios/`)가 이 흐름을 확인합니다.
- **화면 있음·직접 확인 필요**: 화면은 연결되어 있지만 기대 결과 전체를 자동 시험이 보지 않으므로 직접 눌러 확인합니다.
- **코어 규칙·테스트 완료**: 핵심 규칙과 자동 테스트는 있지만, 이 기대 결과를 끝까지 보는 화면 시험은 아직 없습니다.
- **화면 연동 예정**: 규칙·테스트나 저장 형식만 있고 화면 흐름(또는 자동 로그 연동)은 앞으로 연결합니다.

## 여정 1: 온보딩 · 12단어 백업 · PIN/패스키 잠금

| 검수 ID | 상황 (Given) | 행동 (When) | 기대 결과 (Then) | spec 시나리오 ID | 연결 자동 테스트 | 현재 상태 |
|---|---|---|---|---|---|---|
| QA-J1-01 | 앱을 처음 설치했고 아직 내 키가 없음 | 새 계정을 만들고 복구 단어를 표시 | 다른 계정과 섞이지 않는 새 계정이 만들어지고, 복구 단어를 본인만 확인할 수 있음 | `ID-NEW-1`, `ID-NEW-2` | `packages/ilchon_core/test/identity/words_test.dart`; `packages/ilchon_features/test/widgets/setup_widget_test.dart`; `apps/ilchon_web/test/test_realtime/skl-10_conformance_test.dart` | 화면·자동 시험 완료 |
| QA-J1-02 | 새 계정의 복구 단어를 확인하는 중 | 12단어를 순서대로 받아 적고 확인 단계에서 다시 입력 | 정확한 단어와 순서만 통과하며, 틀린 철자나 순서는 다시 확인하라는 안내를 받음 | `ID-NEW-3`, `ID-NEW-4`, `S-FORMAT`, `S-FORMAT-RETRY` | `packages/ilchon_core/test/identity/words_test.dart`; `packages/ilchon_features/test/setup/backup_search_test.dart`; `packages/ilchon_features/test/setup/setup_view_models_test.dart` | 화면·자동 시험 완료 |
| QA-J1-03 | 새 계정의 단어 백업을 마침 | 단어 확인을 완료하고 앱을 닫았다 다시 시작 | 확인하기 전에는 다음 단계로 넘어가지 않고, 완료한 뒤에는 새 계정의 단어로 복구 가능 | `ID-NEW-5`, `ID-NEW-6`, `ID-NEW-10`, `ID-NEW-11` | `packages/ilchon_core/test/identity/words_test.dart`; `packages/ilchon_features/test/widgets/setup_widget_test.dart`; `apps/ilchon_web/test/test_realtime/skl-10_conformance_test.dart` | 화면·자동 시험 완료 |
| QA-J1-04 | 앱 키를 보호할 잠금 방식을 정함 | 지원되는 기기에서 패스키를 설정하거나 6자리 PIN을 선택 | 잠금이 설정되고, 지원하지 않는 패스키 방식은 PIN으로 바꾸라는 안내를 받음 | `PR-NEW-1`, `PR-NEW-2`, `PR-NEW-3`, `PR-NEW-4` | `packages/ilchon_core/test/protection/protection_vectors_test.dart`; `packages/ilchon_features/test/shell/install_state_test.dart`; `packages/ilchon_features/test/setup/setup_view_models_test.dart`; `apps/ilchon_web/test/test_realtime/profile_lock_test.dart` | 화면·자동 시험 완료 |
| QA-J1-05 | PIN을 설정하거나 잘못 입력함 | 약한 PIN을 정하거나 틀린 PIN을 다시 입력 | 같은 숫자·연속 숫자는 거절되고, 실패 횟수와 대기 시간이 안전하게 처리됨 | `PR-NEW-1`, `PR-NEW-2`, `PR-NEW-5` | `packages/ilchon_core/test/protection/protection_vectors_test.dart`; `packages/ilchon_features/test/lock/unlock_view_model_test.dart`; `apps/ilchon_web/test/test_realtime/skl-10_conformance_test.dart` | 화면·자동 시험 완료 |
| QA-J1-06 | 앱을 쓰다가 화면을 가리거나 앱을 숨김 | 다른 창으로 이동한 뒤 정해진 잠금 시간이 지날 때까지 기다림 | 즉시 가림 화면이 나타나고, 시간이 지나면 잠금 화면으로 바뀌며 잠금 뒤에는 다시 인증해야 함 | `S-RELOCK-INBOX`, `PR-NEW-5` | `packages/ilchon_core/test/lock/lock_session_test.dart`; `packages/ilchon_features/test/widgets/shell_widget_test.dart` | 화면 있음·직접 확인 필요 |

## 여정 2: QR 일촌 연결 · 조용한 삭제 · 재연결

| 검수 ID | 상황 (Given) | 행동 (When) | 기대 결과 (Then) | spec 시나리오 ID | 연결 자동 테스트 | 현재 상태 |
|---|---|---|---|---|---|---|
| QA-J2-01 | 두 사람이 각자 앱의 일촌 QR을 열어 둠 | 서로의 QR을 차례로 찍음 | QR을 서로 확인한 두 사람만 일촌이 되고, 한쪽만 찍은 요청은 일촌으로 확정되지 않음 | `S-CH-RESCAN (A lower, A first, 5 s)`, `S-CH-RESCAN one-sided (A lower, plain)`, `RL-NEW-1` | `packages/ilchon_core/test/relationship/connect_vectors_test.dart`; `packages/ilchon_core/test/core/holder_rescan_test.dart`; `packages/ilchon_features/test/connect/connect_contacts_test.dart`; `tool/e2e_web/scenarios/faults.spec.ts` | 화면·자동 시험 완료 |
| QA-J2-02 | QR 코드가 만료되었거나 이미 사용됨 | 만료된 코드를 다시 찍고 새 QR을 요청 | 오래된 코드는 거절되고, 새 QR을 서로 다시 확인해야 연결됨 | `S-CH-EXPIRY`, `S-CH-EXPIRY (rescan at once)`, `RL-NEW-2` | `packages/ilchon_core/test/relationship/connect_vectors_test.dart`; `packages/ilchon_features/test/connect/connect_contacts_test.dart` | 화면·자동 시험 완료 |
| QA-J2-03 | 이미 연결된 일촌을 내 연락처에서 지우려 함 | 일촌을 삭제한 뒤 상대가 재연결을 시도 | 삭제 사실을 상대에게 알리는 별도 표시 없이 조용히 처리되고, 새 QR로 다시 연결할 수 있음 | `S-CH-DELETER-RESCAN (A lower, A first)`, `S-CH-QUIET (A lower key)`, `S-TOMB-MEMO (A lower key)` | `packages/ilchon_core/test/recovery/contact_list_vectors_test.dart`; `packages/ilchon_features/test/connect/connect_contacts_test.dart` | 화면 있음·직접 확인 필요 |
| QA-J2-04 | 일촌이 아닌 사람이 임의의 연결 정보를 보냄 | 해당 정보로 연결을 시도 | 직접 서로 QR을 확인하지 않은 사람은 일촌 목록이나 거래방에 들어오지 못함 | `S-CH-STRANGER`, `S-CH-RESCAN same code (B and C scan one QR)` | `packages/ilchon_core/test/relationship/connect_vectors_test.dart`; `packages/ilchon_core/test/core/holder_rescan_test.dart` | 코어 규칙·테스트 완료 |
| QA-J2-05 | 거래방을 다시 열어야 하거나 기기에서 복구함 | 같은 일촌과 새 거래방으로 이어서 연결 | 거래방은 복구되지만 일촌이 중복 생성되지 않고, 상대가 나를 지운 사실을 화면에서 추측할 수 없음 | `S-CH-QUIET (A higher key)`, `S-CH-RESTORE-L`, `CH-NEW-1` | `packages/ilchon_core/test/core/channel_retry_test.dart`; `packages/ilchon_core/test/recovery/contact_list_vectors_test.dart`; `tool/e2e_web/scenarios/release.spec.ts` | 화면·자동 시험 완료 |
| QA-J2-06 | 삭제했던 사람을 다시 추가함 | 서로 QR을 다시 확인하고 관계 메모를 확인 | 다시 연결되더라도 삭제 전의 비밀스러운 메모나 거래방이 엉뚱하게 복원되지 않음 | `S-READD-MEMO (A lower key)`, `S-READD-MEMO (A higher key)`, `CH-NEW-2` | `packages/ilchon_core/test/recovery/contact_list_vectors_test.dart`; `packages/ilchon_core/test/core/channel_candidates_test.dart` | 코어 규칙·테스트 완료 |

## 여정 3: 오퍼 게시 · 탐색 · 비매칭/제외 은닉

| 검수 ID | 상황 (Given) | 행동 (When) | 기대 결과 (Then) | spec 시나리오 ID | 연결 자동 테스트 | 현재 상태 |
|---|---|---|---|---|---|---|
| QA-J3-01 | 내 오퍼를 만들 수 있는 상태 | 사고팔 방향, 통화, 금액, 수수료, 결제 방식을 정해 게시 | 입력한 조건이 유효할 때만 내 오퍼가 저장되고 활성 일촌에게 전달됨 | `OF-NEW-1`, `OF-NEW-8`, `OF-NEW-26` | `packages/ilchon_core/test/offer/offer_vectors_test.dart`; `packages/ilchon_features/test/board/board_widget_test.dart`; `tool/e2e_web/scenarios/release.spec.ts` | 화면·자동 시험 완료 |
| QA-J3-02 | 일촌이 올린 오퍼가 있음 | 게시판에서 목록을 보고 통화·방향·정렬을 바꿈 | 조건에 맞는 오퍼만 보이고, 금액·수수료·결제 방식이 읽기 쉽게 표시됨 | `OF-NEW-2`, `OF-NEW-12`, `OF-NEW-20` | `packages/ilchon_features/test/board/board_widget_test.dart` | 화면·자동 시험 완료 |
| QA-J3-03 | 내 조건과 맞지 않는 일촌이나 모르는 사람이 있음 | 같은 방향, 다른 통화 또는 공통 결제 방식이 없는 경우를 확인 | 상대에게 오퍼의 금액·수수료·결제 방식이 전달되지 않고, 내 화면에서도 상대의 비매칭 조건이 노출되지 않음 | `MT-NEW-1`, `MT-NEW-2`, `S-LEAK`, `S-TWIN (A lower key)` | `packages/ilchon_core/test/offer/offer_notice_cases_test.dart`; `packages/ilchon_core/test/core/real_core_test.dart` | 코어 규칙·테스트 완료 |
| QA-J3-04 | 특정 일촌에게 내 오퍼를 보이지 않도록 제외함 | 그 일촌을 제외하고 새 조건을 게시하거나 조건을 바꿈 | 제외한 상대에게 조건 내용이 가지 않고, 이미 보인 조건은 필요한 경우 한 번만 거둬들임 | `MT-NEW-3`, `OF-NEW-21`, `S-TWIN (A higher key)` | `packages/ilchon_core/test/offer/offer_notice_cases_test.dart`; `packages/ilchon_features/test/board/board_widget_test.dart` | 화면 있음·직접 확인 필요 |
| QA-J3-05 | 게시한 조건이 만료·변경·철회됨 | 보드에서 다시 불러오거나 상대가 받은 철회 내용을 확인 | 오래되거나 철회된 조건은 활성 목록에서 사라지고, 다른 조건으로 잘못 이어지지 않음 | `OF-NEW-15`, `OF-NEW-22`, `OF-NEW-25` | `packages/ilchon_core/test/offer/offer_notice_cases_test.dart`; `tool/e2e_web/scenarios/faults.spec.ts` | 화면·자동 시험 완료 |
| QA-J3-06 | 오퍼 금액을 비교할 시세가 필요함 | 게시판을 열거나 시세를 새로고침 | 신선한 시세만 표시하고, 가져오지 못하면 거짓 숫자 대신 시세 없음 또는 복구 안내를 표시 | `RT-NEW-1`, `RT-NEW-2`, `RT-NEW-3` | `packages/ilchon_core/test/rates/rates_cases_test.dart`; `packages/ilchon_core/test/rates/rates_vectors_test.dart`; `packages/ilchon_core/test/rates/binance_rate_test.dart` | 코어 규칙·테스트 완료 |

## 여정 4: 거래방 · 인보이스/온체인 결제 · 자가 확인 · 완료 차감

| 검수 ID | 상황 (Given) | 행동 (When) | 기대 결과 (Then) | spec 시나리오 ID | 연결 자동 테스트 | 현재 상태 |
|---|---|---|---|---|---|---|
| QA-J4-01 | 오퍼 조건이 맞는 두 사람이 거래를 시작함 | 상대의 거래방을 열고 거래 조건을 확인 | 거래방에는 해당 일촌의 거래만 보이고, 일치가 확인되기 전에는 결제 수단이나 결제 버튼이 열리지 않음 | `TR-NEW-1`, `TR-NEW-2`, `S-TRD-KEEP` | `packages/ilchon_core/test/core/trade_view_test.dart`; `packages/ilchon_features/test/room/room_widget_test.dart`; `tool/e2e_web/scenarios/release.spec.ts` | 화면·자동 시험 완료 |
| QA-J4-02 | 라이트닝 청구서를 받아 결제하려 함 | 청구서의 네트워크·금액·만료 여부를 확인 | 메인넷의 유효한 요청만 진행하고, 만료·금액 불일치·잘못된 요청은 결제 전에 분명히 멈춤 | `TR-NEW-6`, `TR-NEW-7`, `S-BOT-UNMATCHED-INVOICE` | `packages/ilchon_core/test/bolt11_vectors_test.dart`; `packages/ilchon_core/test/pay_vectors_test.dart`; `packages/ilchon_core/test/core/payment_contract_test.dart`; `packages/ilchon_features/test/room/room_widget_test.dart` | 화면·자동 시험 완료 |
| QA-J4-03 | 상대가 맞지 않는 인보이스나 바뀐 오퍼를 보냄 | 받은 내용을 확인하고 결제를 시도 | 오퍼가 바뀌었거나 매칭이 없는 인보이스라면 결제 버튼이 열리지 않고, 내용을 확인하라는 안내가 나옴 | `S-BOT-UNMATCHED-INVOICE`, `S-BOT-OFFER-SWAP`, `TR-NEW-8` | `packages/ilchon_core/test/bolt11_vectors_test.dart`; `packages/ilchon_core/test/core/payment_contract_test.dart` | 코어 규칙·테스트 완료 |
| QA-J4-04 | 온체인 주소로 받는 거래를 진행함 | 주소를 넣거나 이미 쓴 주소를 다시 사용 | 비트코인 메인넷 주소만 허용하고, 잘못된 주소나 이미 사용한 주소는 보내기 전에 거절 | `TR-NEW-9`, `TR-NEW-10`, `NL-NEW-1` | `packages/ilchon_core/test/onchain_vectors_test.dart`; `packages/ilchon_core/test/lnaddress/lnaddress_cases_test.dart` | 코어 규칙·테스트 완료 |
| QA-J4-05 | 돈을 보내기 직전 사기 주의 항목을 확인함 | 확인 항목에 답한 뒤 결제 가능 여부를 봄 | 답은 내 기기에만 기록되고 상대에게 전송되지 않으며, 설정에 따라 확인 전 결제가 막힘 | `TR-NEW-11`, `TR-NEW-12`, `TR-NEW-13` | `packages/ilchon_core/test/storage/records_test.dart` | 화면 연동 예정 |
| QA-J4-06 | 거래 금액의 완료를 서로 확인함 | 완료로 표시하고 다시 앱을 열어 기록과 남은 조건을 확인 | 완료 기록 저장과 내 오퍼 차감이 함께 처리되고, 저장에 실패하면 둘 다 반영되지 않음 | `S-TRD-WRITE-ORDER`, `S-TRD-CRASH-DEDUCT`, `TR-NEW-20`, `TR-NEW-22` | `packages/ilchon_core/test/core/trade_view_test.dart`; `packages/ilchon_core/test/storage/records_test.dart`; `tool/e2e_web/scenarios/faults.spec.ts`; `tool/e2e_web/scenarios/release.spec.ts` | 화면·자동 시험 완료 |

## 여정 5: 12단어 복구 · 기기 교체 · 자동 잠금 · 오프라인/릴레이 · 다중 탭 충돌

| 검수 ID | 상황 (Given) | 행동 (When) | 기대 결과 (Then) | spec 시나리오 ID | 연결 자동 테스트 | 현재 상태 |
|---|---|---|---|---|---|---|
| QA-J5-01 | 새 기기에 앱을 설치했고 기존 12단어가 있음 | 단어를 입력하고 복구를 완료 | 연락처와 연결 정보를 복구하고, 잘못되거나 손상된 목록은 임의로 합치지 않고 안전하게 멈춤 | `S-REC-1`, `S-REC-5`, `S-REC-DAMAGED-CONTACTS`, `S-REC-DONE` | `packages/ilchon_core/test/recovery/contact_list_vectors_test.dart`; `packages/ilchon_core/test/identity/words_test.dart`; `packages/ilchon_features/test/setup/setup_view_models_test.dart`; `tool/e2e_web/scenarios/release.spec.ts` | 화면·자동 시험 완료 |
| QA-J5-02 | 복구를 다른 기기에서 끝냈거나 복구 도중 다시 시도함 | 이전 기기와 새 기기의 상태를 확인 | 새 기기로 키가 옮겨졌다면 이전 기기는 계속 사용하지 못하고, 복구 재시도는 중복 연락처를 만들지 않음 | `S-REC-12`, `S-REC-16`, `S-REC-RETRY` | `packages/ilchon_core/test/recovery/contact_list_vectors_test.dart`; `apps/ilchon_web/test/test_realtime/core_js_secure_kv_test.dart` | 코어 규칙·테스트 완료 |
| QA-J5-03 | 앱을 백그라운드로 보내거나 화면을 가림 | 설정한 자동 잠금 시간이 지나고 다시 앱으로 돌아옴 | 다른 사람이 내용을 볼 수 없도록 즉시 가리고, 잠금 시간이 지나면 민감한 화면을 닫은 뒤 잠금 화면을 보여 줌 | `S-BOOT-WAIT`, `S-BOOT-STOP`, `PR-NEW-5`, `S-RELOCK-INBOX` | `packages/ilchon_core/test/lock/lock_session_test.dart`; `packages/ilchon_features/test/widgets/shell_widget_test.dart` | 화면 있음·직접 확인 필요 |
| QA-J5-04 | 인터넷이나 중계 서버 연결이 끊겼다가 돌아옴 | 오프라인 상태에서 앱을 두고 연결을 복구 | 다시 연결을 기다리는 동안 거래 정보가 엉뚱한 상대에게 보이지 않고, 연결 뒤 이어서 처리하거나 안전한 안내를 표시 | `S-BOOT-RECONNECT`, `S-BOOT-ROOM`, `S-CH-UNREADABLE` | `packages/ilchon_core/test/core/real_core_test.dart`; `packages/ilchon_core/test/core/channel_retry_test.dart`; `packages/ilchon_features/test/widgets/shell_widget_test.dart`; `tool/e2e_web/scenarios/faults.spec.ts` | 화면·자동 시험 완료 |
| QA-J5-05 | 두 탭에서 같은 저장 내용을 바꾸거나 설정 저장이 실패함 | 한 탭에서 저장하고 다른 탭의 화면을 계속 사용 | 다른 탭의 오래된 화면은 계속 수정할 수 없고, 새로고침 안내를 보여 주며 저장되지 않은 변경을 성공처럼 표시하지 않음 | `S-SETTINGS-SAVE-FAIL`, `ST-NEW-1`, `ST-NEW-6`, `KV-1`, `KV-6` | `apps/ilchon_web/test/single_tab_blocked_test.dart`; `apps/ilchon_web/test/test_realtime/core_js_secure_kv_test.dart`; `packages/ilchon_core/test/storage/records_test.dart` | 화면·자동 시험 완료 |
| QA-J5-06 | 문제가 생겨 도움을 요청하려 함 | 지원 기록을 확인하거나 복사 | 지원 기록에는 공개키·금액·주소·청구서 원문·사람을 알아볼 정보가 남지 않고, 문제 해결에 필요한 안전한 안내만 제공 | `S-REC-LOG`, `S-LOG-REDACT`, `S-LOG-SWEEP` | `packages/ilchon_core/test/support_log/support_log_test.dart`; `packages/ilchon_core/test/security/zero_leakage_test.dart` (화면 자동 기록 연동은 Gate D-1 예정) | 코어 규칙·테스트 완료 |

## 검수 체크리스트

- 처음 시작, 백업, 잠금, 연결, 오퍼, 거래, 복구 흐름을 실제 앱 화면에서 따라갈 수 있는지 확인합니다. 표에 **화면 연동 예정**이라고 적힌 여정은 현재 화면 검수 대상이 아니라 이후 구현 대상입니다.
- 공개키 전체나 끝부분, 내부 오퍼 식별자, 복구용 12단어, PIN, 청구서 원문이 화면·접근성 읽기·지원 기록에 나타나지 않는지 확인합니다.
- 내가 거래할 수 없는 사람의 조건을 상대 이름이나 금액을 통해 짐작할 수 없어야 합니다. 제외하거나 삭제한 상대에게서 조건이 새어 나오지 않아야 합니다.
- 잠금·새로고침이 필요한 상태에서 거래 화면이 계속 눌리거나 시스템 뒤로 가기로 우회되지 않는지 확인합니다.
- 결제 전에 상대, 금액, 통화, 결제 수단을 다시 읽을 수 있고, 확인할 수 없는 결제는 진행되지 않는지 확인합니다.

## 레드 플래그: 즉시 불합격

- 화면이나 접근성 읽기에서 64자리 공개키, 공개키의 긴 일부, 32자리 오퍼 식별자가 보임
- 12단어, PIN, 청구서 전체 문자열, 온체인 주소 원문이 화면·오류 문구·지원 기록에 노출됨
- 일촌이 아닌 사람이나 제외한 상대의 비매칭 오퍼에서 금액·수수료·결제 방식 또는 그 존재를 알아낼 수 있음
- 앱이 가려지거나 잠긴 뒤에도 거래방·연결 QR·편집 창이 보이거나 조작 가능함
- 청구서나 주소가 잘못되었거나 오퍼가 달라졌는데 결제 버튼이 활성화됨
- 저장 실패를 알리지 않은 채 거래 완료나 오퍼 차감이 된 것처럼 표시함

## 연결된 실제 자동 테스트 경로

아래는 저장소에서 확인한 관련 테스트 경로입니다. 문서에 없는 테스트 파일은 있다고 가정하지 않습니다.

- 코어: `packages/ilchon_core/test/identity/words_test.dart`, `packages/ilchon_core/test/protection/protection_vectors_test.dart`, `packages/ilchon_core/test/relationship/connect_vectors_test.dart`, `packages/ilchon_core/test/recovery/contact_list_vectors_test.dart`, `packages/ilchon_core/test/lock/lock_session_test.dart`, `packages/ilchon_core/test/core/` (real_core, holder_rescan, channel_retry, channel_candidates, trade_view, payment_contract)
- 오퍼·거래: `packages/ilchon_core/test/offer/offer_vectors_test.dart`, `packages/ilchon_core/test/offer/offer_notice_cases_test.dart`, `packages/ilchon_core/test/rates/rates_cases_test.dart`, `packages/ilchon_core/test/bolt11_vectors_test.dart`, `packages/ilchon_core/test/pay_vectors_test.dart`, `packages/ilchon_core/test/onchain_vectors_test.dart`, `packages/ilchon_core/test/lnaddress/lnaddress_cases_test.dart`
- 화면: `packages/ilchon_features/test/board/board_widget_test.dart`, `packages/ilchon_features/test/connect/connect_contacts_test.dart`, `packages/ilchon_features/test/room/room_widget_test.dart`, `packages/ilchon_features/test/setup/setup_view_models_test.dart`, `packages/ilchon_features/test/lock/unlock_view_model_test.dart`, `packages/ilchon_features/test/widgets/shell_widget_test.dart`, `packages/ilchon_features/test/shell/install_state_test.dart`
- 웹 보안 저장소·규격: `apps/ilchon_web/test/test_realtime/skl-10_conformance_test.dart`, `apps/ilchon_web/test/test_realtime/core_js_secure_kv_test.dart`, `apps/ilchon_web/test/test_realtime/profile_lock_test.dart`, `apps/ilchon_web/test/single_tab_blocked_test.dart`
- 브라우저 E2E: `tool/e2e_web/scenarios/release.spec.ts`, `tool/e2e_web/scenarios/faults.spec.ts`
- 추가 코어 안전·도메인 테스트(통합됨): `packages/ilchon_core/test/relationship/relationship_state_test.dart`, `packages/ilchon_core/test/matching/matching_state_test.dart`, `packages/ilchon_core/test/support_log/support_log_test.dart`, `packages/ilchon_core/test/failures/failure_catalog_test.dart`, `packages/ilchon_core/test/security/zero_leakage_test.dart`
