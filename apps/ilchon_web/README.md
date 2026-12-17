# ilchon_web

일촌 웹 앱의 진입점입니다. `lib/main.dart`에서 빌드 종류를 읽고
`lib/composition_root.dart`에서 앱을 시작합니다.

## 로고와 아이콘

웹 빌드는 [`web/brand/`](web/brand/)의 이미지 파일을 `/brand/`로 제공합니다.
워드마크의 `i` 점과 설치 아이콘에는 같은 사탕을 씁니다.

| 사용처 | 파일과 규격 |
| --- | --- |
| 워드마크 | [기본 SVG](web/brand/ilchon-wordmark.svg) · [어두운 배경용 SVG](web/brand/ilchon-wordmark-inverse.svg) · [먹색 단색 SVG](web/brand/ilchon-wordmark-monochrome.svg) · [흰색 단색 SVG](web/brand/ilchon-wordmark-monochrome-inverse.svg) |
| 투명 PNG 워드마크 | [기본 1200px](web/brand/ilchon-wordmark-1200.png) · [어두운 배경용 1200px](web/brand/ilchon-wordmark-inverse-1200.png) |
| 사탕 심볼 | [컬러 SVG](web/brand/ilchon-mark.svg) · [투명 PNG 512px](web/brand/ilchon-mark-512.png) · [먹색 단색 SVG](web/brand/ilchon-mark-monochrome.svg) · [흰색 단색 SVG](web/brand/ilchon-mark-monochrome-inverse.svg) |
| 브라우저 탭 | [심볼 SVG](web/brand/ilchon-mark.svg) · [ICO 16·32·48px](web/favicon.ico) |
| 웹 앱 설치 | [일반 192px](web/icons/icon-192.png) · [일반 512px](web/icons/icon-512.png) · [마스크용 512px](web/icons/icon-maskable-512.png) · [iOS 홈 화면 180px](web/icons/apple-touch-icon.png) |
| 앱 아이콘 원본 | [흰 바탕 SVG](web/brand/ilchon-app-icon.svg) · [흰 바탕 PNG 1024px](web/brand/ilchon-app-icon-1024.png) · [투명 전경 PNG 1024px](web/brand/ilchon-app-icon-foreground-1024.png) |
| Android 적응형 아이콘 | [투명 전경](web/brand/ilchon-android-adaptive-foreground-432.png) · [단색 테마 레이어](web/brand/ilchon-android-adaptive-monochrome-432.png), 각각 432px(108dp의 4배)이고 배경색은 `#FFFFFF` |
| 사이트 링크 공유 | [1200×630 PNG](web/brand/ilchon-social-1200x630.png) |

흰 바탕의 설치 이미지는 모서리까지 채운 정사각형입니다. 홈 화면의 둥근
모서리는 기기가 적용합니다. PWA 마스크용 이미지와 Android 적응형 전경은
원형 안전 영역에 사탕 전체가 들어가도록 여백을 더 뒀습니다.

### 최소 크기와 주변 여백

크기는 화면에 표시되는 이미지 상자의 CSS 픽셀 기준입니다. Flutter에서는
논리 픽셀로 같은 값을 씁니다.

| 자산 | 화면 표시 기준 | 적용 |
| --- | --- | --- |
| 워드마크 | 너비 **128px** 이상, 높이 약 **36px** | 글자와 `i` 위의 사탕 형태를 함께 읽는 기준입니다. 사탕 안쪽 곡선까지 보여주려면 너비 **224px** 이상을 씁니다. |
| 단독 사탕 심볼 | **32×32px** 이상 | 워드마크에 필요한 공간이 부족한 화면이나 버튼에 씁니다. 먹색 테두리와 바탕색이 겹치면 흰색 단색 SVG를 사용합니다. |
| 파비콘 | **16×16px** | 브라우저 탭에서 사탕의 바깥 형태를 알아볼 수 있는 예외 크기입니다. |

사탕 몸통의 둥근 테두리 지름을 기준으로, 로고의 보이는 가장자리에서
가까운 글자·아이콘·화면 경계까지 네 방향 모두 **그 지름의 절반 이상**을
비웁니다. 너비 128px 워드마크의 경우 약 **5px**, 32px 심볼은 약 **8px**입니다.
홈 화면의 설치 아이콘에는 위의 마스크용 여백을 적용한 파일을 사용합니다.

