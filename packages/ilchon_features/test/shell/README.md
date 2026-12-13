## 설치 판정, 관문, UA 벡터

| 시험 | `display-mode` | `navigator.standalone` | 설치됨 |
| --- | --- | --- | --- |
| INS-01 | `browser` | false | false |
| INS-02 | `browser` | true | true |
| INS-03 | `standalone` | false | true |
| INS-04 | `standalone` | true | true |
| INS-05 | `fullscreen` | false | false |
| INS-06 | `fullscreen` | true | true |
| INS-07 | `minimal-ui` | false | false |
| INS-08 | `minimal-ui` | true | true |

`display-mode`가 `standalone`이거나 `navigator.standalone`이 참이면 설치된 상태다. `fullscreen`만 참인 INS-05의 기대값은 false다.

후속 `spec/vectors/install_ua.json`은 아래 여섯 행을 사용한다. `expect`는 플랫폼이고 `phone`은 폰 관문에서 쓰는 기기 판정이다. UA 값은 판정에 쓰이는 문자열을 그대로 재사용한다. 출처는 ilchon의 `src/screens/shell/device.ts`(MIT, 마지막 변경 `739e5f8`, 2026-11-19)다.

```json
{
  "cases": [
    {"name":"INS-09","ua":"iPhone","touchPoints":0,"standalone":false,"expect":"ios","phone":true},
    {"name":"INS-10","ua":"Android","touchPoints":0,"standalone":false,"expect":"android","phone":true},
    {"name":"INS-11","ua":"Macintosh","touchPoints":5,"standalone":false,"expect":"ios","phone":true},
    {"name":"INS-12","ua":"Macintosh","touchPoints":1,"standalone":false,"expect":"desktop","phone":false},
    {"name":"INS-13","ua":"X11; Linux","touchPoints":5,"standalone":false,"expect":"android","phone":true},
    {"name":"INS-14","ua":"X11; Linux","touchPoints":0,"standalone":false,"expect":"desktop","phone":false}
  ]
}
```

INS-09의 iPad와 iPod 입력은 설치 플랫폼 판정에 쓰이는 문자열을 재사용한다. 출처는 ilchon의 `src/lib/pwa/index.ts`(MIT, 마지막 변경 `739e5f8`, 2026-11-19)다. INS-12는 명세의 Windows 분류도 확인한다.

INS-15는 INS-09와 INS-10의 플랫폼 분류로 설치 안내를 확인한다. INS-16은 `ILCHON_BUILD` 빌드별 덮어쓰기를 확인한다. 배포 빌드는 `ilchon_test`와 쿼리 `p`를 무시하고 설치 상태를 유지하며 잠금을 켠다. 개발 빌드는 관문을 건너뛴다.
