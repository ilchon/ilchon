# 디자인 토큰 초기값

저장소 루트에서 다음 명령을 실행한다.

```sh
bash tool/pinned.sh dart run tool/design.dart check --only D-T
bash tool/pinned.sh dart run tool/design.dart seed-compare src/ui/tokens.css
```

`manifest.json`에 모음과 모드별 DTCG 파일이 나열되어 있다.
의미 색상은 숨김 모음 `palette`를 참조한다. 색 비교는 8비트 hex를 사용하며,
글꼴은 CSS 글꼴 목록에 해당 이름이 있는지 확인한다.

`seed-compare`에는 수정한 CSS 복사본의 경로도 넘길 수 있다.
`KNOWN`은 초기값 표에서 승인한 변경을 표시한다. `FAIL` 또는 `MISSING`이
발생하면 종료 코드는 1이다. 마지막 줄에는 CSS에서 센 비교 대상 수가 나온다.
CSS에 대응 변수가 없는 토큰의 초기값은 각 모음 파일에서 확인할 수 있다.
