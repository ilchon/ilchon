# Flutter 웹 화면 시험

검증 흐름: 실제 Flutter 웹 시작 화면 → 12단어 확인 → PIN → 게시판·일촌·매물·거래방 → 새로 고침/탭 강제 종료 → 같은 프로필 잠금 해제.

```bash
pnpm install --frozen-lockfile
npx playwright test -c tool/e2e_web/playwright.config.ts
node --test tool/e2e_web/runtime.test.mjs
node --test --test-concurrency=2 tool/e2e_web/measurement.test.mjs
npx tsc -p tool/e2e_web/tsconfig.json
```

기존 `@playwright/test`, `vite`, `tsx`와 Node 24 내장 HTTP/WebSocket을 사용한다. 기본 브라우저는 Chromium이다.

## WebKit에서 첫 거래와 업데이트 확인

Flutter 작업 공간의 의존성과 Playwright용 WebKit이 준비된 환경에서 저장소 루트에서 실행한다. `MDK_FACADE_DIST`는 빌드한 [통신 모듈](https://github.com/ilchon/ilchon-mdk-wasm)의 `release/`를 담은 디렉터리다.

```bash
E2E_CORE=real E2E_BROWSER=webkit MDK_FACADE_DIST=../ilchon-mdk-wasm/dist \
  pnpm exec playwright test -c tool/e2e_web/playwright.config.ts --grep 'R1 '

E2E_CORE=real E2E_BROWSER=webkit E2E_BUILD_V2=1 MDK_FACADE_DIST=../ilchon-mdk-wasm/dist \
  pnpm exec playwright test -c tool/e2e_web/playwright.config.ts --grep 'R2 |R3 '
```

R1은 두 프로필의 상호 등록, 매물 수신, 대화, 받을 곳의 금액과 복사한 주소, 양쪽 완료 표시를 확인한다. Chromium과 WebKit 모두 한 프로필씩 키보드 초점 순서로 이름 칸을 선택하고, 입력값을 확인한 다음 저장한다. 서비스 워커가 페이지를 제어한 뒤에도 같은 시험 시세가 적용되도록 지정된 시세 조회에만 고정 응답을 사용한다.

WebKit 실행은 단계별 JSON을 기록하며 화면 캡처와 접근성 트리 본문을 남기지 않는다. Chromium의 개발자 도구 프로토콜을 쓰는 강제 종료와 사이트 데이터 초기화는 Chromium에서 별도로 확인한다. 실제 iPhone 설치와 카메라 동작은 기기에서 확인한다.

## 실행과 증거

출시 시나리오 전체는 `bash tool/remote/e2e_flutter.sh`로 실행한다. 배포 앱의 등록·거래, 중계 장애, 저장 업데이트와 중단, 백업 복구, 연속 전송을 실행하고 선택한 시험을 하나라도 건너뛰면 실패한다. 중계 서버와 프로필은 이번 실행에서만 사용한다. `E2E_WASM=1`을 주면 같은 시나리오에서 Wasm 빌드를 사용한다.

기본 실행은 워커 하나를 사용한다. 전체 시험에서 `E2E_SHARDS=2`를 주면 R1~R6을 첫 환경에, R7과 장애·성능 시험을 두 번째 환경에 배정한다. 두 환경은 각자의 Dart 작업 경로, 브라우저, 중계, 빌드 출력, 증빙을 사용한다. 첫 환경의 기본 앱 빌드가 끝나면 두 번째 환경이 시작할 수 있다. `E2E_ADMIT_SECOND`에 실행 파일을 지정했을 때 그 파일이 실패하면 첫 환경이 종료된 뒤 두 번째 환경을 실행한다. Playwright 결과를 병합한 뒤 18건과 R5의 세 중단 지점이 각각 한 번씩 통과했는지 판정한다. 실행별 증빙은 `A/`, `B/`에, 병합 요약은 같은 상위 디렉터리의 `summary.json`에 둔다.

자동 실행은 기존 Vite 설정으로 `core_js.js`를 준비한 후 앱 패키지의 고정 Flutter로 웹을 빌드한다. 기본 실행은 `ILCHON_BUILD=test`를 정의한다. `E2E_CORE=real`에서는 배포용 빌드 경로가 `MDK_FACADE_DIST`의 release 자산과 서비스 워커를 생성 결과에 넣는다. `MDK_FACADE_DIST`를 생략하면 `~/ilchon-mdk-wasm/dist`를 읽는다.

정적 HTTP와 시험 중계의 포트는 모두 운영체제가 할당한다. 배포 어댑터는 `ILCHON_TEST_RELAYS`로 현재 세션의 MDK 쓰기·조회 중계를 선택한다. 화면 시험은 브라우저의 WebSocket 연결을 그 세션의 시험 중계로 제한한다. 백업은 고정 주소 세 곳의 연결을 세 로컬 중계로 전달하며 네 번째 주소는 닫는다. DemoCore는 중계에 연결하지 않는다.

기본 산출물은 `~/e2e-evidence/<UTC-실행ID>/`. `E2E_EVIDENCE_ROOT`로 경로를 바꿀 수 있다. Playwright는 한 worker·재시도 0회로 실행하며 각 시험은 새 BrowserContext를 쓴다. 한 시험의 A/B 프로필은 각각 IndexedDB·쿠키·localStorage가 분리된 별개 context다. 새로 고침과 CDP Page.crash 뒤 재개는 같은 context 안에서 한다.

| 파일 | 근거 |
|---|---|
| session.json | 빌드 인자, 임시 URL·중계 포트, 종료 상태 |
| flutter-build.log, core-js-build.log | 실제 빌드 결과 |
| summary.json | 시험별 결과·건너뜀 사유·R1–R7 및 장애 plan |
| playwright/*/steps/<프로필>/*.png | 단계별 실제 화면 |
| 같은 경로의 *.aria.txt, *.json | ARIA 스냅샷, URL·뷰포트·중계 계수 |
| console.jsonl | 해당 프로필 모든 탭의 콘솔·페이지 오류 |
| relay-events.json | cleanup 직전 중계별 distinct accepted event 수 |
| playwright/*/MEASURE-60.json, MEASURE-KILL19.json | 기대·실제 화면 순서, 줄 수·누락·중복·미지정 글, 발행·보관 사건 ID, 강제 종료 대상·시각·재개 결과 |

중계 계수는 `REQ {}`의 EVENT를 id로 세고 EOSE로 완료를 확인한다. 서버가 받아 보관한 서로 다른 사건의 수이며, 거절·중복 제출 시도 횟수는 포함하지 않는다. 조회 불능이면 0으로 만들지 않고 `available:false, acceptedUniqueEvents:null`로 기록한다. Demo 실행의 0은 정상이며 통신 입증은 아니다. 증거는 일회용 시험 키 화면을 포함하므로 공개하지 않는다.

## 수동 세션

```bash
E2E_EVIDENCE_ROOT=/tmp/e2e-evidence node tool/e2e_web/launch.mjs
node --import tsx tool/e2e_web/manage.mjs doctor <출력된-session.json>
E2E_SESSION=<출력된-session.json> npx playwright test -c tool/e2e_web/playwright.config.ts --grep DEMO-INSTALL
node tool/e2e_web/manage.mjs evidence <출력된-session.json>
node tool/e2e_web/manage.mjs cleanup <출력된-session.json>
```

`E2E_SESSION`으로 연결한 서버는 명시적으로 cleanup한다. 자동 launch는 시험 종료 시 정리한다. 증거는 삭제하지 않는다. 장애 제어 예: `node tool/e2e_web/manage.mjs relay <session.json> 'delay 800' R1`. `down/up/reset/silent`도 같은 인터페이스다. home relayctl은 호출하지 않는다.

공유 SDK와 설치된 의존성을 사용한다. 브라우저 경로를 지정할 때는 `E2E_CHROME=~/bin/chrome-test`, 로컬 주소의 프록시 우회에는 `NO_PROXY=localhost,127.0.0.1,::1`과 `no_proxy=localhost,127.0.0.1,::1`을 설정한다.

시험 중에는 앱과 같은 출처가 아닌 요청을 모두 막으므로 Flutter의 글꼴 CDN 요청도 막힌다. `E2E_FALLBACK_FONT`에 설치된 로컬 글꼴 파일을 지정하면 Chromium에서 Flutter의 CDN 대체 글꼴 요청에 그 파일을 사용한다. 앱에 포함된 글꼴과 응용 프로그램의 런타임 오류 판정은 그대로 적용된다. 이 설정을 사용한 화면은 실기기의 글꼴 모양을 확인하는 근거로 삼을 수 없다.

## 시나리오와 현재 한계

| 표지 | 검증 범위 |
|---|---|
| DEMO-INSTALL | 12단어 확인 전 진행 방지, PIN 설치 |
| DEMO-PROFILES | 두 프로필 분리, 코드 복사·텍스트 등록·이름 지정, 서로 다른 PIN |
| DEMO-TRADE | Demo 받는 일촌·매물·받은 목록·대화·받을 곳 패널·완료 |
| FAULT-RESTART | 새로 고침·실제 탭 crash 뒤 PIN 유지 |
| DEMO-RESTORE | 잠금 화면의 실제 금고 초기화와 화면에서 복사한 12단어로 새 PIN 설치 |
| FAULT-TABS | 같은 프로필의 두 번째 탭 차단과 첫 탭 종료 후 재개 |
| R1–R7 | 실통신·업데이트·형식 옮기기·통로 재개·원격 백업 관문 |
| FAULT-RELAY/SLOW/ORDER/DUPLICATE | 중계 단절·지연·사건 역순·같은 EVENT 재전달 관문 |
| MEASURE-60 | 두 프로필이 번갈아 60통, 화면 양쪽 60줄·순서·중복 0, 양쪽 각 30통의 앱·발행·상대 수신 ID와 전체 kind 445 중계 보관 대조. 채팅 외 유형과 유형을 확인할 수 없는 ID는 별도 기록 |
| MEASURE-KILL19 | 전송 중 실제 EVENT 보류 → 송신/수신 교대 19회 CDP Page.crash → 같은 context 재개 → 양쪽 19줄·잃음 0·중복 0 |
| DEMO-PREFIX | 기본 실행에서는 건너뜀. 별도 선택으로 실제 코어 시나리오 공통 전반부와 화면 순서 수집기를 데모에서 검증 |

기본 실행에서 실제 코어 시나리오는 `real-core 필요`로 건너뛴다. 같은 프로필 두 탭 차단은 기본 실행에서도 확인한다. 실제 코어에서 R1은 두 프로필의 첫 PIN 설치, kind 450 서명 수와 양쪽의 연결 과정에 오간 사건 ID를 기록한다. 양쪽 연결을 관찰한 뒤 각각 이름을 저장한다. 받은 매물의 구매/판매는 `acceptReceived`가 같은 매물에 속한 별도 ARIA 버튼으로 찾는다. 설정 화면의 DemoCore.resetAll은 아무것도 지우지 않으므로 복구 시험은 실제 금고를 지우는 잠금 화면 경로를 쓴다. DemoCore의 신원·일촌·매물은 새로 열 때 씨앗 데이터로 돌아온다.

`E2E_CORE=real`로 배포 빌드와 실제 코어 시나리오를 선택한다. `E2E_WEB_ROOT=<실제-코어-판1>`을 함께 주면 판 1은 제공된 정적 폴더에서 서비스한다. 외부 판 1과 판 2는 `session.json`의 시험 중계 주소를 사용하도록 준비해야 한다. `.mdk-conformance-build.json` 표식이 있는 적합성 시험 빌드는 출시 시나리오 시작 전에 거절한다. 중계·HTTP는 일회용 로컬 시험 프로세스이며 자동 실행 종료 시 정리한다.

## 판 2와 프로필별 업데이트

`launch.mjs`와 자동 setup은 같은 옵션을 사용한다.

```bash
# 현재 체크아웃의 같은 Flutter 소스에서 번호 2를 다시 컴파일한다.
E2E_CORE=real E2E_BUILD_V2=1 \
  npx playwright test -c tool/e2e_web/playwright.config.ts --workers=1 --grep 'R2|R3'

# 동일 소스에서 만든 외부 판 2를 쓰는 경우
E2E_CORE=real E2E_WEB_ROOT=/tmp/real-v1 E2E_WEB_ROOT_V2=/tmp/real-v2 \
  npx playwright test -c tool/e2e_web/playwright.config.ts --workers=1 --grep 'R2|R3'

# 데모에서 공통 전반부만 실행
E2E_DEMO_PREFIX=1 npx playwright test -c tool/e2e_web/playwright.config.ts --workers=1 --grep DEMO-PREFIX
```

`E2E_BUILD_V2=1`은 같은 코어를 `--build-number=2`로 다시 컴파일한다. 증거에 `build-v2`, `flutter-v2-build.log`, `session.json`의 `buildArgsV2`가 남는다. `E2E_WEB_ROOT_V2`와 동시에 지정하면 오류다.

Chromium의 `/__e2e/build`는 프로필별 HttpOnly 시험 쿠키를 발급한다. WebKit에서는 서비스 워커 갱신 요청에 쿠키가 빠질 수 있어 A와 B를 별도 포트에 두고 서버가 해당 출처의 판을 선택한다. `session.json`의 `deviceAURL`은 A, `baseURL`은 B의 주소다. 시험 시작마다 두 주소를 판 1로 초기화한다. 수동 세션으로 WebKit을 실행할 때도 서버를 띄우는 명령에 `E2E_BROWSER=webkit`을 지정한다.

각 프로필은 갱신 전후 같은 출처와 앱 저장소를 사용한다. WebKit에서는 잠금 해제 후에도 저장 작업이 이어질 수 있다. 갱신 전과 후에 각각 최대 15초 안에 모든 저장소의 항목 수가 3초 동안 그대로인 시점을 관찰한다. 안정되지 않거나 두 결과가 판별 기준에 맞지 않으면 실패한다. R2는 A만, R3은 이어서 B도 갱신한다. 새 문서 응답과 서비스 워커의 활성 버전·해시가 바뀌는지 확인하고, 실제 연결용 QR에서 얻은 공개키의 해시와 일촌 수, 브라우저 저장소의 키 수, 저장소 지우기 호출 수를 비교한다. 금고 재료와 저장 레코드 값은 수집하지 않는다.

`E2E_BUILD_SCHEMA_V2=1`은 형식 2와 중단 관찰자를 포함한 별도 시험 진입점으로 빌드한다. R4는 A와 B를 차례로 옮겨 신원·일촌 및 암호화 저장 키를 확인한다. R5는 사본 저장 뒤, 새 값 저장 뒤, 사본 제거 직전의 각 경계에서 탭을 강제 종료하고 동일한 프로필의 잠금을 풀어 이전을 끝낸다. 배포 진입점은 공개 형식 1을 사용한다.

R6은 `E2E_BUILD_CHANNEL_RESET=1`로 통로 재개 시험 빌드를 추가한다. 외부 시험 빌드를 쓸 때는 `E2E_WEB_ROOT_CHANNEL_RESET`으로 지정한다. A만 이 빌드로 다시 열어 저장된 방을 지운 뒤, 다음 문서 요청부터 판 1을 받도록 설정한다. R7은 화면의 백업 발견을 확인하고 CDP로 해당 출처의 사이트 데이터를 지운다. 복구 후 B·C를 모두 제외한 상태에서 매물이 발신되지 않는지 확인한 뒤 B만 다시 포함한다.

## 프레임 장애와 측정

조작기는 프로필의 첫 페이지를 열기 전에 `routeWebSocket`을 등록한다. ORDER는 앱이 실제로 받은 EVENT를 보류해 역순 전달하고 EOSE를 나중에 보낸다. DUPLICATE는 같은 수신 EVENT를 두 번 전달하며 OK·EOSE는 복제하지 않는다. runtime.test.mjs는 별도의 합성 fixture로 Chromium 라우팅과 세션 밖 WebSocket 차단을 검증한다.

MEASURE-KILL19는 A의 발행 프레임을 보류하고 로컬 줄·보내는 중·실제 발행을 확인한 뒤 홀수 회 A(송신), 짝수 회 B(수신)를 종료한다. 송신 종료 때 보류 프레임은 버리고 앱의 영속 outbox 재시도만 기다린다. 수신 종료 때는 원래 A 연결로 원본 프레임을 내보내고 B의 따라잡기를 기다린다. 완료된 19회와 최종 전체 화면을 모두 검사한다. 중간 실패 때도 `completed:false`, 실제 crash 수, 부분 화면 결과를 저장한다. 읽지 못한 프로필의 부분 화면 결과는 `null`이다.

Flutter의 역순 가상 목록은 측정할 때만 뷰포트를 390×12000으로 늘려 전체 ARIA 줄을 읽고 화면의 y 순서로 정렬한다. 전체 화면 증거를 남긴 뒤 390×844로 돌아온다. 실제 코어 미선택으로 건너뛴 측정은 summary.json의 사유만 남으며 측정 JSON을 만들지 않는다. 이 시험은 실기기 iOS/Android 출시 검증을 대신하지 않는다.
