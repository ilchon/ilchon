# 실패 카탈로그

앱이 보여 주는 실패·손상·경고를 코드 하나에 한 줄씩 적는다. 코드의 정본은 `packages/ilchon_core/lib/src/application/failures/`의 `AppFailureCode`와 `policyFor`이며, 이 표를 바꾸면 코드도 같이 바꾼다. 문구는 현지화 파일에 넣을 기준 문구이고 키는 `AppFailureCode.arbKey`다.

> **통합 상태:** `failures/`의 `AppFailureCode`·`policyFor`는 기반 작업에서 통합 코어로 옮기는 중이다. 지금 통합 코어의 화면은 `IlchonCore`가 돌려주는 `IlchonFailure`를 화면별 문제 열거형(예: `BoardProblem`)으로 바꿔 문구를 고르고, 실패 코드와 화면 문맥에서 ARB 키로 가는 대응의 정본은 `spec/i18n/failure_keys.tsv`다. 아래 표는 통합 뒤의 목표 분류이며, 지원 로그 복사(`copySupportLog`)도 지원 로그 구역이 통합된 뒤에 동작한다.

## 1. 원칙

- 자동 재시도(`AutoBackoffRetry`, `WaitForReconnect`)는 네트워크 재연결, 거래방 다시 열기, 완료(`done`) 기록의 동기화처럼 같은 결과가 안전한 일에만 쓴다.
- 대화 전송, 라이트닝 청구서 조회, 잠금·해제·초기화는 사람이 누를 때만 다시 하거나(`ManualRetryOnly`) 다시 하지 않는다(`NoAutoRetry`).
- 앱을 더 쓸 수 없는 실패(`blocking`)에는 항상 지원 로그 복사 버튼을 둔다.
- 지원 로그 복사는 설정 > 지원에서 항상 할 수 있고, 연결이 10초 넘게 늦어질 때도 보여 준다.
- 사기 주의 자가 확인은 실패가 아니라 거래방의 로컬 기록(`ScamCheckRoomEntry`)이라 이 표에 없다. 강제할지 경고만 할지는 `requireSelfCheck` 설정으로 정한다.
- 거래방을 읽을 수 없어 뒤에서 새 방을 여는 경우처럼 조용히 처리하는 항목(`info`)은 화면에 띄우지 않아도 된다.

## 2. 복구 액션

| `RecoveryAction` | 뜻 |
|---|---|
| `none` | 할 일이 없다 |
| `retryManual` | 사람이 다시 시도한다 |
| `waitAutoRetry` | 앱이 알아서 다시 한다 |
| `reloadApp` | 새로고침한다 |
| `reopenApp` | 앱을 닫고 다시 연다 |
| `openRelaySettings` | 중계 서버 목록을 본다 |
| `pasteInvoiceManually` | 지갑에서 만든 청구서를 직접 붙여 넣는다 |
| `switchToPinLock` | PIN 잠금으로 바꾼다 |
| `reauthenticate` | 잠금을 다시 푼다 |
| `resetAndRecoverWith12Words` | 초기화하고 12단어로 복구한다 |
| `reviewAndConfirm` | 넣었거나 받은 내용을 확인한다 |
| `copySupportLog` | 지원 로그를 복사한다 |

## 3. 전체 표

`원본 코드`가 `—`인 줄은 코어 enum이 아니라 사용 흐름에서 생기는 실패다. 심각도는 `info` < `warning` < `recoverable` < `blocking` 순서다. 괄호 안의 시간은 첫 대기와 최대 대기다.

### 네트워크 (`FailureCategory.network`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `netOffline`<br>`errNetOffline` | `NetFailure.offline` | `warning` | 인터넷 연결을 확인해 주세요. 연결되면 저절로 이어져요. | Check your internet connection. ilchon continues by itself once you’re connected. | `waitAutoRetry`, `copySupportLog` | `WaitForReconnect` | 있음 |
| `netRoomMissing`<br>`errNetRoomMissing` | `NetFailure.roomMissing` | `warning` | 상대와 다시 연결하는 중이에요. | Reconnecting with them. | `waitAutoRetry` | `AutoBackoffRetry` (1분→24시간) | 없음 |
| `netRoomUnreadable`<br>`errNetRoomUnreadable` | `NetFailure.roomUnreadable` | `info` | 상대와 다시 연결하는 중이에요. | Reconnecting with them. | `waitAutoRetry` | `AutoBackoffRetry` (1분→24시간) | 없음 |
| `netRoomBusy`<br>`errNetRoomBusy` | `NetFailure.roomBusy` | `info` | 처리 중이에요. 잠시만 기다려 주세요. | Working on it. Please wait a moment. | `waitAutoRetry` | `AutoBackoffRetry` (1초→30초) | 없음 |

