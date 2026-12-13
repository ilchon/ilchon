# 코어 포트

구현체와 호출자는 `package:ilchon_core/ilchon_core.dart`에서 같은 타입을 가져온다.

## clock.dart

`Clock.now()`는 현재 시각을 유닉스 밀리초 단위의 `Instant`로 돌려준다.
`Clock.after(delay, callback)`은 지연 뒤 콜백 실행을 예약한다. 예약을
취소하려면 돌려받은 `Cancelable`의 `cancel()`을 호출한다.

## entropy.dart

`Entropy.bytes(n)`은 정확히 `n`바이트를 `Uint8List`로 돌려준다.

## messaging_network.dart

외부에서 프로필 잠금을 획득한 뒤 `start(lockHeld: true)`를 호출한다.
`lockHeld: false`이면 즉시 `NetFailure.profileOpenElsewhere`를 돌려준다.
`recallBeforePublish`의 일촌이나 `recallRoomsBeforePublish`의 방에 속한 미발행 항목은
중계 서버에 연결하기 전에 회수한다. `hello:`로 시작하는 키와 이미 발행을 시도한 항목은 보존한다.
`stop()`은 정리를 최대 10초 동안 기다린다. 이 한도를 넘기면 같은 페이지에서
다음 `start()`는 `NetFailure.reloadRequired`를 돌려준다.

`send`가 성공하면 메시지가 저장되고 배달 책임이 구현체에 넘어간다.
같은 항목의 재시도에는 같은 `OutboxKey`를 사용해 같은 영수증을 받는다.
다시 시작해 이미 맡긴 발송의 상태를 갱신할 때는 `lookupReceipt`로 영수증을 읽는다.
`kind`, `tags`, `createdAtS`는 코어에서 넘긴 값을 그대로 전달한다.
`recall`은 어느 서버에도 전송을 시도하지 않은 지정 항목을 버리고 그 키를
돌려준다. 일촌을 지울 때 보내는 회수 요청에는 인사 메시지 키를 넣지 않는다.
보류 키를 읽을 수 없으면 `allNonHello: true`로 아직 전송을 시도하지 않은 인사 이외의 항목을 모두 회수한다.
`pendingOutbox`는 아직 발행되거나 실패하지 않은 키를 반환하며 읽기에 실패하면
예외를 던진다. `sendUpdates`에서 재전송 요청을 받은 뒤 재전송하지 않기로
결정하면 `dropResend`를 호출한다.

`attachInbox`는 메시지를 적어도 한 번 전달한다. 소비자의 `Future`가
성공적으로 끝나면 수신을 확인한 것으로 처리한다. 중복 제거에는
`InboundMessage.messageId`를 사용한다. `claimedAtS`는 송신자가 제공한
유닉스 초이며, `seq`는 처리 순서를 정하는 데 쓰지 않는다.

현재 상태는 `status`와 `health(room)`에서 읽고, 변경은 `statusChanges`와
`healthChanges`에서 받는다. 90초 동안 연결되지 않은 경우는 코어에서 별도로
판정한다. 읽을 수 없는 방의 `RoomEntry.peer`는 `null`이다. 초대 태그는
`peekInviteTag`로 상태 변경 없이 읽을 수 있다.

## net_types.dart와 result.dart

식별자는 동등 비교에 사용한다. `PeerId`에는 소문자 16진수 공개키 64자를
전달한다. `OutboxKey`는 코어가 항목마다 하나씩 배정하며 재사용하지 않는다.
방을 변경하거나 내 초대 참조를 게시할 때는 호출자가 받은 표식을 전달한다.
네트워크 작업 결과는 `Ok`의 `value` 또는 `Err`의 `error`로 읽는다.

## http_port.dart

`get` 구현체는 `Accept: application/json`을 붙인다. `omitCredentials`가
참이면 쿠키와 HTTP 인증 정보, 클라이언트 인증서를 보내지 않는다.
`refuseRedirect`가 참이면 3xx를 따라가지 않고 `redirectRefused`를 설정한다.
`maxBytes`가 `null`이면 본문 크기에 상한이 없다. 시세 요청은 `null`,
LNURL 요청은 65,536바이트를 사용한다. 두 요청 모두 자격 증명을 생략하고
리디렉션을 거절하며 전체 제한 시간으로 6초를 사용한다.

제한 시간은 요청 시작부터 본문이 끝날 때까지 적용한다. 시간이 초과되면
요청을 중단하고 `timedOut`을 설정한다. 헤더를 받았다면 `status`는 유지한다.
`body`는 응답을 끝까지 받았고 세 표식이 모두 거짓일 때 제공한다. 헤더를 받기
전 연결 실패는 `status`와 `body`가 모두 `null`이고 세 표식이 모두 거짓인
결과로 돌려준다. 헤더를 받은 HTTP 오류 응답에는 해당 상태 코드를 돌려준다.

## secure_kv.dart

`SecureKv`는 화면 밖 모든 영속 값을 담는 암호화 키-값 저장소다. `write(ops)`는
`Put`, `Del`, `DelPrefix`를 부른 순서대로 한꺼번에(전부 아니면 하나도 아님) 반영한다.
`expect`를 주면 같은 트랜잭션에서 `wtokenKey`의 저장 바이트와 바이트 단위로 비교하고,
다르거나 키가 없으면 아무것도 쓰지 않고 `StorageFailure.reloadRequired`로 실패한다.
앞서 부른 쓰기가 끝나지 않았어도 뒤에 부른 읽기는 그 쓰기를 본다. 실패는
`StorageException`이다. 키 목록과 값 글자는 `application/storage/`의
`StoredKey`, `encodeRecord`, `decodeRecord`가 정한다. 구현이 지켜야 할 것은
`ilchon_testkit`의 `secureKvConformance`(KV-1~KV-7)가 확인한다.

## identity_derivation.dart

`IdentityDerivation.pubkeyOf(words)`는 12단어(체크섬 포함)에서 공개키 16진수 글자를 돌려준다.
12단어가 아니거나 체크섬이 틀리면 `IdentityFailure.badWords`, 계산하지 못하면
`cryptoFailed`다. 비밀키는 구현체 안에만 있고 밖으로 나오지 않는다. 시험에서는
`ilchon_testkit`의 `FakeIdentityDerivation`을 쓴다.
