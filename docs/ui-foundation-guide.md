# UI 기반 가이드

## 디자인 토큰과 테마

화면의 색·간격·모양은 `packages/ilchon_design`의 토큰(`lib/src/tokens/tokens.g.dart`)과 컴포넌트(`IlchonButton`, `IlchonCard`, `IlchonDialog`, `IlchonTabBar`, `IlchonTextField` 등)를 사용한다. 위젯에서는 `IlchonTheme.of(context)`로 현재 테마를 읽는다. `tool/check_arch.dart`의 `rule h`에 따라 위젯 코드에 색상, 간격, 모서리, 글자 크기, 애니메이션 값을 직접 만들지 말고 디자인 시스템의 값을 사용한다.

## 선언형 내비게이션

화면 스택은 `packages/ilchon_features/lib/navigation/`이 상태로 표현한다. `NavController`가 상태를 들고 `nav_reducer.dart`가 전환을 계산하며, `IlchonRouterDelegate`가 `Navigator(pages: ...)`로 페이지 목록을 만든다. 경로와 화면의 대응은 `route_table.dart`, `screen_table.dart`에 모으고 브라우저 기록은 `HistoryPort`(웹 구현 `WebHistory`)로 잇는다. 페이지 모양은 `ilchon_design`의 `ScreenPage`, `SheetPage`, `DialogPage`를 쓴다. `arch:nav-*` 규칙을 지켜 명령형 `Navigator.push`, `PopScope`, Cupertino 라우트를 화면 안에서 쓰지 않는다. 화면 전환은 `NavDispatch`로 요청한다.

## 생명주기와 인터럽트

잠금은 코어의 `LockSession`이 맡고, 자동 잠금 시간은 `RelockDelay`(`IlchonCore.watchRelockDelay()`)로 읽는다. `IlchonShell`은 잠긴 동안 별도 `Navigator`를 쓰는 잠금 덮개(`_LockCover`)를 앱 위에 올려 내용이 보이지 않게 하고, 브라우저가 오프라인이면 `OfflineBanner`를 보여 준다. 잠금 해제된 금고가 다시 잠기거나 지워지면 `reloadWhenVaultCloses`가 페이지를 한 번 새로고침해 메모리에 남은 키와 데이터를 비운다. 다른 탭이 먼저 저장소를 바꿨다면 `SecureKv.write`가 `StorageFailure.reloadRequired`로 실패해 오래된 쓰기가 다른 탭의 변경을 덮어쓰지 않으며, 복구할 수 없는 시작 오류는 `CrashScreen`의 새로고침 버튼으로 안내한다.

## 실패 메시지와 복구

통합 코어의 화면은 `IlchonCore`가 돌려주는 `IlchonFailure`를 화면별 문제 열거형(예: `BoardProblem`)으로 바꾸고 `AppLocalizations`의 문구를 표시한다. 실패 키의 정본은 `spec/i18n/failure_keys.tsv`다. 기반 작업의 `AppFailureCode`·`policyFor`·`presentFailure`(분류, 심각도, 복구 액션, 재시도 정책)는 통합하는 중이며, 들어오면 화면별 매핑을 이 경로로 모은다. 어느 경로든 로그 문자열에는 실패 코드만 남기고 사용자가 입력한 값이나 금액은 포함하지 않는다.

## Provider와 화면 모델 연결

화면 상태와 동작은 `ChangeNotifier` 기반 ViewModel에 두고, 화면 하위 트리에 `ChangeNotifierProvider`로 제공한다. `IlchonShell`이 `IlchonCore`를 provider로 내려 주고, ViewModel은 코어의 `ViewStream`(`current`와 `changes`)을 구독한다. 위젯은 `context.watch`로 상태를 그리고 `context.read`로 사용자 동작을 전달한다.

```dart
ChangeNotifierProvider(
  create: (context) => BoardViewModel(
    core: context.read<IlchonCore>(),
    focus: context.read<PeerFocus>(),
    dispatch: dispatch,
  ),
  child: const _BoardView(),
)
```
