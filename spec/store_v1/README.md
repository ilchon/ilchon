# 공개 저장 형식 1 표본

`store_v1.json`은 저장 키를 변경하지 않는 호환 기준선이다. 각 값은 해당 키에 넘기는 바이트의 패딩 없는 base64url이다. 신원·일촌 두 명·삭제함·등록 기록·매물·거래방·설정·모든 `StoredKey` 종류와 `mdk/state`, `mdk/state.prev`, `mdk/wtoken`, 메타 세 종류를 포함한다. 모두 공개 시험 자료이며 실제 사용자 자료가 아니다.

표본 파일 전체 바이트의 SHA-256은 `1ff615cde889f754a71e642d1f7258fb448342a3147e2df8e098fa8c0d4932e9`이다. Dart와 TypeScript 시험이 각각 이 값을 고정한다. 키 이름뿐 아니라 값·순서·공백 변경도 실패한다. 이후 형식은 이 파일을 고치지 않고 새 표본과 앞으로만 가는 이전을 추가한다. 기존 작은 Dart 표본과 레코드 골든 시험도 유지한다.

`store_v2.json`은 형식 번호만 2인 미래 형식 시험 자료다. 형식 1 빌드는 저장을 변경하지 않고 `storage-format`으로 멈춰야 한다. 업데이트 안내 화면 연결은 껍데기의 책임이다.

MDK 상태 두 개는 gzip으로 압축한 `IMDK`, u16 BE 형식 1, 20바이트 시험 커밋, 구별 가능한 시험 본문이다. 봉투와 불투명 바이트 보존을 검사하며 실제 MDK 데이터베이스 열기를 검증하는 자료는 아니다. 쓰기 표는 고정 16바이트 시험 값이다.

메타 스냅숏 표본은 `LockStore` 포트에서 읽고 쓰는 논리 레코드다. core_js의 기존 메타 경로는 전달받은 바이트를 `meta:snapshot`에 그대로 저장하며 잠긴 상태에서도 읽기·쓰기·삭제가 가능하다. 추가 봉인은 하지 않는다. 현재 이전기는 `SecureKv.get`으로 읽은 복호화된 레코드 바이트를 스냅숏에 담으므로, 이를 옛 암호문의 사본이라고 볼 수 없다. 이 한계는 저장 동작을 바꾸지 않고 결과 보고에 남긴다. 새 저장 키·의존성·금고 또는 서명 변경은 없다.

## 실행

홈서버에서는 설치된 의존성으로 직접 실행하며 시험 동시 실행 수는 2로 제한한다.

```sh
bash tool/pinned.sh dart test --concurrency=2 packages/ilchon_core/test/storage
pnpm exec tsx --test --test-concurrency=2 core_js/src/*.test.ts core_js/src/nostr-profile/index.test.ts core_js/test/storage-preservation.test.ts
pnpm tsx scripts/check-storage.ts
```

## 두 빌드와 서비스 워커 교체 검사

`core_js/test/storage-preservation.ts`는 브라우저에서 바로 불러올 수 있으며 Node 전용 의존성이 없다.

1. 같은 출처·같은 프로필 IndexedDB를 사용한다. 잠금을 풀고 이전과 대기 중인 쓰기를 끝낸다.
2. `captureIndexedDbStorage(database, readContactPublicKeys)`를 부른다. 콜백은 저장된 일촌 레코드의 `pubkey` 목록을 돌려준다. 모든 IndexedDB object store의 키 수는 한 읽기 전용 트랜잭션으로 센다.
3. 반환한 키 수·일촌 수·공개키 해시만 시험 드라이버에 보관한다. 검사 기록을 해당 IndexedDB 안에 추가하면 키 수가 달라지므로 밖에 둔다.
4. 서비스 워커를 교체하고 다음 빌드에서 같은 저장소를 연 뒤 같은 함수를 부른다.
5. `compareStorageSnapshots(before, after).preserved`가 `true`여야 한다. 일촌 순서 변경은 허용하지만 키 손실·일촌 교체·중복 수 변경은 실패한다.

이 함수 자체는 빌드 배포·서비스 워커 교체·기기 조작을 하지 않는다. 현재 단위 시험은 같은 메모리 백엔드를 새 core_js 인스턴스가 차례로 열 때와 비교 함수의 손실 감지를 확인한다. 실제 브라우저·두 빌드·서비스 워커 교체 검사는 이 함수를 호출하는 후속 시험에서 수행해야 한다.
