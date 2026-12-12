# 시험용 Nostr 중계 서버 (`tool/mdk/relay`)

Node 24에서 동작하는 NIP-01 시험용 Nostr 중계 서버(R1·R2·R3)와 HTTP 장애 주입 제어 포트, 자체 시험(`selftest.mjs`)이다. WebSocket 연결과 프레임 처리는 `ws`를 사용한다.

## 실행 방법

```bash
node tool/mdk/relay/server.mjs [--host 127.0.0.1] [--ports a,b,c] [--ctl d]
```

- 기본값: `--host 127.0.0.1`, `--ports 0,0,0`, `--ctl 0` (포트 0은 OS가 빈 포트를 자동 배정)
- `SIGTERM` 또는 `SIGINT` 수신 시 모든 중계 서버와 제어 서버를 닫고 종료 코드 `0`으로 끝난다.
- 모듈 임포트: `import { startRelays } from './server.mjs'`로 `startRelays({ host, ports, ctl })`를 호출하면 `{ ports: { R1, R2, R3, ctl }, close }`를 반환한다.
- 자체 시험:

```bash
node tool/mdk/relay/selftest.mjs
```

## 출력 첫 줄 형식

R1·R2·R3 중계 서버와 제어 서버가 모두 듣기를 시작하면 표준 출력(stdout)에 실제 바인딩된 포트를 JSON 한 줄로 출력한다.

```json
{"R1":51001,"R2":51002,"R3":51003,"ctl":51004}
```

## 제어 명령 표

`POST http://<host>:<ctl>/ctl` 요청 본문:

```json
{"relay":"R1|R2|R3|all","cmd":"<명령 문자열>"}
```

- 성공: HTTP `200` `{"ok":true}` (명령이 실제로 적용된 뒤 응답)
- 오류(잘못된 JSON, 알 수 없는 relay 또는 명령): HTTP `400` `{"ok":false,"error":"..."}`

| 명령 | 동작 |
|---|---|
| `reset` | 장애 모드를 `normal`로 되돌린다(저장소와 켜짐/꺼짐 상태는 유지). |
| `down` | 듣기 소켓을 닫아 새 연결을 `ECONNREFUSED`로 거절하고, 열린 연결은 닫기 프레임 없이 끊는다(`socket.destroy()`). 저장소는 유지한다. |
| `up` | 같은 포트로 다시 듣기를 시작한다. |
| `silent` | 핸드셰이크는 정상 완료하지만 이후 어떤 프레임도 보내지 않는다(OK·EVENT·EOSE·CLOSED·NOTICE·pong 모두 무시). 받은 EVENT는 저장하지 않고 버린다. |
| `blackhole` | 새 TCP 연결은 받되 업그레이드 요청에 아무 바이트도 응답하지 않고 소켓을 열어 둔다. 기존 웹소켓 연결은 유지한다. |
| `delay <ms>` | 중계 서버가 보내는 모든 프레임을 `<ms>` 밀리초 뒤에 전송한다(한 연결 안의 순서는 유지). 저장 등 동작 자체는 정상과 같다. |
| `reject <접두어>` | 모든 EVENT에 `["OK",id,false,"<접두어>: test"]`를 보내고 저장하지 않는다. |
| `ratelimit <ms>` | 모든 EVENT에 `["OK",id,false,"rate-limited: <ms>"]`를 보내고 저장하지 않는다. |
| `auth` | 모든 EVENT에 `["OK",id,false,"auth-required: test"]`를 보내고 저장하지 않는다(`AUTH` 메시지는 보내지 않음). |
| `duplicate` | 모든 EVENT(새 이벤트 포함)를 정상처럼 저장·전달하고 `["OK",id,true,"duplicate: test"]`를 보낸다. |
| `no-ok` | EVENT를 정상처럼 저장·전달하되 `OK`를 보내지 않는다(REQ 등 다른 응답은 정상). |
| `wipe` | 모드가 아닌 즉시 동작으로 해당 중계 서버의 메모리 저장소를 비운다(장애 모드는 유지). |
| `drop-after-write` | EVENT를 저장·전달한 뒤 `OK` 없이 해당 연결을 닫기 프레임 없이 끊는다(`socket.destroy()`). |
| `closed-req <접두어>` | 모든 REQ에 `["CLOSED",sub,"<접두어>: test"]`만 보내고 구독을 만들지 않는다(EVENT·EOSE 없음). |

## 장애 사례 표 (`selftest.mjs`)

| ID | 제어 명령 | 검증 내용 |
|---|---|---|
| `RF-01` | R1 `down` → `up` | `down` 동안 R1 TCP 연결 `ECONNREFUSED`, `up` 뒤 새 WS EVENT에 `["OK",id,true,""]` |
| `RF-02` | R2 `down` → `up` | `RF-01`과 동일(R2) |
| `RF-03` | R1 `silent` | WS 연결 후 EVENT 전송 시 2초 동안 수신 프레임 0 |
| `RF-04` | R1 `blackhole` | TCP 연결 후 업그레이드 요청 전송 시 2초 동안 응답 바이트 0 |
| `RF-05` | R1 `delay 1500` | EVENT 전송부터 `OK` 수신까지 1500 ms 이상 소요, `OK`는 `true` |
| `RF-06` | R1 `reject blocked` | EVENT에 `["OK",id,false,"blocked: test"]` |
| `RF-07` | R1 `ratelimit 2000` | EVENT에 `["OK",id,false,"rate-limited: 2000"]` |
| `RF-08` | R1 `auth` | EVENT에 `["OK",id,false,"auth-required: test"]` |
| `RF-09` | R1 `duplicate` | 처음 보내는 EVENT에 `["OK",id,true,"duplicate: test"]` |
| `RF-10` | R1 `no-ok` | EVENT 뒤 2초 동안 OK 없음, 새 연결 REQ `{"ids":[id]}`로 저장 확인 및 EOSE 수신 |
| `RF-11` | R1 `wipe` | 정상 저장 확인 후 `wipe`, 새 연결 REQ `{"ids":[id]}`에 EVENT 없이 EOSE만 수신 |
| `RF-12` | all `down` → all `up` | `down` 동안 세 포트 모두 `ECONNREFUSED`, `up` 뒤 세 중계 서버 모두 EVENT에 OK `true` |
| `RF-13` | R1 `drop-after-write` | EVENT 뒤 OK 없이 연결 종료(`close`), 새 연결 REQ `{"ids":[id]}`로 저장 확인 |
| `RF-14` | R1 `closed-req rate-limited` | REQ에 `["CLOSED",sub,"rate-limited: test"]`만 수신하고 EOSE 미수신 |

## 한계

- **서명·ID 해시 미확인**: 이벤트의 필드 형식(`id`, `pubkey`, `created_at`, `kind`, `tags`, `content`, `sig`)만 검사하며, Schnorr 서명 검증이나 SHA-256 이벤트 ID 재계산은 수행하지 않는다.
- **교체·일시·삭제 의미 없음**: 메모리 저장소에 모든 유효 이벤트를 그대로 저장하며, 대체 가능(replaceable)·주소형(addressable) 이벤트 교체, 일시(ephemeral) 이벤트 미저장, 삭제(`kind: 5`) 이벤트 처리는 하지 않는다.
- **NIP-11·NIP-42(`AUTH`) 미지원**: NIP-11 HTTP 정보 문서와 NIP-42 인증 흐름(`AUTH` 챌린지)을 구현하지 않는다.
- **WebSocket 압축 미지원**: `permessage-deflate` 등 WebSocket 확장을 협상하지 않으며, 최대 메시지 크기는 1 MiB로 제한한다.