### 저장소 (`FailureCategory.storage`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `netStorageFull`<br>`errNetStorageFull` | `NetFailure.storageFull` | `blocking` | 저장 공간이 가득 찼어요. 공간을 비운 뒤 다시 시도해 주세요. | Storage is full. Free some space and try again. | `retryManual`, `copySupportLog` | `ManualRetryOnly` | 있음 |
| `netStorageUnavailable`<br>`errNetStorageUnavailable` | `NetFailure.storageUnavailable` | `blocking` | 앱을 다시 열어 주세요. 계속되면 사파리나 크롬으로 열어 주세요. | Please reopen the app. If this keeps happening, open it in Safari or Chrome. | `reopenApp`, `copySupportLog` | `ManualRetryOnly` | 있음 |
| `netStorageFormat`<br>`errNetStorageFormat` | `NetFailure.storageFormat` | `blocking` | 저장된 내용을 읽을 수 없는 버전이에요. 새로고침해 주세요. | This version can’t read the stored data. Please reload. | `reloadApp`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `netStorageCorrupt`<br>`errNetStorageCorrupt` | `NetFailure.storageCorrupt` | `blocking` | 이 폰에 저장된 내용이 손상됐어요. 초기화한 뒤 12단어로 복구해 주세요. | What's stored on this phone is damaged. Reset, then restore with your 12 words. | `resetAndRecoverWith12Words`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `storageDamaged`<br>`errStorageDamaged` | `StorageFailure.damaged` | `blocking` | 이 폰에 저장된 내용이 손상됐어요. 초기화한 뒤 12단어로 복구해 주세요. | What's stored on this phone is damaged. Reset, then restore with your 12 words. | `resetAndRecoverWith12Words`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `storageUnavailable`<br>`errStorageUnavailable` | `StorageFailure.unavailable` | `blocking` | 저장 공간을 읽지 못했어요. 앱을 다시 열어 주세요. | Couldn't read storage. Please reopen the app. | `reopenApp`, `copySupportLog` | `ManualRetryOnly` | 있음 |
| `storageQuota`<br>`errStorageQuota` | `StorageFailure.quota` | `blocking` | 저장 공간이 가득 찼어요. 공간을 비운 뒤 다시 시도해 주세요. | Storage is full. Free some space and try again. | `retryManual`, `copySupportLog` | `ManualRetryOnly` | 있음 |
| `storageLocked`<br>`errStorageLocked` | `StorageFailure.locked` | `recoverable` | 잠겨 있어요. 잠금을 풀어 주세요. | ilchon is locked. Unlock it to continue. | `reauthenticate` | `ManualRetryOnly` | 없음 |
| `storageReloadRequired`<br>`errStorageReloadRequired` | `StorageFailure.reloadRequired` | `blocking` | 다른 탭에서 내용이 바뀌었어요. 새로고침해 주세요. | Another tab changed the data. Please reload. | `reloadApp`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `damageBootError`<br>`errDamageBootError` | `DamagePolicy.bootError` | `blocking` | 이 폰에 저장된 내용이 손상됐어요. 초기화한 뒤 12단어로 복구해 주세요. | What's stored on this phone is damaged. Reset, then restore with your 12 words. | `resetAndRecoverWith12Words`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `damageRecoverFromRelay`<br>`errDamageRecoverFromRelay` | `DamagePolicy.recoverFromRelay` | `info` | 일촌 목록을 다시 불러오는 중이에요. | Loading your contacts again. | `waitAutoRetry` | `WaitForReconnect` | 없음 |
| `damageSafeSide`<br>`errDamageSafeSide` | `DamagePolicy.safeSide` | `info` | (화면 문구 없음: 덜 보내는 쪽으로 읽음) | (No message: read so that less is sent) | `none` | `NoAutoRetry` | 없음 |
| `damageDefaultValue`<br>`errDamageDefaultValue` | `DamagePolicy.defaultValue` | `info` | (화면 문구 없음: 기본값으로 읽음) | (No message: read as the default) | `none` | `NoAutoRetry` | 없음 |

