# 겉 부분 상태도

기준: 제공된 MDK 규약 §2.9, §3.3. 창구가 정하는 전이는 겉 부분이 강제하지 않는다. 각 전이의 가드·효과·시험 이름은 아래 원문 대응표에 있다.

## 방

```mermaid
stateDiagram-v2
  [*] --> stable: T-ROOM-01 / F12·F20 성공
  stable --> pending_publish: T-ROOM-02 / F13·F14
  pending_publish --> stable: T-ROOM-03 / F24 확정, 새 에포크
  pending_publish --> stable: T-ROOM-04 / F24 되돌림, 옛 에포크
  pending_publish --> stable: T-ROOM-11 / superseded + reinvite_required, 다음 걸음에서 한 번 다시 초대
  state 임의_방 <<choice>>
  임의_방 --> converging: T-ROOM-05 / F21 경쟁 입력
  converging --> stable: T-ROOM-05 / F27 수렴
  converging --> parked: T-ROOM-06 / 12번 연속 실패
  parked --> converging: T-ROOM-07 / 사용자 retryParked
  parked --> converging: T-ROOM-12 / 새 커밋·제안 F21
  임의_방 --> quarantined: T-ROOM-08 / F02 보고
  임의_방 --> unrecoverable: T-ROOM-08 / F02 보고
  임의_방 --> removed: T-ROOM-09 / room_removed 효과
  임의_방 --> [*]: T-ROOM-10 / F15 + F34, 방 관련 행 삭제
```

방의 실시간 구독은 각 중계 서버에서 과거 메시지를 여러 쪽으로 읽는 동안 유지된다. 서버마다 자기 응답에서 다음 쪽의 `until`을 찾고, 마지막 EOSE에서는 해당 서버의 과거 구독만 닫는다. 수신이 끊긴 서버의 이전 `since`는 `meta.relay_gap_since[room][relay]`에 저장하고 그 서버에서 끝까지 받으면 지운다. 구독 거절은 해당 서버만 다시 요청하며 모든 실패가 해소되면 재시도 예약도 지운다.

## 보낼 의무와 대상

```mermaid
stateDiagram-v2
  [*] --> not_attempted: T-OBL-01 / 의무를 만든 걸음 저장 H1
  not_attempted --> attempting: T-OBL-02 / OPEN, due=0, F23, 필요시 저장
  attempting --> accepted: T-OBL-03 / OK·duplicate·readback, F24
  attempting --> failed: T-OBL-04 / 확정 거절, 이전 노출 없음
  attempting --> retryable_unavailable: T-OBL-05 / not_sent, 이전 노출 없음
  attempting --> possibly_exposed: T-OBL-06 / unknown·일시 답·기존 노출
  possibly_exposed --> attempting: T-OBL-07 / due=0, F23
  retryable_unavailable --> attempting: T-OBL-07 / due=0, F23
  attempting --> possibly_exposed: T-OBL-12 / 시작 후 연결 전에 F24 unknown
  state 의무 {
    [*] --> pending: §2.9 / 대상 목록 고정
    pending --> confirmed: T-OBL-08 / 커밋 수락 1개, Welcome 해제 H2·H9
    pending --> rolled_back: T-OBL-09 / 모든 대상 끝, 수락 0, 노출 없음 H3
    confirmed --> confirmed: H4 / 남은 대상에 2차 복제
    confirmed --> [*]: T-OBL-11 / 모든 대상 끝, 앱 외 의무
    confirmed --> [*]: T-OBL-13 / 수락 앱, own 반영 + F33
    rolled_back --> [*]: T-OBL-11 / 창구 퇴역
  }
```

같은 방의 앞 의무가 수락 목표에 못 미치면 뒤 의무는 `due_in_ms=null`이다. 수락 목표를 채운 2차 복제는 뒤 의무를 막지 않는다. Welcome은 원래 커밋의 철회·기한이면 창구가 지우고 F23은 거절한다. 확정 거절 기록은 의무 퇴역 뒤에도 남고 방을 잊는 걸음에서만 F34를 부른다. 대상 목록과 이벤트 바이트는 고정되고 겉 부분 저장소에는 사본을 두지 않는다(H5·H14).

```mermaid
stateDiagram-v2
  not_attempted --> accepted: T-FAN-01 / 수락 F24
  attempted_failed --> accepted: T-FAN-01 / 수락 F24
  not_attempted --> attempted_failed: T-FAN-02 / 수락 아닌 모든 답 F24
  attempted_failed --> attempted_failed: T-FAN-02·03 / due=0, F23, 실패
  policy_prohibited --> [*]: T-FAN-03 / 창구가 보고하면 끝
```

Welcome·키 패키지·목록·지우기 대상은 노출 표시가 없고 F23의 `persist_required=false`다. 5초 재시도는 쓰지 않는다.

## 받은 이벤트

