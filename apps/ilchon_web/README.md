# ilchon_web

일촌 웹 앱의 진입점입니다. `lib/main.dart`에서 빌드 종류를 읽고
`lib/composition_root.dart`에서 앱을 시작합니다. 현재 앱은 빈 화면을 표시합니다.

이 디렉터리에서 배포용 웹 빌드를 실행합니다.

```sh
bash ../../tool/pinned.sh flutter build web --release --wasm --dart-define=ILCHON_BUILD=deploy
```

`ILCHON_BUILD`는 배포용 `deploy`, 브라우저 시험용 `test`, 로컬 개발용 `dev`를
받습니다. 값을 생략하거나 다른 값을 넘기면 `deploy`가 적용됩니다.

```sh
bash ../../tool/pinned.sh flutter run -d chrome --dart-define=ILCHON_BUILD=dev
```
