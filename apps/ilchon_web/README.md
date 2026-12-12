# ilchon_web

일촌 웹 앱의 진입점입니다. `lib/main.dart`에서 빌드 종류를 읽고
`lib/composition_root.dart`에서 앱을 시작합니다.

저장소 루트에서 `pnpm build:core-js:web`을 실행한 뒤 이 디렉터리에서
배포용 웹 빌드를 실행합니다. `MDK_FACADE_DIST` 아래 `release/`에
`ilchon_mdk_wasm.js`와 `ilchon_mdk_wasm_bg.wasm`이 있어야 합니다.

```sh
env NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1 \
  MDK_FACADE_DIST="$HOME/ilchon-mdk-wasm/dist" \
  bash ../../tool/pinned.sh flutter build web --release --wasm --no-pub \
    --no-web-resources-cdn --web-content-hash --dart-define=ILCHON_BUILD=deploy
```

배포용 빌드는 `build/web/`에 설치 매니페스트, `sw.js`, Pages 응답 헤더를
만듭니다. `sw.js`는 앱을 처음 그린 뒤 등록하며, MDK 파일은 앱이 처음 요청할
때 보관합니다. `--output`으로 출력 경로를 바꿀 수 있습니다.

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