### 잠금 (`FailureCategory.lock`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `pinWeak`<br>`errPinWeak` | `PinProblem.weak` | `recoverable` | 같은 숫자나 이어지는 숫자가 아닌 6자리로 정해 주세요. | Use 6 digits that aren't all the same or in a row. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `resetFailed`<br>`errResetFailed` | — | `blocking` | 초기화를 끝내지 못했어요. 다른 탭을 닫고 다시 시도해 주세요. | Reset didn't finish. Close other tabs and try again. | `retryManual`, `copySupportLog` | `ManualRetryOnly` | 있음 |
| `wrongPin`<br>`errWrongPin` | — | `recoverable` | PIN이 맞지 않아요. | Wrong PIN. | `retryManual` | `ManualRetryOnly` | 없음 |
| `pinWait`<br>`errPinWait` | — | `recoverable` | {time} 뒤에 다시 입력할 수 있어요. | You can try again in {time}. | `none` | `NoAutoRetry` | 없음 |
| `passkeyCancelled`<br>`errPasskeyCancelled` | — | `recoverable` | 취소했어요. 다시 시도해 주세요. | Cancelled. Please try again. | `retryManual`, `switchToPinLock` | `ManualRetryOnly` | 없음 |
| `passkeyConfirm`<br>`errPasskeyConfirm` | — | `info` | 패스키를 만들었어요. 한 번 더 눌러 얼굴 인식이나 지문으로 확인해 주세요. | Passkey created. Tap once more to confirm with your face or fingerprint. | `retryManual` | `ManualRetryOnly` | 없음 |
| `prfUnsupported`<br>`errPrfUnsupported` | — | `recoverable` | 이 기기는 얼굴 인식이나 지문 잠금을 지원하지 않아요. 6자리 PIN으로 잠가 주세요. | This device doesn't support face or fingerprint unlock. Please use a 6-digit PIN. | `switchToPinLock` | `NoAutoRetry` | 없음 |
| `lockCorrupt`<br>`errLockCorrupt` | — | `blocking` | 저장된 키가 손상됐어요. 초기화한 뒤 12단어로 복구해 주세요. | The stored key is damaged. Reset, then restore with your 12 words. | `resetAndRecoverWith12Words`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `reauthRequired`<br>`errReauthRequired` | — | `recoverable` | 확인한 지 오래됐어요. 창을 닫고 다시 열어 주세요. | That check expired. Close this and open it again. | `reauthenticate` | `ManualRetryOnly` | 없음 |

### 신원 (`FailureCategory.identity`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `profileReplaced`<br>`errProfileReplaced` | — | `blocking` | 다른 기기에서 복구되어 이 기기는 더 쓸 수 없어요. | Your key was restored on another device, so this device can no longer be used. | `resetAndRecoverWith12Words`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `identityExists`<br>`errIdentityExists` | — | `recoverable` | 다른 탭에서 이미 키를 만들었어요. 새로고침해 주세요. | Another tab already created a key. Please reload. | `reloadApp` | `NoAutoRetry` | 없음 |
| `invalidMnemonic`<br>`errInvalidMnemonic` | — | `recoverable` | 단어의 철자나 순서가 맞지 않아요. 다시 확인해 주세요. | The spelling or order of the words is not right. Please check again. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `notPrepared`<br>`errNotPrepared` | — | `recoverable` | 키를 아직 준비하지 못했어요. 다시 시도해 주세요. | The key isn’t ready yet. Please try again. | `retryManual` | `ManualRetryOnly` | 없음 |
| `notChecked`<br>`errNotChecked` | — | `recoverable` | 12단어를 먼저 확인해 주세요. | Check your 12 words first. | `retryManual` | `ManualRetryOnly` | 없음 |