```mermaid
stateDiagram-v2
  [*] --> inboxed: T-IN-01 / 모양 통과, in·seen에 없음, 원본 저장
  inboxed --> seen: T-IN-02 / 끝난 disposition, 상태와 원본 삭제를 함께 저장
  inboxed --> [*]: T-IN-03 / resource_refused, refetch=min
  inboxed --> inboxed: T-IN-04 / transient, tries+1
  inboxed --> parked: T-IN-05 / transient 8번·모르는 방 20걸음 또는 10분·혼자 internal
  parked --> inboxed: T-IN-06 / 방 생성·판 올림·하루 유지
  parked --> [*]: T-IN-07 / 7일 또는 상한
  inboxed --> invite: T-IN-08 / 1059 열기 + F19 성공
  inboxed --> seen: T-IN-08 / 1059 열기 실패·bad_input, 바깥 id
  inboxed --> seen: T-IN-09 / deferred, stall 갱신, catchup 유지
  seen --> refetch: T-IN-10 / stall 8개 또는 60초, 3번 미만, 재무장 1시간
  refetch --> [*]: T-IN-11 / 연결된 모든 서버 EOSE, refetch 삭제
  inboxed --> inboxed: T-IN-12 / unknown_group, seen 금지
  inboxed --> inboxed: T-IN-13 / 묶음 internal, 미저장, 다시 열고 하나씩
```

## 효과와 내 메시지

```mermaid
stateDiagram-v2
  [*] --> durable: T-FX-01·05 / 안정 id 중복 제거, F24는 즉시 저장
  durable --> announced: T-FX-02 / 걸음 저장 완료 후 전달
  announced --> [*]: T-FX-03 / 소비 Future 성공, fx 삭제
  announced --> durable: T-FX-04 / 실패·재시작, 순번대로 다시 전달
  durable --> [*]: T-FX-06 / 겉 부분 전용 효과 반영한 걸음
  announced --> [*]: T-FX-06 / resend 해결 걸음
```

```mermaid
stateDiagram-v2
  [*] --> accepted: T-OWN-01 / F18 + own + state 원자 저장
  accepted --> accepted: T-OWN-02 / queued 의무 생성, obligation_id 연결
  accepted --> published: T-OWN-03 / own_published + F33 같은 걸음
  accepted --> failed: T-OWN-04 / own_failed
  accepted --> resend_owed: T-OWN-05 / 내 losing_branch, resendNeeded 같은 걸음
  published --> resend_owed: T-OWN-05 / 내 losing_branch
  resend_owed --> resolved: T-OWN-06 / 코어 새 send 또는 dropResend
  resolved --> [*]: T-OWN-07 / 해결 걸음에서 즉시 삭제
  published --> [*]: T-OWN-07 / 갈래 없는 수렴, 같은 에포크는 연속 3600초
  accepted --> [*]: T-OWN-09 / F36이 아직 시도 안 한 키를 반환
  accepted --> accepted: T-OWN-08 / 같은 OutboxKey, F18 없이 같은 영수증
```

## 키 패키지·목록·타이머

```mermaid
stateDiagram-v2
  [*] --> current: T-KP-01 / 첫 F07, 6~7일 난수 기한
  current --> rotation_owed: T-KP-02 / F20 또는 갱신 기한
  rotation_owed --> pending: T-KP-03 / F07, 옛 current 유지
  pending --> current: T-KP-05 / 첫 수락 + F08, 옛것 retired
  retired --> [*]: T-KP-04 / F09, 퇴역 24시간 또는 수명 30일
  owed --> published: T-RL-01 / 정규화 목록 해시 변화, F06
  idle --> armed: T-TMR-01 / F26·키 패키지·stall의 최단 기한
  armed --> fired: T-TMR-02 / 기한·보임·pageshow·online·EOSE
  fired --> idle: T-TMR-03 / F27 걸음 끝
  connected --> woken: T-TMR-04 / OPEN·online, EOSE 전에 F30 저장
```

## 전이별 시험 대응

계획한 시험 이름은 행 id와 같다. 아래 가드·효과는 명세 §3.3의 문구를 보존했다. 실행 시험과 미검증 행은 `spec/mdk/host_rows.txt`를 따른다. T-ROOM-01·10은 현재 코어의 공개 표식 생성 경로가 없어 실행 검증하지 못했다.

