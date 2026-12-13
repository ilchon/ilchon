# 0002. Sans-I/O 포트 경계와 웹 어댑터 분리

## 상태

채택. `SignerPort` 추출은 도입 예정이다([roadmap-backlog.md](../roadmap-backlog.md) Gate A-4).

## 맥락

첫 출시는 Flutter 웹이지만 이후 모바일·설치형 앱으로 넓힌다. 시간, 난수, HTTP, 암호화 저장, 메시지 전송은 플랫폼마다 구현이 다르다. 코어가 이런 구현을 직접 부르면 플랫폼을 바꿀 때 규칙 코드까지 고쳐야 하고, 시험에서 시간과 네트워크를 통제할 수 없다. 또 포트 이름에 전송·암호 용어가 들어가면 특정 프로토콜이 코어의 말이 되어 교체가 어려워진다.

## 결정

- 코어는 `packages/ilchon_core/lib/src/application/ports/`의 추상 포트로만 바깥에 닿는다.
  - `Clock`(`now`, `after`), `Entropy`(`bytes`), `HttpPort`, `SecureKv`(`get`, `keys`, `write`), `MessagingNetwork`(방 열기·초대·보내기·`attachInbox` 등), `ProfileVault`, `PrivateRecordStore`, `IdentityDerivation`
  - 1차 출시 이후 확장 경계인 `PushPort`는 `application/ports/push_port.dart`에 있다([0007](0007-blind-push-server-and-web-fallback.md)).
- 바깥 형식의 해석은 I/O 없는 코덱(`application/codecs/`)이 맡고, 유스케이스는 자기가 정의한 추상(`RateSession`, `LnurlJudge`)만 안다.
- 포트의 공개 이름에는 업무의 말("방", "초대", "보냄")만 쓴다. `tool/check_port_words.dart`가 `epoch`, `mls`, `marmot`, `mdk`, `commit`, `welcome`, `keypackage`, `fanout`, `relay`를 막는다(`relay`는 `NetworkStatus`의 멤버에만 허용).
- 웹 구현은 `apps/ilchon_web/lib/adapters/`에 둔다: `WebClock`, `WebEntropy`, `HttpWeb`, `WebHistory`, `WebActivationClock`, `WebProfileLock`, `core_js/`의 `CoreJsSecureKv`·`CoreJsProfileVault`·`CoreJsPrivateRecordStore`·`CoreJsIdentityDerivation`, 전송 연결 `WebDeployNetwork`, `SignerWeb`. JS·Wasm 상호 운용(`dart:js_interop`, `package:web`)은 이 폴더와 `packages/ilchon_mdk_web`에만 있다.
- `MessagingNetwork`의 실제 구현은 `packages/ilchon_marmot_host`의 `MarmotNetwork`이고, 브라우저 쪽 중계 연결·생명주기는 `packages/ilchon_mdk_web`(`WebRelayPool`, `WebHostLifecycle`)이 맡는다. 전송 용어는 이 두 패키지 안에만 있다.
- 구체 구현을 고르는 곳은 `apps/ilchon_web/lib/composition_root.dart`(`runIlchon`, `runDeployIlchon`, `_openWebPorts`)와 `app_composition.dart`(`composeIlchon`, `AppPorts`)뿐이다.
- `SignerWeb`은 아직 포트 없이 `composition_root.dart`가 만들어 `WebDeployNetwork`에 구체 타입으로 넘긴다. `RealCore`에서 서명을 쓰는 유스케이스를 추출할 때 코어에 서명 포트(`SignerPort`, 도입 예정)를 두고 `SignerWeb`이 이를 구현하게 해 의존 역전을 맞춘다.

## 대안 및 근거

| 대안 | 고르지 않은 이유 |
|---|---|
| 코어가 `package:http`·`dart:html`을 직접 쓴다 | 순수 코어([0001](0001-pure-core-and-ast-boundaries.md))가 깨지고 VM 시험이 어려워진다 |
| 플랫폼별 조건부 import로 코어 안에서 분기 | 플랫폼 코드가 코어에 들어오고, 새 플랫폼마다 코어를 고쳐야 한다 |
| 포트에 Marmot/MLS 용어를 그대로 노출 | 전송 프로토콜을 바꾸거나 감쌀 때 유스케이스 이름까지 바뀐다. 업무의 말로 두면 어댑터만 바뀐다 |
| `SignerWeb`을 지금 바로 포트로 만든다 | 서명은 지금 전송 연결 안에서만 쓰이고, 코어 유스케이스는 아직 `RealCore` 안에 있다. 유스케이스를 추출할 때 필요한 모양을 보고 정한다 |

## 결과/트레이드오프

- 유스케이스는 가짜 포트(`ilchon_testkit`)로 시간·네트워크를 통제해 시험한다. 포트 구현은 `ilchon_testkit`의 적합성 시험(`SecureKv` 등)으로 같은 약속을 확인한다.
- 포트 한 겹만큼 코드가 늘고, 포트 계약 문서(`application/ports/README.md`)를 유지해야 한다.
- 포트는 🔴 보호 구역이라 바꾸려면 도메인 변경 리포트가 필요하다. 어댑터는 자유롭게 바꾼다.

## 검증 방법

```sh
bash tool/pinned.sh dart run tool/check_port_words.dart
bash tool/pinned.sh dart run tool/check_arch.dart
pnpm check:flutter
```

`check_arch.dart`는 `ilchon_core`가 웹 라이브러리를 가져오지 않는지, `check_port_words.dart`는 포트 이름을 본다. 웹 어댑터는 `apps/ilchon_web`의 Chrome 시험(`test/test_realtime/`의 `core_js_secure_kv_test.dart`, `deploy_network_test.dart` 등)으로, 전송 호스트는 `ilchon_marmot_host`·`ilchon_mdk_web`의 시험으로 확인한다.
