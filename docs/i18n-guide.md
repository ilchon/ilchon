# 다국어(i18n) 안내

화면 문구는 `packages/ilchon_features`의 ARB 파일에 두고 Flutter `gen-l10n`으로 Dart 코드를 만든다. 한국어·영어·일본어 세 언어를 지원한다.

## 구성

| 경로(`packages/ilchon_features` 기준) | 내용 |
| --- | --- |
| `l10n.yaml` | 생성 설정. `arb-dir: lib/l10n`, 기준 파일 `app_ko.arb`, 출력 `lib/l10n/generated`, `required-resource-attributes: true` |
| `lib/l10n/app_ko.arb` | 기준(template) 문구와 `@<키>` 메타데이터(placeholder 선언 포함) |
| `lib/l10n/app_en.arb` | 영어 문구 |
| `lib/l10n/app_ja.arb` | 일본어 문구 |
| `lib/l10n/generated/app_localizations*.dart` | 생성 코드(`AppLocalizations`). 손으로 고치지 않는다. `deprecated_member_use` 무시 줄은 `l10n.yaml`의 `header`가 넣는다 |

`IlchonShell`은 `IlchonApp.router`에 `AppLocalizations.localizationsDelegates`와 `AppLocalizations.supportedLocales`를 넘긴다. 화면은 다음처럼 문구를 읽는다.

```dart
final l10n = AppLocalizations.of(context)!;
Text(l10n.shellOfflineBanner);
```

## 키 이름

키는 화면 영역 이름으로 시작한다.

| 접두어 | 쓰는 곳 | 예 |
| --- | --- | --- |
| `ui*` | 여러 화면이 함께 쓰는 버튼·동작 | `uiBack`, `uiConfirm` |
| `shell*` | 앱 뼈대, 시작 실패, 오프라인 안내 | `shellOfflineBanner`, `shellStorageDamagedBody` |
| `install*`, `setup*` | 설치 안내, 첫 설정과 복구 | `setupRestoreContinue` |
| `lock*` | 잠금과 해제 | `lockErrStorageDamaged` |
| `board*`, `audience*` | 오퍼 보드와 공개 범위 | `boardPostFailed`, `audienceFailed` |
| `connect*`, `contacts*` | QR 연결과 연락처 | `connectAlreadyBody`, `contactsAddName` |
| `room*` | 거래방, 청구서, 완료 | `roomDoneErrTooMuch` |
| `settings*` | 설정 | `settingsClose` |

- 세 파일에 같은 키를 같은 `{placeholder}`로 둔다.
- 모든 키는 `app_ko.arb`에 `@<키>` 메타데이터를 둔다. placeholder 타입은 여기에서 선언하고, 숫자 서식은 호출하는 쪽에서 끝낸다.
- 오류 문구는 영역 접두어 뒤에 `Err`를 붙인다(`roomDoneErrTooMuch`). 값이 없을 때 문장이 달라지면 키를 나눈다.
- 실패 코드와 화면 문맥에서 키로 가는 대응은 `spec/i18n/failure_keys.tsv`(열: 코드, 문맥, 인자, 열쇠)에 둔다. 기반 작업의 `AppFailureCode.arbKey` 기반 `err*` 키는 통합하는 중이며, 들어오면 이 표와 함께 맞춘다.

## 문구를 코드에 직접 쓰지 않는다

위젯과 화면에는 한국어·영어·일본어 문자열을 직접 쓰지 않는다. 언어를 보고 문구를 고르는 분기도 마찬가지다. 새 문구는 ARB 세 파일에 먼저 넣고 생성된 getter를 부른다. 통화 코드나 `sats`, `BTC` 같은 기호는 문구 안의 일부일 때만 ARB에 들어간다. 앞으로 추가되는 모든 화면과 오류 안내도 `AppLocalizations`로 작성한다.

## 다시 생성하기

`gen-l10n`은 패키지 `pubspec.yaml`에 아래 설정이 있어야 실행된다.

```yaml
flutter:
  generate: true
```

저장소 루트에서 실행한다.

```sh
(cd packages/ilchon_features && bash ../../tool/pinned.sh flutter gen-l10n)
bash tool/pinned.sh dart format packages/ilchon_features/lib/l10n/generated
```

- 번역이 빠졌다는 메시지가 없어야 한다.
- 포맷하기 전에 `flutter pub get`이 끝나 있어야 한다. 그렇지 않으면 포맷터가 루트의 `page_width: 120`을 읽지 못한다.
- ARB와 생성 코드를 같은 커밋에 담는다.

## 검사

`test/l10n/l10n_test.dart`가 다음을 막는다.

- `@@locale`이 파일 이름과 다름
- 세 파일의 키가 다름, 빈 문구
- 키별 `{placeholder}`가 다르거나 `app_ko.arb`의 메타데이터가 빠짐
- `spec/i18n/failure_keys.tsv`의 형식이 틀리거나, 표의 키가 ARB에 없거나 placeholder 타입이 다름
- `AppLocalizations` delegate가 세 언어를 읽고 모든 placeholder를 그리지 못함

번역의 뜻이 맞는지는 이 시험이 보지 않는다.

## 언어를 더할 때

1. `lib/l10n/app_<언어>.arb`를 만들고 `"@@locale"`과 모든 키를 넣는다.
2. 다시 생성해 `AppLocalizations.supportedLocales`에 새 언어가 들어갔는지 확인한다.
3. `test/l10n/l10n_test.dart`의 언어 목록에 새 언어를 더한다.
4. 글꼴과 `IlchonApp`의 Material 기본 문구 delegate가 새 언어를 지원하는지 확인한다.