| 명세 행 | 시험 이름 | 상태·사건·함께 저장할 것·멱등성·근거 |
|---|---|---|
| `T-ROOM-01` | `T-ROOM-01` | 없음 → stable / F12, F20 성공 / `mdk/state`, 효과, `meta.catchup[room]` = 0, `meta.epoch_since[room]` = 그 걸음의 지금 시각(초). / — /  |
| `T-ROOM-02` | `T-ROOM-02` | stable → pending_publish / F13, F14 / `mdk/state`(의무 포함) / — / [규격 publish-lifecycle.md "Shape"] |
| `T-ROOM-03` | `T-ROOM-03` | pending_publish → stable(새 에포크) / F24가 확정 / `mdk/state`, `room_changed`·`pending_resolved` 효과 / 확정 뒤 다시 보고해도 그대로 / [MDK resolve_outbound_fanout_mls] |
| `T-ROOM-04` | `T-ROOM-04` | pending_publish → stable(옛 에포크) / F24가 되돌림 / 같음(`rolled_back`) / — / 같음 |
| `T-ROOM-05` | `T-ROOM-05` | any → converging → stable / F21이 경쟁 입력을 넣고 F27이 수렴 / 같음 / 예 / [규격 convergence.md] |
| `T-ROOM-06` | `T-ROOM-06` | converging → parked / 수렴이 12번 연속 실패 / 같음 / — / [MDK distributed_convergence.rs CONVERGENCE_PASS_PARK_AFTER_FAILURES = 12] |
| `T-ROOM-07` | `T-ROOM-07` | parked → converging / 사용자 동작 `retryParked`(5.1). 다시 켜기 절차 3.5에는 F16이 없다 / 같음 / 예 /  |
| `T-ROOM-08` | `T-ROOM-08` | any → quarantined / unrecoverable / F02가 보고 / 없음(MDK가 이미 씀) / 예 / [규격 durability.md "Missing or corrupt material"] |
| `T-ROOM-09` | `T-ROOM-09` | any → removed / `room_removed` 효과 / 효과 / 예 /  |
| `T-ROOM-10` | `T-ROOM-10` | any → 없음 / 코어의 `forget` → F15, 같은 걸음에서 F34 / `mdk/state`, 그 방의 `own`·`fx`·`in`·`park` 지움, `meta.catchup`·`meta.refetch`·`meta.stall`·`meta.epoch_since`·`meta.sub_since`·`meta.unreadable`·`meta.self_update_owed`·`meta.accepted_welcome`의 그 방 지움 / 예 / F34 계약 |
| `T-ROOM-12` | `T-ROOM-12` | parked → converging / 그 방에 새 커밋이나 제안이 F21로 들어옴. MDK가 실패 횟수 0으로 다시 연다. 겉 부분은 따로 할 일 없이 F26 시각에 F27 / 같음 / 예 / [MDK cgka-engine distributed_convergence.rs 422–463, 1091–1105] |
| `T-ROOM-11` | `T-ROOM-11` | pending_publish → stable(옛 에포크) + 다시 초대 / 초대 커밋의 `pending_resolved`가 `superseded` + `intent: reinvite_required` / 같은 걸음: `mdk/state`, 효과. 다음 걸음: 상대 10002는 조회 서버([중계-서버.md](중계-서버.md)의 조회 전용 서버)에서 읽고, 그 목록의 공개 주소 앞 4곳(같은 문서의 다른 사람 서버 목록)에 kind 30443·authors 상대로 REQ한다. EOSE까지 받은 이벤트 가운데 F10을 통과한 것이 있으면 그 이벤트를 모두 한 번의 F13 `kp_events`로 넣는다. EOSE는 그 조회의 정상 끝이다. F10을 통과한 것이 없거나, 15초 안에 EVENT도 EOSE도 없으면 못 읽은 것이다. 그 15초는 R-SILENCE(3.12)가 연결을 다시 여는 시간이 아니다. 못 읽었거나 F13이 실패하면 그 방 `stuck`이고 재시도는 없다(코어는 `peerJoined` 거짓으로 초대 실패를 안다). / 예(같은 효과 id면 한 번만) / [MDK cgka-engine own_commit_intent.rs 115–140 `ReinviteRequired`] |
| `T-OBL-01` | `T-OBL-01` | (없음) → not_attempted / 걸음이 의무를 만듦 / 그 걸음의 `mdk/state` / — / H1 |
| `T-OBL-02` | `T-OBL-02` | not_attempted → attempting / 소켓이 열려 있고 `due_in_ms` 0 → F23 / `persist_required`면 보내기 전 `mdk/state` / 예 / [MDK mark_attempt_started] |
| `T-OBL-03` | `T-OBL-03` | attempting → accepted / OK true / `duplicate:` / 구독 응답에 같은 id → F24 / `mdk/state`(다음 걸음과 묶어도 됨) / 예 / [규격 nostr.md 수락 정의] |
| `T-OBL-04` | `T-OBL-04` | attempting → failed / 확정 거절 접두어 → F24, **그리고** 그 대상의 노출 표시가 꺼져 있음(이전 시도에서 노출된 적 없음). 켜져 있으면 T-OBL-06 / 같음 / 예 / [MDK relay_rejection_endpoint_failure], [MDK transport_adapter.rs record_target_failure] |
| `T-OBL-05` | `T-OBL-05` | attempting → retryable_unavailable / `not_sent`(보낸 것이 없음이 증명됨) → F24, 노출 표시 꺼져 있음. 이 상태는 이 경우뿐이다 / 같음 / 예 / 같음 |
| `T-OBL-06` | `T-OBL-06` | attempting → possibly_exposed / 12 s 안에 OK 없음, 보낸 뒤 끊김, `error:`·접두어 없음·모르는 접두어(F24 `unknown`·`rejected`), `rate-limited:`·`auth-required:`(중계 서버가 프레임을 받은 뒤의 답), 또는 노출 표시가 켜진 대상의 어떤 답(확정 거절 포함). 재시도 간격은 실패 종류를 따른다(FI-6: `rate-limited:`·`auth-required:`는 5 s, 그 밖은 30 s × 2^(n−1)) / 같음 / 예 / [MDK sdk_client.rs SDK_RELAY_PUBLISH_WAIT = 12 s], [MDK transport_adapter.rs 724–778, 1471–1485] |
| `T-OBL-07` | `T-OBL-07` | possibly_exposed / retryable_unavailable → attempting / `due_in_ms` 0(FI-6 지연 또는 F30 연결 복구) → F23 / `persist_required`일 때만 / 예 / [MDK frozen_fanout_target_retry_delay_ms], [MDK traits transport_adapter.rs 695–697, runtime.rs 7073–7074] |
| `T-OBL-08` | `T-OBL-08` | 대상 중 첫 accepted → 의무 confirmed(커밋) / F24 안에서 / `mdk/state`, 효과, 풀린 Welcome 의무 / 예 / H2, H9 |
| `T-OBL-09` | `T-OBL-09` | 모든 대상 끝 + 수락 0 + 노출 없음 → rolled_back / F24 안에서 / 같음 / 예 / H3 |
| `T-OBL-11` | `T-OBL-11` | complete → (사라짐) / 커밋·제안·Welcome·키 패키지·목록·지우기 의무, 그리고 수락이 하나도 없는 앱 의무: 창구가 MDK 규칙대로 퇴역 / `mdk/state`. 확정 거절 기록은 의무가 사라져도 덩어리에 남는다(2.9, FI-15) / 예 / [MDK drive_outbound_fanout 끝 retire 조건], [MDK runtime.rs 6253–6264 merge_commit_refusal] |
| `T-OBL-12` | `T-OBL-12` | 다시 켜짐: attempting → possibly_exposed / F02 뒤, 연결 전에 F24 unknown / mdk/state. 첫 OPEN에서 기존대로 F30을 부르고 수락이 필요한 의무의 같은 바이트를 보낸다 / 예 / [MDK mark_attempt_started 주석] |
| `T-OBL-13` | `T-OBL-13` | complete(앱, 수락 ≥ 1) → (사라짐) / `own_published` 효과를 반영한 T-OWN-03 걸음에서 F33 / 같은 걸음: `own.status`, `mdk/state`. F33 전에는 의무가 남고 다시 켤 때 같은 효과 id의 `own_published`가 다시 나와 T-FX-01이 거른다 / 예 / [MDK runtime.rs 6257–6259, 4705–4712] |
| `T-FAN-01` | `T-FAN-01` | not_attempted / attempted_failed → accepted / OK true / `duplicate:` / 구독 응답 → F24 / `mdk/state`(다음 걸음과 묶어도 됨) / 예 / [MDK traits maintenance.rs `TransportFanoutAttemptState`] |
| `T-FAN-02` | `T-FAN-02` | not_attempted / attempted_failed → attempted_failed / 수락이 아닌 모든 답(`rate-limited:`·`auth-required:`·무응답 포함) → F24. 노출 표시 없음. 다음 시도 지연 30 s × 2^(n−1), 최대 1 h(5 s 지연은 없다, FI-6) / 같음 / 예 / [MDK runtime.rs 7444–7458 `transport_retry_delay_ms`] |
| `T-FAN-03` | `T-FAN-03` | attempted_failed → (다시 보냄) / `due_in_ms` 0 → F23. `persist_required`는 늘 거짓(쓰기 앞 기록이 없는 기계). `policy_prohibited`는 v0.17.0에서 만드는 곳이 없고, 나오면 끝으로 다룬다 / 없음 / 예 / 같음 |
| `T-IN-01` | `T-IN-01` | (없음) → inboxed / 구독 이벤트, `seen`·`in`에 없음, 모양 확인 통과 / `mdk/in/<id>` 하나(작은 쓰기) / 예(id가 키) / [스파이크 R5] |
| `T-IN-02` | `T-IN-02` | inboxed → seen / F21 결과가 `processed`/`buffered`/`duplicate`/`ignored`(`ignored:unknown_group` 빼고)/`stale`/`rejected`/`local`/`unsupported` / 같은 걸음: `in` 지움, `seen` 넣기, `mdk/state`, 효과. `processed`면 `meta.catchup[room]`을 기존이 0이면 그 이벤트의 `created_at`으로, 아니면 max(기존, 그 `created_at`)로 둔다(H10). 그 걸음에서 방 에포크가 올랐으면 `meta.epoch_since[room]` = 에포크를 올린 커밋의 `created_at`(내 커밋이 F24로 확정됐으면 그 커밋 이벤트의 `created_at`, F20 가입이면 그 걸음의 지금 시각(초)). / 다시 켜면 `in`에서 다시 넣음 / H6 |
| `T-IN-03` | `T-IN-03` | inboxed → (지움, seen 아님) + refetch / F21 `resource_refused:*`. 3.11 상한은 in에 넣기 전이고 그 절의 kind 445 규칙을 따른다 / `in` 지움, `meta.refetch[room] = min(기존, created_at)` / 예 / [규격 nostr.md: resource_refused는 seen으로 기록하지 말고 다시 받을 기회를 줘야 함] |
| `T-IN-04` | `T-IN-04` | inboxed → inboxed(tries+1) / `transient` / `in.tries`, `last_code` / 예 / H12 |
| `T-IN-05` | `T-IN-05` | inboxed → parked / `tries`가 8이 됨, 또는 모르는 방 대기 끝(3.11, T-IN-12), 또는 `last_code = internal`인 행을 혼자 넣은 걸음에서 다시 `internal`(T-IN-13). `tries`는 넣을 때 0이고 transient마다 1을 더한다. / `in` 지움, `park` 넣기 / 예 / H12 |
| `T-IN-06` | `T-IN-06` | parked → inboxed / 방이 새로 생김(F12·F20), 또는 3.11의 판 올림·하루 유지 / `park` 지움, `in` 넣기 / 예 /  |
| `T-IN-07` | `T-IN-07` | parked → (지움) / 7일 지남, 또는 park 상한 / `park` 지움, 진단 계수 +1 / 예 / 3.11 |
| `T-IN-08` | `T-IN-08` | 1059 inboxed → invite 또는 seen / core_js가 바깥 1059를 연다. 열리면 안쪽으로 F19, 성공이면 invite, `bad_input`이면 seen만. 열리지 않으면(받는 사람이 다름, seal 서명 틀림, 깨짐) 창구를 부르지 않고 seen / 같은 걸음: `in` 지움, `seen` 넣기(바깥 id). 성공이면 `inv` 넣기(`inviter` = F19 결과의 `inviter`, 바깥 `pubkey`가 아님) / 예 / F19·F20 계약. 줄 시험 세 갈래(성공 / `bad_input` / 열리지 않음: T-IN-WRAP, 창구 호출 0) |
| `T-IN-09` | `T-IN-09` | inboxed → seen + 정체 계수 / F21 `deferred`(MDK가 보류 행으로 들고 있다) / 같은 걸음: `in` 지움, `seen` 넣기, `mdk/state`, `meta.stall[room]`(에포크가 지금 방 에포크와 다르면 새로 시작: `count` 1, `first_ms` 지금. 같으면 `count` + 1). `meta.catchup`은 바꾸지 않는다 / 예 / [MDK traits ingest.rs `TransportDeferred`], [MDK marmot-app epoch_backfill.rs 161–175] |
| `T-IN-10` | `T-IN-10` | 정체 → 다시 받기 / `meta.stall[room]`의 `count` ≥ 8, 또는 `first_ms`에서 60 s 지남(두 사람 방은 뒤 메시지가 8개 안 될 수 있음). 그리고 `refetches` < 3이고 (`last_refetch_ms`가 없거나 거기서 1 h 지남). 평가는 T-IN-09 걸음 끝, 매 깨움(T-TMR-02), 그리고 T-TMR-01 후보의 `first_ms`+60000·`last_refetch_ms`+3600000에 한다. / `catchup`이 0이면 `catchup`−3600 항을 빼고 `meta.refetch[room] = min(기존, meta.epoch_since[room] − 3600 s)`. 아니면 `meta.refetch[room] = min(기존, meta.catchup[room] − 3600 s, meta.epoch_since[room] − 3600 s)`. `stall.refetches` + 1, `last_refetch_ms`. 조건이 맞으면 그 걸음에서 refetch를 쓰고 REQ를 새로 연다(다시 켜기를 기다리지 않음) / 예 / 8 = MDK `EPOCH_STALL_BACKFILL_THRESHOLD`, 3 = `EPOCH_STALL_ESCALATION_ARM_THRESHOLD`, 1 h = `EPOCH_STALL_WEDGE_REARM_INTERVAL_MS` [MDK marmot-app epoch_stall.rs 93, 139, 172]. 60 s는 선택 |
| `T-IN-11` | `T-IN-11` | refetch 끝 / `meta.refetch[room]`의 since로 연 REQ에 연결된 모든 중계 서버가 EOSE를 줌(그 사이 받은 것은 T-IN-01로 이미 `in`에) / 그 걸음에서 `meta.refetch[room]` 지움. 방 에포크가 `stall.epoch`보다 커졌으면 `meta.stall[room]`도 지움 / 예 / INV-6 |
| `T-IN-12` | `T-IN-12` | inboxed → inboxed(모르는 방 대기) / F21 `ignored:unknown_group` / 걸음: `mdk/state`. `in` 행은 지우지 않고 `seen`에 넣지 않는다(`tries` + 1, `last_code = unknown_group`). 다음 걸음들에서 다시 넣고, 20 걸음 또는 10분이면 T-IN-05 / 예 / 2.3, [MDK message_processor/ingest.rs 752–772] |
| `T-IN-13` | `T-IN-13` | 묶음 → 하나씩 / 64개 묶음 걸음에서 `internal` / 그 걸음은 저장하지 않는다. 묶음의 `in` 행마다 `last_code = internal`(걸음 밖 쓰기. 상태 덩어리는 쓰지 않고, R-REV와 새 `mdk/wtoken`은 3.1대로 같이 쓴다). 창구를 버리고 다시 연 뒤(H16) `last_code = internal`인 행은 한 걸음에 하나씩 넣는다 / 예 / H16 |
| `T-FX-01` | `T-FX-01` | (없음) → durable / 창구가 효과를 냄. 같은 효과 id의 `mdk/fx` 행이 있으면 버린다. 행이 없으면 다시 만든다(적어도 한 번). `mdk/seen`은 이벤트 id용이므로 효과 중복에 쓰지 않는다. / `mdk/fx/<seq>`, `meta.effect_seq` / — / H7 |
| `T-FX-02` | `T-FX-02` | durable → announced / 걸음 완료 뒤 코어 받은편지함에 넘김 / 없음 / 예 /  |
| `T-FX-03` | `T-FX-03` | announced → (지움) / 코어 소비 Future 완료 / `fx` 지움 / 예 / [규격 durability.md "observation boundary"] |
| `T-FX-04` | `T-FX-04` | announced → durable / 코어 소비가 실패하거나 다시 켬 / 없음 / 예. 다음 시작 때 `effect_seq` 순서로 다시 넘김(3.8). / [스파이크 R11] |
| `T-FX-06` | `T-FX-06` | durable·announced → (지움) / 겉 부분 안에서만 쓰는 효과(`room_changed`, `pending_resolved`, `own_published`, `own_failed`, `room_removed`, `other`, 상대 메시지의 `withdrawn`)는 그것을 반영한 걸음에서 / 그 걸음에서 `fx` 지움. `delivered`는 `attachInbox`의 소비 Future가 끝나면 T-FX-03으로 `fx`에서 지운다. 건강은 `fx`에 넣지 않는다. `resendNeeded`의 `fx` JSON은 `{"id":"resend:<client_msg_id>","type":"resendNeeded","receipt":"<SendReceipt>"}`이다. 같은 id가 있으면 다시 만들지 않는다. 코어의 `dropResend` 또는 그 키의 새 `send`가 T-OWN-06을 끝내는 걸음에서 그 행을 지운다. / 예 / INV-10 |
| `T-FX-05` | `T-FX-05` | (없음) → durable(F24 효과) / F24가 효과(`own_published`, `own_failed`, `pending_resolved`, `room_changed`)를 냄 / 그 F24 걸음을 바로 저장(4.4). 효과는 그 걸음의 `fx` 행으로만 코어에 간다. 효과를 낸 F24를 다음 걸음으로 미루지 않는다 / 예 / 4.4 |
| `T-OWN-01` | `T-OWN-01` | (없음) → accepted / 코어 `send` → F18 / 같은 걸음: `own`(3.1의 `queued` 규칙), `mdk/state` / — |
| `T-OWN-02` | `T-OWN-02` | accepted(queued) → accepted(의무 있음) / F27이 의도를 다시 만듦(의무에 `app_event_id`) / `queued` 칸을 지우고 `own.obligation_id`에 그 의무 id, `mdk/state` / 예 |
| `T-OWN-03` | `T-OWN-03` | accepted → published / `own_published` 효과 / 같은 걸음: `own.status`, 그 의무에 F33(T-OBL-13), `mdk/state` / 예 |
| `T-OWN-04` | `T-OWN-04` | accepted → failed / `own_failed` 효과(모든 대상 확정 거절) / `own.status` / 예 |
| `T-OWN-05` | `T-OWN-05` | accepted·published → resend_owed / 내 메시지의 `withdrawn`(`losing_branch`) 효과 / **같은 걸음**에서 `own.status = resend_owed`, 그리고 효과 `resendNeeded`를 `fx`에 저장한다(JSON은 T-FX-06). `sendUpdates`에는 확인 Future가 없다. 행은 T-OWN-06을 끝내는 걸음에서 지우고, 그 전에는 다시 켤 때 다시 넘긴다(H7) / 예 |
| `T-OWN-06` | `T-OWN-06` | resend_owed → resolved / 코어가 `resendNeeded`를 받아 보낼 편지함 규칙(핵심 명세 11.3 `allowed`)으로 다시 판정한 뒤: 허락이면 새 바이트로 `send`(T-OWN-01, 새 `own` 행), 불허면 `dropResend(r)` / 같은 걸음: 옛 `own` status `resolved` / 예. 겉 부분은 앱 내용을 스스로 다시 만들거나 다시 보내지 않는다(H18). (2026-11-20 검토 반영으로 다시 씀) 매물 알림(`offer`, `withdraw`)은 늘 `dropResend`하고, 코어가 빚을 다시 계산해 지금 보내야 할 것을 새 알림 번호·새 키로 `send`한다(핵심 명세 5.4.1 빚, 5.4.2 `resendNeeded` 줄): 받는 사람에서 뺀 일촌이나 거둔 매물이면 새 `withdraw`가, 받는 사람이면 지금 판 `offer`가 나간다. 지운 일촌에게는 아무것도 나가지 않는다. 대화·완료는 `dropResend`하고 그 기록을 `failed`로 둔다(핵심 명세 9.4) |
| `T-OWN-07` | `T-OWN-07` | published → (지움). `resolved`는 T-OWN-06 걸음에서 바로 지움 / 메시지 에포크가 현재 에포크와 같아야만 지운다는 조건은 두지 않는다. 메시지 에포크가 현재보다 오래되었으면, 그 에포크가 갈래 없이 수렴한 뒤에 지운다. 갈래 없이 수렴함은 그 방 lifecycle이 `stable`이고, `meta.stall[room]`과 `meta.refetch[room]`이 없고, 그 `app_event_id`의 `withdrawn`이 없는 것이다. 이 시각은 에포크가 오른 행의 삭제 시각이고, 3.6의 수렴 시간(조용함 1,000 ms, 한 번 최대 5,000 ms)이 아니다. 핵심 규칙 명세 5.4.1이 own 행을 수렴으로 지우는 시점이다. 메시지 에포크가 아직 현재와 같은 행은, lifecycle이 `stable`이고 `meta.stall[room]`과 `meta.refetch[room]`이 없고 그 `app_event_id`의 `withdrawn`이 없는 상태가 연속 3600 s(H10의 재연결 창)일 때 지운다. 그 시계의 조건이 깨지면 다시 센다. 에포크가 오르면 그 행은 3600 s 시계가 아니라 위의 수렴 시각으로 지운다. / `own` 지움 / 예. 문의용 기록은 `own`을 읽지 않는다 |
| `T-OWN-09` | `T-OWN-09` | accepted → (지움) / 코어 `recall(r, keys)`(2026-11-20 검토 반영) → F36 / 같은 걸음: `keys` 가운데 맡긴 의도(`queued`)이거나 그 의무가 아직 어느 대상에도 시도되지 않은 `own` 행과 그 의도·앱 의무를 지우고(F36, FI-9), 그 키를 돌려줄 집합에 넣음. 이미 시도한 의무(노출 가능)는 그대로 두고 돌려주지 않는다. `published`·`failed`·`resolved` 행도 돌려주지 않는다 / 예. 같은 키를 다시 부르면 빈 집합. 방(`mdk/state`)과 `hello` 의무는 건드리지 않는다: 코어는 `hello` 키를 `keys`에 넣지 않는다. 보류 목록을 복구할 수 없으면 저장된 `own`의 `hello` 이외 키를 회수한다. 시작 옵션으로 지정된 일촌과 방에도 이 회수를 첫 연결 전에 적용한다 |
| `T-OWN-08` | `T-OWN-08` | (같은 키) → 그대로 / 코어 `send`의 `OutboxKey`와 같은 `client_msg_id`의 `own` 행이 이미 있음 / 없음. F18을 부르지 않고 그 행의 `receipt`를 `Ok`로 돌려준다 / 예. 코어가 T-OWN-01 저장 뒤 보낼 편지함 항목을 지우기 전에 꺼졌다가 다시 보내도 바이트는 한 번(CP-19, INV-12) |
| `T-KP-01` | `T-KP-01` | 없음 → current / 첫 시작(F07, `slot_d`는 기기마다 새 32바이트) / `mdk/state`, `meta.kp`. `next_refresh_ms` = `now_ms` + U. U는 6×86400 초 이상 7×86400 초 이하에서 고른 균등 난수에 1000을 곱한 값이다(암호 난수). / [규격 foundation/key-packages.md] |
| `T-KP-02` | `T-KP-02` | current → rotation_owed / 내가 초대에 들어간 걸음(F20 성공) 또는 `next_refresh_ms` 지남. 판정은 다시 켤 때만이 아니라 깨움 신호와 타이머(T-TMR-01)마다 한다. 줄 시험: 가상 시계 +7일, 다시 켜지 않음 → 교체 의무가 생김 / `meta.kp.rotation_owed` / 지금 TS 동작(가입 뒤 교체), [MDK runtime.rs KEY_PACKAGE_REFRESH_MIN_SECS 6일 / MAX 7일] |
| `T-KP-03` | `T-KP-03` | rotation_owed → pending(새것), 옛것 current 유지 / F07 새것 / `mdk/state`, `meta.kp.pending_event_id` / [MDK runtime.rs 1722–1740: 수락 0이면 승격 없이 재시도] |
| `T-KP-05` | `T-KP-05` | pending → current(새것) + 옛것 retired / 새것 의무의 첫 수락(F24) → 같은 걸음에서 F08 옛것 / `mdk/state`, `meta.kp`(`current_event_id` = 새것, `pending_event_id` null, `rotation_owed` false, 새 `next_refresh_ms` = 지금 + U. U는 T-KP-01과 같다). 퇴역 시각 = 첫 수락 시각. 옛것의 발행 의무는 수락 여부와 관계없이 F08이 끝냄 / [MDK runtime.rs 1741–1800 `confirmed_at`] |
| `T-KP-04` | `T-KP-04` | retired → 지움 / F09, 퇴역(T-KP-05의 첫 수락 시각) 뒤 24 h 또는 수명 30일 지남 / `mdk/state` / [MDK traits maintenance.rs KEY_PACKAGE_REPLACEMENT_GRACE_SECS = 24 h], [MDK cgka-engine key_package.rs KEY_PACKAGE_LIFETIME_SECS = 30일] |
| `T-RL-01` | `T-RL-01` | owed → published / 첫 시작이나 설정 변경으로 목록 해시(3.1의 정의)가 `meta.relay_lists_hash`와 다름 → F06. 줄 시험: 순서만 바꾼 같은 목록이면 F06을 부르지 않음 / `mdk/state`, 해시 |
| `T-TMR-01` | `T-TMR-01` | idle → armed(t) / 걸음 끝마다 F26 → 가장 이른 `due_in_ms`(방마다, 그리고 `room_id: null`인 방 없는 의무), `meta.kp.next_refresh_ms`, 그리고 정체가 있으면 `meta.stall`의 `first_ms`+60000, `last_refetch_ms`가 있을 때만 `last_refetch_ms`+3600000(없으면 1시간 조건은 이미 지난 것) 중 가장 이른 것(T-IN-10) / F26이 `dirty`면 다음 걸음에 묶음 |
| `T-TMR-02` | `T-TMR-02` | armed → fired / 시각 도달, 또는 깨움 신호(화면 보임, `pageshow`, `online`, 재연결의 EOSE) / — |
| `T-TMR-04` | `T-TMR-04` | 연결 복구 → 대상 깨움 / 중계 서버 하나 이상이 다시 `OPEN`, 또는 `online` → 그 연결의 EOSE를 기다리기 전에 F30 / F30 걸음(`dirty`) 저장, 그 뒤 9단계(3.5)처럼 `due_in_ms` 0 대상에 보냄 |
| `T-TMR-03` | `T-TMR-03` | fired → idle / F27 걸음 끝 / 그 걸음 |