### 연결하기 (`FailureCategory.connect`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `netPeerInviteRefNotFound`<br>`errNetPeerInviteRefNotFound` | `NetFailure.peerInviteRefNotFound` | `recoverable` | 상대를 찾지 못했어요. 상대의 QR을 다시 찍어 주세요. | Couldn’t find them. Scan their QR again. | `retryManual` | `ManualRetryOnly` | 없음 |
| `netPeerInviteRefInvalid`<br>`errNetPeerInviteRefInvalid` | `NetFailure.peerInviteRefInvalid` | `recoverable` | 연결 정보가 올바르지 않아요. 상대의 QR을 다시 찍어 주세요. | The connection details aren’t valid. Scan their QR again. | `retryManual` | `ManualRetryOnly` | 없음 |
| `netInviteNotDelivered`<br>`errNetInviteNotDelivered` | `NetFailure.inviteNotDelivered` | `warning` | 아직 상대에게 전달하지 못했어요. 자동으로 다시 보내요. | Not delivered to them yet. It will be sent again automatically. | `waitAutoRetry`, `openRelaySettings` | `AutoBackoffRetry` (1분→24시간) | 없음 |
| `netInviteExpired`<br>`errNetInviteExpired` | `NetFailure.inviteExpired` | `recoverable` | 연결 요청이 만료됐어요. 서로 QR을 다시 찍어 주세요. | The connection request expired. Scan each other’s QR again. | `retryManual` | `ManualRetryOnly` | 없음 |
| `connectExpired`<br>`errConnectExpired` | — | `recoverable` | 코드가 만료됐어요. 상대의 새 QR을 다시 찍어 주세요. | That code has expired. Scan their new QR. | `retryManual` | `ManualRetryOnly` | 없음 |
| `connectInvalid`<br>`errConnectInvalid` | — | `recoverable` | 일촌 QR이 아니에요. 상대의 일촌 화면에 뜬 QR을 찍어 주세요. | That isn’t an ilchon QR. Scan the QR on their ilchon screen. | `retryManual` | `ManualRetryOnly` | 없음 |
| `connectSelfScan`<br>`errConnectSelfScan` | — | `recoverable` | 내 QR이에요. 상대의 QR을 찍어 주세요. | That’s your own QR. Scan the other person’s. | `retryManual` | `ManualRetryOnly` | 없음 |
| `connectTimeout`<br>`errConnectTimeout` | — | `recoverable` | 시간이 지나 연결이 끊겼어요. 서로 QR을 다시 찍어 주세요. | The connection timed out. Scan each other’s QR again. | `retryManual` | `ManualRetryOnly` | 없음 |
| `connectNetwork`<br>`errConnectNetwork` | — | `recoverable` | 연결하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요. | Couldn’t connect. Check your internet connection and try again. | `retryManual`, `openRelaySettings` | `ManualRetryOnly` | 없음 |

### 라이트닝 주소(LNURL) (`FailureCategory.lnurl`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `lnurlBadAddress`<br>`errLnurlBadAddress` | `LnurlFailureCode.badAddress` | `recoverable` | 라이트닝 주소 형식이 아니에요. | That is not a Lightning address. | `reviewAndConfirm`, `pasteInvoiceManually` | `NoAutoRetry` | 없음 |
| `lnurlUnreachable`<br>`errLnurlUnreachable` | `LnurlFailureCode.unreachable` | `recoverable` | 지갑 서비스에 연결하지 못했어요. | Could not reach your wallet service. | `retryManual`, `pasteInvoiceManually` | `ManualRetryOnly` | 없음 |
| `lnurlRefused`<br>`errLnurlRefused` | `LnurlFailureCode.refused` | `recoverable` | 지갑 서비스가 청구서를 만들어 주지 않았어요. | Your wallet service did not give an invoice. | `retryManual`, `pasteInvoiceManually` | `ManualRetryOnly` | 없음 |
| `lnurlRange`<br>`errLnurlRange` | `LnurlFailureCode.range` | `recoverable` | 이 지갑은 {min}~{max} sats만 받아요. | This wallet takes {min}–{max} sats only. | `reviewAndConfirm`, `pasteInvoiceManually` | `ManualRetryOnly` | 없음 |
| `lnurlMismatch`<br>`errLnurlMismatch` | `LnurlFailureCode.mismatch` | `warning` | 받아온 청구서가 요청과 달라서 보내지 않았어요. | The invoice did not match the request, so it was not sent. | `retryManual`, `pasteInvoiceManually` | `ManualRetryOnly` | 없음 |

