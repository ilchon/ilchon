# 0005. 디자인 토큰·컴포넌트·앱 쉘 캡슐화

## 상태

채택. v9에서는 `ilchon_features`의 `IlchonShell`이 최상위 위젯이고, 웹 앱의 `composeIlchon`이 이를 조립한다.

## 맥락

화면이 늘수록 색·간격·모서리 값을 위젯마다 직접 쓰면 테마를 바꾸거나 접근성 대비를 맞출 때 모든 화면을 고쳐야 한다. 또 웹 앱 진입점이 디자인 컴포넌트를 직접 쓰기 시작하면, 앱 조립 코드에 화면 구성이 섞여 모바일 진입점을 따로 만들 때 화면을 두 번 만들게 된다.

## 결정

- 시각 값은 `packages/ilchon_design/lib/src/tokens/tokens.g.dart`(생성 파일)의 토큰만 쓴다. 테마는 `IlchonTheme`(`ThemeExtension`)으로 읽는다. `tool/arch_rules.dart`의 `designTokenPackages = {'ilchon_design', 'ilchon_features'}`에서 `check_arch.dart`가 토큰 밖 시각 값을 막는다.
- 재사용 위젯(`IlchonButton`, `IlchonCard`, `IlchonDialog`, `IlchonTabBar`, `IlchonTextField` 등)과 페이지 틀(`IlchonApp`, `ScreenPage`, `SheetPage`, `DialogPage`)은 `ilchon_design`에 둔다. `ilchon_design`은 `ilchon_core`를 모른다.
- 화면·ViewModel·앱 쉘은 `ilchon_features`에 둔다. `IlchonShell`(`lib/shell/ilchon_shell.dart`)이 화면이 읽는 provider, `IlchonApp.router`와 `IlchonRouterDelegate`, 현지화(`AppLocalizations`), 잠금 덮개(`LockSession`)를 묶은 최상위 위젯이다. 탭은 `RootTabs`(게시판·일촌·설정)가, 화면 목록은 `navigation/`의 `ScreenTable`과 `route_table.dart`가 맡는다. 공개 이름은 `lib/ilchon_features.dart`에서만 내보낸다.
- `apps/ilchon_web`은 `ilchon_design`에 직접 의존하지 않는다. `packageRules['ilchon_web']`의 `dependencies`는 `flutter`, `ilchon_features`, `ilchon_core`, `ilchon_marmot_host`, `ilchon_mdk_web`, `http`, `web`뿐이다. 웹 앱의 `composeIlchon`(`app_composition.dart`)은 어댑터와 `RealCore`를 조립해 `IlchonShell`에 넘길 뿐이다.
- 내비게이션은 선언형(`Navigator(pages: ...)`, `IlchonRouterDelegate`)으로 하고, 명령형 push/pop과 `showDialog` 등은 `navigationIdentifiers`(`arch:nav-*`)로 막는다. 잠금 해제 화면은 대화 상자를 열어야 하므로 라우터와 따로 둔 잠금 덮개의 `Navigator`를 쓴다.

## 대안 및 근거

| 대안 | 고르지 않은 이유 |
|---|---|
| 앱 패키지가 디자인 컴포넌트를 직접 조합 | 진입점마다 화면 구성을 반복하고, 앱 조립 코드가 비대해진다 |
| Material 테마만 쓰고 토큰 생성 없이 | 디자인 원본과 코드 값이 어긋나도 알 수 없다. 생성 토큰은 원본과 한 번에 맞춘다 |
| 디자인과 기능을 한 패키지에 | 디자인 위젯이 코어 타입을 알게 되고, 디자인 미리보기·골든 시험에 코어가 끌려온다 |

## 결과/트레이드오프

- 새 진입점(모바일, 설치형)은 자기 어댑터와 `IlchonShell` 연결만 만들면 된다.
- 토큰에 없는 값이 필요하면 토큰을 먼저 늘려야 한다.
- `ilchon_features`의 공개 표면을 관리해야 한다. 내보내지 않은 이름은 앱에서 쓸 수 없다.

## 검증 방법

```sh
bash tool/pinned.sh dart run tool/check_arch.dart   # 패키지 의존, 디자인 토큰, arch:nav-* 규칙
pnpm check:flutter                                  # ilchon_design·ilchon_features·apps/ilchon_web 위젯 시험
```

화면 변경은 개발 서버에서 직접 확인한다. 쉘과 내비게이션은 `packages/ilchon_features/test/widgets/shell_widget_test.dart`, `nav_widget_test.dart`, `test/navigation/`이 확인한다.