## 모호한 곳과 보수적 선택

| 항목 | 판정 | 선택 | 시험 |
|---|---|---|---|
| 다시 시작 13단계라는 지시와 §3.5의 14단계 | 모호 | 13단계는 타이머까지, 14단계 키 패키지·목록 유지도 빠뜨리지 않는다 | 시작 순서 |
| §3.9(c) 24시간 뒤 같은 커밋 재발행 | 모호·미결 | F31·F32와 퇴역 바이트 복사본을 만들지 않는다. H14와 현 API를 지킨다 | H14 |
| JSON 전용 호출 면에서 StateBlob 바이트 표현 | 모호 | 전송용 JSON에서는 0~255 정수 배열, Dart에서는 Uint8List. 웹 연결에서 이 한 곳을 변환한다 | 경계 왕복 |
| §3.3의 효과 id 중복 제거와 T-FX-03·06 삭제 | 모호 | 살아 있는 fx id만 중복 제거. 재시작 후 다시 나온 효과는 적어도 한 번 전달하며 코어가 app_event_id로 거른다 | H7 |
| T-OWN-06의 새 키 send로 옛 영수증 식별 | 모호 | 포트에 옛 영수증 인자가 없으므로 dropResend로 명시 해결한다. 임의의 다른 resend 행을 해결하지 않는다 | H18 |
| StateBlob 내부 DB와 F28의 정식 snapshot 필드 | 발췌 밖 | 호스트는 봉투만 검증하고 DB·snapshot은 창구 계약으로 둔다. 실제 MLS 동등성은 별도 하니스 검증이다 | 경계 왕복 |
| T-OWN-07의 메시지 에포크·연속 안정 시각 저장 위치 | 모호 | §3.1에 빠진 정보를 선택 칸 `meta.own_epoch`·`meta.own_stable_since`로 저장한다. 예전 행에 에포크가 없으면 임의로 지우지 않는다 | T-OWN-07 |
| T-ROOM-11의 다음 걸음 실행과 재시작 중복 | 모호 | 실제 재초대 반영까지 해당 pending_resolved 효과를 남긴다. 중계 조회를 하는 동안 다른 방의 발행과 수신 확인을 계속한다. 선택 칸 `meta.handled_reinvites`·`meta.reinvite_failed`로 한 번 처리와 실패 건강을 보존한다 | T-ROOM-11 |
| identityUsedElsewhere의 같은 슬롯 시각 비교 | 모호 | F11에는 생성 시각이 없어 `meta.kp.latest_created_at`에 F07의 실제 반환 시각을 저장한다. 이전 행에 시각이 없으면 같은 슬롯의 더 새 것이라고 단정하지 않는다 | recovery_test.dart의 identity check |
| transient의 다음 재시도 시각 저장 위치 | 모호 | `in.retry_ms` 선택 칸에 다음 재시도 시각을 저장한다. tries는 원문대로 넣을 때 0, 여덟 번째 오류에서 park | T-IN-04·05 |
| F14 internal과 H21의 오류 시 F20만 저장 | 모호 | H16을 우선해 메모리 상태를 버린다. 이 경우 accept는 실패를 반환하고 durable inv에서 새 사용자 요청으로 다시 시작한다. 일반 room_busy·transient는 self_update_owed와 F20을 같이 저장한다 | H21 실행 시험 미검증 |
| 같은 시각인 초대·park의 오래된 순서 | 모호 | 시각이 같으면 이벤트 id 오름차순으로 지운다. 임의의 정렬 결과로 새 항목이 먼저 사라지지 않게 한다 | storage_policy_test.dart의 invite cap·park cap |

위 선택 칸은 호스트의 내부 메타데이터이며 창구 JSON이나 코어 포트를 바꾸지 않는다. 정본 반영 여부는 조율자 검토가 필요하다. 전체 완료로 주장하지 않는다.