### 결제 (청구서·주소) (`FailureCategory.payment`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `addressLightning`<br>`errAddressLightning` | `AddressProblem.lightning` | `recoverable` | 라이트닝 청구서예요. 여기에는 온체인 주소를 넣어 주세요. | That is a Lightning invoice. Enter an on-chain address here. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `addressTestnet`<br>`errAddressTestnet` | `AddressProblem.testnet` | `recoverable` | 테스트넷 주소예요. 메인넷 주소를 넣어 주세요. | That is a testnet address. Enter a mainnet address. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `addressTypo`<br>`errAddressTypo` | `AddressProblem.typo` | `recoverable` | 주소가 한 글자라도 다르면 안 돼요. 지갑에서 다시 복사해 주세요. | The address is off by at least one character. Copy it again from the wallet. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `addressUnsupported`<br>`errAddressUnsupported` | `AddressProblem.unsupported` | `recoverable` | 이 종류의 주소는 아직 쓸 수 없어요. 지갑에서 다른 주소를 받아 주세요. | This kind of address cannot be used yet. Get a different address from the wallet. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `addressInvalid`<br>`errAddressInvalid` | `AddressProblem.invalid` | `recoverable` | 비트코인 메인넷 주소가 아니에요. | That is not a bitcoin mainnet address. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `invoiceExpired`<br>`errInvoiceExpired` | `InvoiceIssue.expired` | `warning` | 만료된 청구서예요. 결제하지 말고 새 청구서를 받아요. | This invoice has expired. Do not pay it; ask for a new one. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `invoiceNotMainnet`<br>`errInvoiceNotMainnet` | `InvoiceIssue.notMainnet` | `warning` | 비트코인 메인넷 청구서가 아니에요({network}). 결제하지 마세요. | Not a Bitcoin mainnet invoice ({network}). Do not pay it. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `invoiceNoAmount`<br>`errInvoiceNoAmount` | `InvoiceIssue.noAmount` | `warning` | 금액이 들어 있지 않은 청구서예요. 지갑에서 합의한 금액을 직접 넣어야 해요. | This invoice has no amount. Enter the agreed amount in your wallet yourself. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `invoiceExpiringSoon`<br>`errInvoiceExpiringSoon` | `InvoiceIssue.expiringSoon` | `info` | 곧 만료돼요. 늦으면 새 청구서를 받아요. | Expires soon. If it runs out, ask for a new one. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `onchainReused`<br>`errOnchainReused` | — | `recoverable` | 이 방에서 이미 보낸 주소예요. 지갑에서 새 주소를 받아 주세요. | You already sent this address here. Get a new one from your wallet. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `noLightningAddress`<br>`errNoLightningAddress` | — | `info` | 설정에 라이트닝 주소를 넣어 두면 앱이 청구서를 받아와요. | Add your Lightning address in Settings and the app gets the invoice for you. | `reviewAndConfirm`, `pasteInvoiceManually` | `NoAutoRetry` | 없음 |
| `noRate`<br>`errNoRate` | — | `recoverable` | 시세를 불러오지 못해 금액을 계산할 수 없어요. | No price right now, so the amount cannot be calculated. | `retryManual`, `pasteInvoiceManually` | `ManualRetryOnly` | 없음 |

### 조건 (`FailureCategory.offer`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `offerChanged`<br>`errOfferChanged` | — | `recoverable` | 그사이 조건이 바뀌어 보내지 않았어요. 금액을 다시 확인해 주세요. | The offer changed meanwhile, so nothing was sent. Check the amount again. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `offerAmountTooMuch`<br>`errOfferAmountTooMuch` | — | `recoverable` | 거래 가능 금액({max})까지 보낼 수 있어요. | You can request up to the tradable amount ({max}). | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `offerInvalid`<br>`errOfferInvalid` | — | `recoverable` | 조건을 올리지 못했어요. 금액과 수수료를 확인해 주세요. | Couldn’t post. Check the amount and the fee. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |

### 거래방·거래 (`FailureCategory.trade`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `chatTooLong`<br>`errChatTooLong` | — | `recoverable` | 메시지가 너무 길어요. {max}자까지 보낼 수 있어요. | Message too long. The limit is {max} characters. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `chatSendFailed`<br>`errChatSendFailed` | — | `recoverable` | 메시지를 보내지 못했어요. 다시 시도해 주세요. | Message not sent. Try again. | `retryManual` | `ManualRetryOnly` | 없음 |
| `tradeDoneTooMuch`<br>`errTradeDoneTooMuch` | — | `recoverable` | 내 남은 금액 {amount}보다 클 수 없어요. | It cannot exceed your open amount of {amount}. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `tradeDoneNotSaved`<br>`errTradeDoneNotSaved` | — | `recoverable` | 완료로 표시하지 못했어요. 다시 시도해 주세요. | Could not mark it done. Try again. | `retryManual` | `ManualRetryOnly` | 없음 |
| `tradeDoneSendPending`<br>`errTradeDoneSendPending` | — | `info` | 완료를 저장했어요. 상대에게는 자동으로 다시 보내요. | Saved as done. It will be sent to them again automatically. | `waitAutoRetry` | `AutoBackoffRetry` (1분→10분) | 없음 |

### 설정 (`FailureCategory.settings`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `tooFewRelays`<br>`errTooFewRelays` | — | `recoverable` | 중계 서버는 최소 {n}곳이 있어야 해요. | Keep at least {n} relays. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `tooManyRelays`<br>`errTooManyRelays` | — | `recoverable` | 중계 서버는 최대 {n}곳까지 쓸 수 있어요. | You can use up to {n} relays. | `reviewAndConfirm` | `NoAutoRetry` | 없음 |
| `settingsSaveFailed`<br>`errSettingsSaveFailed` | — | `recoverable` | 목록을 저장하지 못했어요. 브라우저 저장 공간을 확인해 주세요. | Could not save the list. Check your browser storage. | `retryManual` | `ManualRetryOnly` | 없음 |

### 앱 전체 (`FailureCategory.app`)

| `AppFailureCode` / ARB 키 | 원본 코드 | 심각도 | 한국어 메시지 | 영어 메시지 | 복구 액션 | 재시도 정책 | 지원 로그 복사 |
|---|---|---|---|---|---|---|---|
| `netProfileOpenElsewhere`<br>`errNetProfileOpenElsewhere` | `NetFailure.profileOpenElsewhere` | `blocking` | 이미 다른 탭에서 열려 있어요. 그 탭을 닫고 다시 시도해 주세요. | ilchon is already open in another tab. Close that tab and try again. | `reopenApp`, `copySupportLog` | `ManualRetryOnly` | 있음 |
| `netLockUnsupported`<br>`errNetLockUnsupported` | `NetFailure.lockUnsupported` | `blocking` | 이 브라우저에서는 안전하게 열 수 없어요. 사파리나 크롬으로 열어 주세요. | This browser can’t open ilchon safely. Open it in Safari or Chrome. | `reopenApp`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `netVersionMismatch`<br>`errNetVersionMismatch` | `NetFailure.versionMismatch` | `blocking` | 앱 버전이 맞지 않아요. 새로고침해 주세요. | The app version doesn’t match. Please reload. | `reloadApp`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `netReloadRequired`<br>`errNetReloadRequired` | `NetFailure.reloadRequired` | `blocking` | 계속하려면 새로고침해 주세요. | Reload to continue. | `reloadApp`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `screenCrash`<br>`errScreenCrash` | — | `blocking` | 화면에 문제가 생겼어요. 새로고침해 주세요. | This screen ran into a problem. Please reload. | `reloadApp`, `copySupportLog` | `NoAutoRetry` | 있음 |
| `unknown`<br>`errUnknown` | — | `recoverable` | 문제가 생겼어요. 다시 시도해 주세요. | Something went wrong. Please try again. | `retryManual`, `copySupportLog` | `ManualRetryOnly` | 있음 |

## 4. 원본 enum 매핑

| 원본 | 변환 함수 | 개수 |
|---|---|---|
| `NetFailure` | `failureCodeFromNet` | 16 |
| `StorageFailure` | `failureCodeFromStorage` | 5 |
| `DamagePolicy` | `failureCodeFromDamage` | 4 |
| `LnurlFailureCode` | `failureCodeFromLnurl` | 5 |
| `AddressProblem` | `failureCodeFromAddressProblem` | 5 |
| `InvoiceIssue` | `failureCodeFromInvoiceIssue` | 4 |
| `PinProblem` | `failureCodeFromPinProblem` | 1 |

`describeLnurlFailure`는 `LnurlFailure`의 `minSats`·`maxSats`를 `FailureDescriptor`에 옮긴다. `FailureDescriptor.toString()`은 코드 이름만 담아 금액과 시각이 로그에 남지 않는다.