## 배포용 웹 빌드

출시 후보는 `mdk/facade.lock`에 기록한 `browser-session` 빌드를 씁니다.
이 파일의 `source_commit`은 [일촌 MDK 모듈](https://github.com/ilchon/ilchon-mdk-wasm)의
커밋이고 `mdk_commit`은 원본 MDK의 커밋입니다. CI는 `info_sha256`으로 저장된
빌드를 찾아 세 파일의 해시와 두 커밋, 저장 형식, API 버전, 기능 목록을 검증합니다.
파일이 없거나 검증에 실패하면 고정된 소스로 다시 빌드해 같은 기준으로 확인합니다.
검증을 통과한 파일로 매번 모듈과 브라우저 시험을 실행합니다.

`MDK_FACADE_DIST` 아래 `release/`에 `info.json`, `ilchon_mdk_wasm.js`,
`ilchon_mdk_wasm_bg.wasm`이 있어야 합니다. 저장소 루트에서 아래 명령으로
버전과 파일 해시를 확인합니다. 올바른 경로를 지정하고 검사가 통과해야 합니다.

```sh
export MDK_FACADE_DIST="$HOME/ilchon-mdk-wasm/dist"
node tool/mdk/facade_pin.mjs verify-release && pnpm build:core-js:web
```

이어서 이 디렉터리에서 빌드합니다. `tool/pinned.sh`만 실행하면 모듈 해시를
고정값과 대조하지 않습니다. 직접 연결 기능이 없는 모듈도 기존 프로필과의
호환성 시험에 사용할 수 있으므로 출시 전에는 꼭 위 검사를 거칩니다.

```sh
env NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1 \
  bash ../../tool/pinned.sh flutter build web --release --wasm --no-pub \
    --no-web-resources-cdn --web-content-hash --dart-define=ILCHON_BUILD=deploy
```

배포용 빌드는 `build/web/`에 설치 매니페스트, `sw.js`, Pages 응답 헤더를
만듭니다. `sw.js`는 앱을 처음 그린 뒤 등록하며, MDK 파일은 앱이 처음 요청할
때 보관합니다. `--output`으로 출력 경로를 바꿀 수 있습니다. 또한 `tool/pinned.sh`는
배포 웹 빌드 시 `apps/ilchon_web/pubspec.yaml`의 버전과 짧은 Git 커밋을
`ILCHON_VERSION`·`ILCHON_COMMIT`으로 자동 주입하며, `--dart-define`으로
직접 넘기면 그 값을 유지합니다.

설치 안내의 시험용 설정은 개발·시험 진입점에서만 읽습니다. 저장소 루트에서
아래 명령을 실행하면 배포용 웹 앱을 빌드하고 통신 부품을 포함한 전체 출력에서
개발용 설정과 시험 중계 표시를 확인합니다. 이미 만든 출력은 두 번째 명령으로
검사할 수 있습니다.

```sh
node tool/mdk/facade_pin.mjs verify-release && pnpm check:web-build
bash tool/pinned.sh dart run tool/check_web_build.dart apps/ilchon_web/build/web
```

시험용 `conformance/`까지 함께 확인하려면 저장소 루트에서
`node tool/mdk/facade_pin.mjs verify`를 실행합니다. 검증 도구의 회귀 시험은
`node --test tool/mdk/facade_pin.test.mjs`입니다.

릴리스 파일만 내려받아 `ilchon_mdk_web`의 실제 서명 시험을 실행할 때는
`MDK_TEST_SIGNER`에 로컬에서 빌드한 `test_signer` 실행 파일 경로를 지정합니다.
이 도구는 공유하는 브라우저 파일에 포함되지 않습니다.

이전 저장 파일과 실제 Wasm을 함께 시험할 때는 앱 디렉터리에서 아래 명령을
실행합니다. 입력은 수신 확인을 마친 행이 있는 시험용 B 프로필의 압축 파일입니다.
실제 사용자 자료는 사용하지 않습니다.

```sh
MDK_FACADE_DIST="$MDK_FACADE_DIST/conformance" \
  MDK_TEST_SIGNER="$HOME/ilchon-mdk-wasm/target/debug/examples/test_signer" \
  MC21_RECLAIM_DRIVER="$HOME/ilchon-mdk-wasm/tests/reclaim_image.mjs" \
  MDK_LEGACY_SESSION_GZIP=/path/to/B-1000.sqlite.gz \
  bash ../../tool/pinned.sh flutter test --no-pub test_facade/session_image_facade_test.dart
```

`web:no-dev-markers`와 `web:no-test-relays`가 모두 통과해야 종료 코드가 0입니다.
표시가 발견되면 해당 파일 경로를 표준 오류로 출력하고 1로 종료합니다.
출력 폴더가 비었거나 읽을 수 없으면 2로 종료합니다. 문자열 검사는 라이브러리
내부도 포함하므로, 검출 결과만으로 앱의 실행 동작을 판단할 수 없습니다.

배포 빌드 후 아래 명령으로
앱의 JavaScript와 Wasm 양쪽에 시험용 문자열이 남지 않았는지 확인합니다.
이 검사는 앱 진입점만 대상으로 하며 별도 통신 부품의 검증은 포함하지 않습니다.

```sh
node --input-type=module <<'JS'
import { readdirSync, readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
const files = readdirSync('build/web');
for (const extension of ['js', 'wasm']) {
  const matches = files.filter(name => /^main\.dart\.[0-9a-f]+\.(?:js|wasm)$/.test(name) && name.endsWith('.' + extension));
  assert.equal(matches.length, 1, extension);
  const bytes = readFileSync('build/web/' + matches[0]);
  for (const marker of ['ilchon_test', 'nolock', 'NoLock', '__ilchonTest', 'ILCHON_BUILD=dev']) {
    for (const encoding of ['utf8', 'utf16le']) {
      assert(!bytes.includes(Buffer.from(marker, encoding)), matches[0] + ' ' + marker);
    }
  }
}
JS
```

배포용 빌드는 Flutter 3.50에 고정된 Noto 대체 글꼴 묶음을 처음 한 번 받아
SHA-256을 확인합니다. `curl`, `shasum`, `unzip`을 사용하며, ZIP은
`${XDG_CACHE_HOME:-$HOME/.cache}/ilchon/flutter-fallback-fonts/`에 둡니다.
앱은 필요한 글꼴 조각만 자기 출처의 `/fonts/fallback/`에서 받습니다. 같은
경로의 `LICENSE.txt`에 SIL Open Font License가 있습니다.

서비스 워커를 끌 때는 배포용 출력 폴더의 `sw.js`를 저장소의
`tool/sw_disable.js`로 교체한 판을 사용합니다. 같은 `/sw.js` 주소에서 이 판이
활성화되면 일촌의 보관함과 서비스 워커 등록이 지워집니다. 다시 켤 때는 일반
배포 명령으로 만든 `sw.js`를 사용합니다.

`ILCHON_BUILD`는 배포용 `deploy`, 브라우저 시험용 `test`, 로컬 개발용 `dev`를
받습니다. 값을 생략하거나 다른 값을 넘기면 `deploy`가 적용됩니다.

```sh
bash ../../tool/pinned.sh flutter run -d chrome --dart-define=ILCHON_BUILD=dev
```

브라우저 배포 합성 시험은 루트의 `pnpm build:core-js`로 만든 `test/core_js.js`와
같은 `release/` 산출물을 사용합니다. `pnpm check:flutter`는 `MDK_FACADE_DIST`(없으면
`~/ilchon-mdk-wasm/dist`)에서 `test/mdk/`로 복사한 뒤 실행합니다. 따로 돌릴 때는 앱
디렉터리에서 다음과 같이 실행합니다.

```sh
export MDK_FACADE_DIST="$HOME/ilchon-mdk-wasm/dist"
mkdir -p test/mdk
cp "$MDK_FACADE_DIST/release/ilchon_mdk_wasm.js" \
   "$MDK_FACADE_DIST/release/ilchon_mdk_wasm_bg.wasm" test/mdk/
env NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1 \
  bash ../../tool/pinned.sh flutter test --no-pub --concurrency=1 \
    test/test_realtime/deploy_mdk_test.dart --platform chrome
```
