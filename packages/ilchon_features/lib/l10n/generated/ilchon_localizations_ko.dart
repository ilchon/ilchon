// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'ilchon_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class IlchonLocalizationsKo extends IlchonLocalizations {
  IlchonLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get audienceExcludedCurrentNote => '현재 매물에는 포함되지 않았어요.\n다음 매물은 기본으로 공유해요.';

  @override
  String get audienceFailed => '바꾸지 못했어요.\n잠시 뒤에 다시 시도해 주세요.';

  @override
  String get audienceImmediateNote => '스위치를 바꾸면 현재 올린 매물과 다음 매물에 바로 적용돼요.';

  @override
  String get audienceIntro => '켜 둔 일촌에게만 내 매물 알림이 가요';

  @override
  String get audienceRestoredNote => '백업에서 돌아온 일촌이라 꺼져 있어요.\n켜면 내 매물이 가요.';

  @override
  String get audienceTitle => '내 매물을 받을 일촌';

  @override
  String get boardActionBuy => '구매';

  @override
  String get boardActionSell => '판매';

  @override
  String get boardAddJPY0 => '+1만';

  @override
  String get boardAddJPY1 => '+5만';

  @override
  String get boardAddJPY2 => '+10만';

  @override
  String get boardAddJPY3 => '+50만';

  @override
  String get boardAddKRW0 => '+1만';

  @override
  String get boardAddKRW1 => '+5만';

  @override
  String get boardAddKRW2 => '+10만';

  @override
  String get boardAddKRW3 => '+100만';

  @override
  String get boardAddSats0 => '+1만 sats';

  @override
  String get boardAddSats1 => '+5만 sats';

  @override
  String get boardAddSats2 => '+10만 sats';

  @override
  String get boardAddSats3 => '+100만 sats';

  @override
  String get boardAddUSD0 => '+10';

  @override
  String get boardAddUSD1 => '+50';

  @override
  String get boardAddUSD2 => '+100';

  @override
  String get boardAddUSD3 => '+500';

  @override
  String get boardAmountHelper => '비트코인을 얼마어치 거래할지 적어요';

  @override
  String get boardAmountHelperSats => '거래할 비트코인 수량을 사토시(sats)로 적어요';

  @override
  String get boardAmountLabel => '금액';

  @override
  String get boardAudience => '받는 일촌';

  @override
  String get boardBuyerHint => '맞는 판매자를 눌러 방을 열어요.\n받을 라이트닝 인보이스를 보내요.';

  @override
  String get boardBuyerHintAny => '맞는 판매자를 눌러 방을 열어요.\n받을 곳(라이트닝 인보이스나 온체인 주소)을 보내요.';

  @override
  String get boardBuyerHintOnchain => '맞는 판매자를 눌러 방을 열어요.\n받을 온체인 주소를 보내요.';

  @override
  String get boardChangeWarn => '방향, 단위, 거래 방식을 바꾸면 바뀐 매물이 고른 일촌에게 다시 전달돼요.';

  @override
  String get boardCheckingBody => '맞는 일촌을 찾으면 여기에 보여요';

  @override
  String get boardCheckingTitle => '일촌을 확인하고 있어요';

  @override
  String get boardChooseViewers => '받을 일촌 선택';

  @override
  String get boardColBuy => '구매';

  @override
  String get boardColSell => '판매';

  @override
  String get boardConnect => '일촌 추가';

  @override
  String get boardConnectFirst => '일촌 추가';

  @override
  String get boardCurJPY => '엔화';

  @override
  String get boardCurKRW => '원화';

  @override
  String get boardCurSats => '사토시';

  @override
  String get boardCurUSD => '달러';

  @override
  String get boardCurrencyLabel => '통화';

  @override
  String get boardEdit => '수정';

  @override
  String get boardEmptyBody => '고른 일촌에게만 암호화해 보내요.\n원하지 않는 일촌은 뺄 수 있어요.';

  @override
  String get boardEmptyNoContacts => '직접 만나 서로의 QR을 찍어 일촌을 추가해요.\n매물을 올리면 고른 일촌에게 전달돼요.';

  @override
  String get boardEmptyTitle => '매물을 올리기 전에는 아무것도 보이지 않아요';

  @override
  String get boardErrAmount => '금액을 0보다 크게 적어 주세요';

  @override
  String get boardErrFee => '프리미엄은 −50%에서 +50% 사이로 적어 주세요';

  @override
  String get boardErrRange => '금액이나 프리미엄이 허용 범위를 벗어났어요.\n금액을 줄이고, 프리미엄은 −50%에서 +50% 사이로 적어 주세요.';

  @override
  String boardExpiresDays(int days) {
    return '$days일 뒤 자동 만료';
  }

  @override
  String boardExpiresHours(int hours) {
    return '$hours시간 뒤 자동 만료';
  }

  @override
  String get boardExpiresSoon => '곧 자동 만료돼요';

  @override
  String get boardFeeHelper => '시세보다 비싸게는 +, 싸게는 −로 적어요';

  @override
  String get boardFeeLabel => '프리미엄 (시세 대비 %)';

  @override
  String get boardFlipSign => '부호 바꾸기';

  @override
  String get boardFootnote => '내 매물은 내가 고른 일촌에게만 보내며, 일촌이 아닌 사람은 볼 수 없어요';

  @override
  String get boardMarket => '시세';

  @override
  String get boardMatchesKept => '금액·프리미엄만 바꿔도 바뀐 매물이 고른 일촌에게 바로 반영돼요';

  @override
  String get boardMethodHint => '하나는 꼭 골라야 해요';

  @override
  String get boardMethodLabel => '거래 방식';

  @override
  String get boardMine => '내 매물';

  @override
  String get boardMyEmpty => '올려 둔 매물이 없어요';

  @override
  String get boardNoContacts => '아직 일촌이 없어요.\n직접 만나 추가한 일촌에게 매물을 보낼 수 있어요.';

  @override
  String get boardNoContactsTitle => '아직 일촌이 없어요';

  @override
  String get boardOfferEditNotice => '바뀐 매물은 내가 고른 일촌에게 다시 전달돼요.';

  @override
  String boardOfferMeta(String side, String currency) {
    return '$side · $currency';
  }

  @override
  String boardOfferMetaMethod(String side, String currency, String method) {
    return '$side · $currency · $method';
  }

  @override
  String get boardOnlyLightning => '라이트닝만';

  @override
  String get boardOnlyOnchain => '온체인만';

  @override
  String get boardOpenRoomHint => '눌러서 대화방 열기';

  @override
  String boardOpeningBuy(String amount) {
    return '안녕하세요, $amount어치 사고 싶어요. 가능할까요?';
  }

  @override
  String boardOpeningSell(String amount) {
    return '안녕하세요, $amount어치 팔고 싶어요. 가능할까요?';
  }

  @override
  String get boardOptJPY => '엔화 ¥';

  @override
  String get boardOptKRW => '원화 ₩';

  @override
  String get boardOptLightning => '라이트닝';

  @override
  String get boardOptOnchain => '온체인';

  @override
  String get boardOptSats => '사토시 (sats)';

  @override
  String get boardOptUSD => '달러 \$';

  @override
  String get boardPost => '매물 올리기';

  @override
  String get boardPostFailed => '매물을 올리지 못했어요.\n잠시 뒤에 다시 시도해 주세요.';

  @override
  String get boardPosted => '매물을 올렸어요';

  @override
  String boardPostedDaysAgo(int days) {
    return '$days일 전 등록';
  }

  @override
  String boardPostedHoursAgo(int hours) {
    return '$hours시간 전 등록';
  }

  @override
  String get boardPostedJustNow => '방금 등록';

  @override
  String boardPreviewBuy(String amount, String fee) {
    return '$amount어치를 시세 $fee에 사요';
  }

  @override
  String boardPreviewBuyFlat(String amount) {
    return '$amount어치를 시세대로 사요';
  }

  @override
  String get boardPreviewEmpty => '금액을 적으면 여기에 미리 보여요';

  @override
  String boardPreviewSats(String sats) {
    return '지금 시세로 약 $sats sats';
  }

  @override
  String boardPreviewSell(String amount, String fee) {
    return '$amount어치를 시세 $fee에 팔아요';
  }

  @override
  String boardPreviewSellFlat(String amount) {
    return '$amount어치를 시세대로 팔아요';
  }

  @override
  String boardProgress(int asked, int answered) {
    return '일촌 $asked명 중 $answered명 확인했어요';
  }

  @override
  String boardProgressAll(int asked) {
    return '일촌 $asked명 모두 확인했어요';
  }

  @override
  String get boardProgressAllOne => '일촌 한 명을 확인했어요';

  @override
  String boardProgressOne(int asked, int answered) {
    return '일촌 $asked명 중 $answered명 확인했어요';
  }

  @override
  String get boardProgressStarting => '일촌에게 조용히 물어보고 있어요';

  @override
  String boardRateLabel(String amount) {
    return '참고 시세 · 1 BTC ≈ $amount';
  }

  @override
  String get boardRateRetry => '시세 다시 확인';

  @override
  String boardRates(String list) {
    return '1 BTC ≈ $list';
  }

  @override
  String get boardRatesUnavailable => '시세를 확인할 수 없어 sats 예상 수량은 표시하지 않아요';

  @override
  String get boardReceivedTitle => '일촌이 올린 매물';

  @override
  String boardRefKrw(String amount) {
    return '지금 시세로 약 $amount';
  }

  @override
  String get boardRefLoading => '시세를 불러오는 중이에요.';

  @override
  String boardRefSats(String sats) {
    return '지금 시세로 약 $sats sats';
  }

  @override
  String get boardRefStale => '마지막으로 확인한 시세 기준이에요. 거래 전 최신 시세를 확인해 주세요.';

  @override
  String get boardRefUnavailable => '시세를 불러오지 못했어요. 입력한 금액만 매물에 표시돼요.';

  @override
  String boardSats(String sats) {
    return '≈ $sats sats';
  }

  @override
  String boardSatsUnit(String sats) {
    return '$sats sats';
  }

  @override
  String get boardSellerHint => '맞는 구매자를 눌러 방을 열어요.\n입금을 확인한 뒤 인보이스에 비트코인을 보내요.';

  @override
  String get boardSellerHintAny => '맞는 구매자를 눌러 방을 열어요.\n입금을 확인한 뒤 상대가 보낸 받을 곳으로 비트코인을 보내요.';

  @override
  String get boardSellerHintOnchain => '맞는 구매자를 눌러 방을 열어요.\n입금을 확인한 뒤 상대 주소로 비트코인을 보내요.';

  @override
  String boardSendSending(int count) {
    return '일촌 $count명에게 보내는 중이에요';
  }

  @override
  String get boardSendSent => '고른 일촌에게 모두 보냈어요';

  @override
  String get boardSheetEdit => '매물 수정하기';

  @override
  String get boardSheetNew => '매물 올리기';

  @override
  String get boardSheetPrivacy => '올린 매물은 내가 고른 일촌에게만 암호화해 보내요';

  @override
  String get boardSheetWallet => '비트코인을 주고받으려면 비트코인 지갑이 있어야 해요';

  @override
  String boardSideBuy(String currency) {
    return '$currency를 주고 비트코인을 받아요';
  }

  @override
  String get boardSideBuySats => '비트코인을 사고 원화를 보내요';

  @override
  String get boardSideLabel => '방향';

  @override
  String boardSideSell(String currency) {
    return '비트코인을 주고 $currency를 받아요';
  }

  @override
  String get boardSideSellSats => '비트코인을 보내고 원화를 받아요';

  @override
  String get boardSortAmount => '금액 가까운 순';

  @override
  String get boardSortFee => '프리미엄 유리한 순';

  @override
  String get boardSortLabel => '정렬';

  @override
  String boardStatusChecking(int answered, int asked) {
    return '등록됨 · 일촌에게 보내는 중 $answered/$asked';
  }

  @override
  String boardStatusMatchOne(int count) {
    return '등록됨 · 맞는 일촌 $count명';
  }

  @override
  String boardStatusMatches(int count) {
    return '등록됨 · 맞는 일촌 $count명';
  }

  @override
  String get boardStatusNoContacts => '등록됨 · 일촌 추가 필요';

  @override
  String get boardStatusNoMatch => '등록됨 · 맞는 일촌 없음';

  @override
  String get boardSubmitEdit => '수정하기';

  @override
  String get boardSubmitNew => '매물 올리기';

  @override
  String get boardTitle => '매물';

  @override
  String get boardTradable => '거래 가능';

  @override
  String get boardUnitLabel => '거래 단위';

  @override
  String get boardUpdated => '매물을 수정했어요';

  @override
  String get boardViewersAdd => '일촌을 추가하면 내 매물을 보낼 수 있어요.';

  @override
  String get boardViewersChoose => '받을 일촌 선택';

  @override
  String boardViewersCount(int count) {
    return '받을 일촌 $count명';
  }

  @override
  String get boardWaitBody => '일촌이 매물을 올리면 여기에 나타나요';

  @override
  String get boardWaitTitle => '아직 올라온 매물이 없어요';

  @override
  String get boardWithdraw => '내리기';

  @override
  String get boardWithdrawBody => '내 매물을 받은 일촌의 매물 목록에서도 사라져요.';

  @override
  String get boardWithdrawFailed => '매물을 내리지 못했어요.\n잠시 뒤에 다시 시도해 주세요.';

  @override
  String get boardWithdrawTitle => '매물을 내릴까요?';

  @override
  String get boardWithdrawn => '매물을 내렸어요';

  @override
  String get boardZeroContactsBody => '직접 만나 QR을 찍어 일촌을 추가하면 서로 매물을 주고받고 거래할 수 있어요.';

  @override
  String get boardZeroContactsTitle => '아직 추가한 일촌이 없어요';

  @override
  String chatsDonePreview(String amount) {
    return '$amount 거래 완료 표시';
  }

  @override
  String get chatsEmptyBody => '매물이나 일촌에서 대화를 시작해 보세요.';

  @override
  String get chatsEmptyPreview => '아직 주고받은 메시지가 없어요';

  @override
  String get chatsEmptyTitle => '진행 중인 대화가 없어요';

  @override
  String get connectAlreadyBody => '상대가 아직 내 QR을 찍지 않았다면 내 QR을 보여 주세요.';

  @override
  String get connectAlreadyTitle => '이미 일촌이에요';

  @override
  String get connectCamBusy => '다른 앱이 카메라를 쓰고 있어요.\n아래에 코드를 붙여넣어 주세요.';

  @override
  String get connectCamDenied => '카메라 권한이 꺼져 있어요.\n권한을 켜거나 아래에 코드를 붙여넣어 주세요.';

  @override
  String get connectCamDismissed => '카메라를 허용하거나 아래에 코드를 붙여넣어 주세요.';

  @override
  String get connectCamFailed => '카메라를 쓰지 못했어요.\n다시 시도하거나 아래에 코드를 붙여넣어 주세요.';

  @override
  String get connectCamHttps => '코드를 붙여넣거나 HTTPS로 열어 주세요.';

  @override
  String get connectCamNone => '카메라를 찾지 못했어요.\n아래에 코드를 붙여넣어 주세요.';

  @override
  String get connectCamUnavailable => '카메라를 쓸 수 없어요. 아래에 코드를 붙여넣어 주세요.';

  @override
  String get connectCameraIntro => '카메라로 상대의 QR을 찍어요.';

  @override
  String get connectCameraRequest => '브라우저에서 카메라를 허용해 주세요.';

  @override
  String get connectCameraSettings => '브라우저의 이 사이트 설정에서 카메라를 허용해 주세요.';

  @override
  String get connectCameraStart => '카메라 켜기';

  @override
  String get connectCameraStop => '카메라 끄기';

  @override
  String get connectClose => '닫기';

  @override
  String get connectCopied => '코드를 복사했어요';

  @override
  String get connectCopy => '코드 복사';

  @override
  String get connectCopyFailed => '복사하지 못했어요';

  @override
  String get connectDoneBody => '이제 서로 매물을 주고받고 대화방에서 거래할 수 있어요.';

  @override
  String get connectDoneTitle => '일촌을 추가했어요';

  @override
  String get connectErrExpired => '코드가 만료됐어요.\n상대의 새 QR을 다시 찍어 주세요.';

  @override
  String get connectErrInvalid => '일촌 추가용 QR이 아니에요.\n상대의 일촌 추가 화면에 뜬 QR을 찍어 주세요.';

  @override
  String get connectErrNetwork => '인터넷 연결을 확인하고 다시 시도해 주세요.';

  @override
  String get connectErrPeerNewer => '상대 앱이 더 새 버전이에요.\n앱을 새로 고친 뒤 다시 시도해 주세요.';

  @override
  String get connectErrSelf => '내 QR이에요.\n상대의 QR을 찍어 주세요.';

  @override
  String get connectErrTimeout => '시간이 지났어요.\n서로의 새 QR을 찍어 주세요.';

  @override
  String get connectErrUnknown => '문제가 생겼어요.\n다시 시도해 주세요.';

  @override
  String get connectFailedTitle => '일촌을 추가하지 못했어요';

  @override
  String get connectGoMine => '내 QR 보여 주기';

  @override
  String get connectJumpPaste => '코드 직접 입력하기';

  @override
  String get connectLead => '직접 만나 서로의 QR을 찍어 주세요.';

  @override
  String get connectLinking => '일촌을 추가하고 있어요';

  @override
  String get connectLinkingBody => '상대가 아직 내 QR을 찍지 않았다면 지금 보여 주세요.\n추가가 끝날 때까지 기다려 주세요.';

  @override
  String get connectMineHint => '상대에게 이 화면을 보여 주세요';

  @override
  String get connectMyQrImageLabel => '일촌 추가용 내 QR 코드';

  @override
  String get connectNameHelper => '나만 보는 이름이에요.\n일촌 목록을 복구하면 이름도 함께 돌아와요.';

  @override
  String get connectNameLabel => '이 사람을 뭐라고 부를까요?';

  @override
  String get connectNamePlaceholder => '예: 강남 밋업 민수';

  @override
  String get connectNameSaveFailed => '일촌은 추가됐지만 이름을 저장하지 못했어요.\n일촌 정보에서 다시 입력해 주세요.';

  @override
  String get connectNoCamera => '카메라가 안 될 때';

  @override
  String get connectPaste => '코드 직접 입력하기';

  @override
  String get connectPasteEmpty => '붙여넣을 코드가 없어요';

  @override
  String get connectPasteHelper => '상대가 복사한 코드를 붙여넣어 주세요.';

  @override
  String get connectPasteLabel => '상대 코드';

  @override
  String get connectPastePlaceholder => 'ilchon:…';

  @override
  String get connectPasteSubmit => '일촌 추가';

  @override
  String get connectPreparing => '준비하는 중이에요';

  @override
  String get connectRetry => '다시 시도';

  @override
  String connectRotatesIn(int s) {
    return '$s초 뒤 새 코드로 바뀌어요';
  }

  @override
  String get connectSaveAndClose => '저장하고 닫기';

  @override
  String get connectSaveFailed => '이름을 저장하지 못했어요';

  @override
  String get connectScanDone => '상대 QR을 확인했어요.\n이제 내 QR을 보여 주세요.';

  @override
  String get connectScanHint => '상대 화면의 QR을 네모 안에 맞춰 주세요';

  @override
  String get connectScanPlaceholder => '휴대폰에서는 카메라가 여기서 열려요.\n이 화면에서는 아래에 상대 코드를 붙여넣어 주세요.';

  @override
  String get connectScannedHint => '상대가 내 QR을 찍으면 일촌 목록에 추가돼요.';

  @override
  String get connectShareOfferHelp => '켜면 방금 추가한 일촌에게 현재 내 매물을 바로 보내요.\n새 매물은 기본으로 공유해요.';

  @override
  String get connectShareOfferTitle => '지금 올린 내 매물도 보내기';

  @override
  String get connectSkip => '나중에 할게요';

  @override
  String get connectStep1 => '상대가 내 QR을 찍기';

  @override
  String get connectStep2 => '내가 상대 QR을 찍기';

  @override
  String get connectStepDone => '완료';

  @override
  String get connectStepTodo => '아직';

  @override
  String get connectStepWaiting => '기다리는 중';

  @override
  String get connectTabMine => '내 QR';

  @override
  String get connectTabScan => '상대 QR 찍기';

  @override
  String get connectTitle => '일촌 추가';

  @override
  String get connectViewLabel => '화면 선택';

  @override
  String get connectWaitingPeer => '상대 확인만 남았어요';

  @override
  String get connectWaitingPeerBody => '이 화면을 닫아도, 상대가 확인하면 일촌 목록에 추가돼요.\n추가되지 않으면 서로의 새 QR을 찍어 주세요.';

  @override
  String get contactsActiveTradesTitle => '진행 중인 대화방';

  @override
  String get contactsAddName => '이름을 붙여 주세요';

  @override
  String get contactsAudienceFailed => '매물 공유 설정을 바꾸지 못했어요';

  @override
  String get contactsBadgeReopening => '다시 여는 중';

  @override
  String get contactsBadgeRestored => '복구됨';

  @override
  String get contactsChannelLabel => '연결 상태';

  @override
  String get contactsChannelOpen => '연결됨';

  @override
  String get contactsChannelReopening => '연결을 다시 여는 중이에요.\n보낸 메시지는 잠시 뒤 이어서 가요.';

  @override
  String get contactsConnect => '일촌 추가';

  @override
  String contactsCount(int n) {
    return '$n명';
  }

  @override
  String get contactsDelete => '일촌 삭제';

  @override
  String get contactsDeleteAction => '일촌 삭제';

  @override
  String get contactsDeleteBody =>
      '상대에게 알리지 않고 앞으로 내 매물을 보내지 않아요. 이미 받은 매물은 상대에게 남아 있을 수 있어요.\n다시 일촌으로 추가하려면 직접 만나 서로의 QR을 찍어야 해요.';

  @override
  String get contactsDeleteConfirm => '삭제';

  @override
  String get contactsDeleteFailed => '일촌을 삭제하지 못했어요';

  @override
  String get contactsDeleteSuccess => '일촌을 삭제했어요';

  @override
  String get contactsDeleteTitle => '일촌 삭제';

  @override
  String get contactsDeleted => '삭제했어요';

  @override
  String get contactsEmptyBody => '직접 만나 서로의 QR을 찍어 일촌을 추가해요.';

  @override
  String get contactsEmptyTitle => '아직 일촌이 없어요';

  @override
  String get contactsIntro => '직접 만나 추가한 일촌을 볼 수 있어요.';

  @override
  String contactsKeyLabel(String key) {
    return '공개키 $key';
  }

  @override
  String get contactsNameHelper => '나만 보는 이름이에요.\n일촌 목록을 복구하면 이름도 함께 돌아와요.';

  @override
  String get contactsNameLabel => '이름';

  @override
  String get contactsNamePlaceholder => '예: 강남 밋업 민수';

  @override
  String get contactsNostrCheck => 'NIP-05 확인';

  @override
  String get contactsNostrInput => '노스터 공개키';

  @override
  String get contactsNostrInvalid => 'npub, nprofile 또는 64자리 16진수 공개키를 입력해 주세요.';

  @override
  String get contactsNostrLink => '연결';

  @override
  String get contactsNostrLoad => '불러오기';

  @override
  String get contactsNostrNotConfirmed => '이 도메인에서 이 계정을 확인하지 못했어요';

  @override
  String get contactsNostrNotFound => '프로필을 불러오지 못했어요.\n공개키와 인터넷 연결을 확인하고 다시 시도해 주세요.';

  @override
  String get contactsNostrPointsHere => '이 도메인이 이 계정을 가리켜요';

  @override
  String get contactsNostrPrivacy =>
      '공개된 노스터 프로필을 이 휴대폰에서만 보여줘요. 상대에게 알리지 않고, 사진도 불러오지 않아요.\n조회할 때 공개 중계 서버 세 곳이 내 IP와 조회한 공개키를 볼 수 있고, NIP-05를 확인하면 그 도메인 서버도 내 IP를 볼 수 있어요.';

  @override
  String get contactsNostrStorageFailed => '이 휴대폰에 저장하지 못했어요.\n브라우저 저장 공간을 확인해 주세요.';

  @override
  String get contactsNostrTitle => '노스터 프로필 연결';

  @override
  String get contactsNostrUnlink => '연결 해제';

  @override
  String get contactsNostrUnnamed => '이름 없는 노스터 프로필';

  @override
  String get contactsNostrWarning => 'npub를 입력한 사람이 정말 그 계정 주인인지는 확인하지 않아요.\n직접 만난 상대에게 물어봐 주세요.';

  @override
  String get contactsOpenRoom => '대화방 열기';

  @override
  String get contactsReceivesCurrentExcluded => '이번 매물 제외 · 다음 매물 받음';

  @override
  String get contactsReceivesLabel => '내 매물 공유';

  @override
  String get contactsReceivesNo => '안 받아요';

  @override
  String get contactsReceivesYes => '받아요';

  @override
  String get contactsSave => '이름 저장';

  @override
  String get contactsSaveFailed => '이름을 저장하지 못했어요';

  @override
  String get contactsSaved => '이름을 저장했어요';

  @override
  String get contactsSearchEmpty => '찾는 일촌이 없어요';

  @override
  String get contactsSearchLabel => '이름으로 찾기';

  @override
  String get contactsSheetTitle => '일촌 관리';

  @override
  String contactsSince(String date) {
    return '$date에 추가';
  }

  @override
  String get contactsTitle => '일촌';

  @override
  String get contactsUnnamed => '이름 없음';

  @override
  String get contactsUnreadBadge => '새 메시지';

  @override
  String get homeActionConnect => '일촌 추가';

  @override
  String get homeActionSettings => '앱 설정';

  @override
  String get homeTabChats => '채팅';

  @override
  String get homeTabContacts => '일촌';

  @override
  String get homeTabOffers => '매물';

  @override
  String get installAndroidBody => '홈 화면에 설치하면 앱처럼 쓸 수 있어요';

  @override
  String get installAndroidButton => '설치하기';

  @override
  String get installAndroidManual => 'Chrome 오른쪽 위 ⋮ 메뉴 → [앱 설치] 또는 [홈 화면에 추가]';

  @override
  String get installCopyLink => '링크 복사';

  @override
  String get installCopyUrlFallback => '복사하지 못했어요. 주소창에서 현재 주소를 직접 복사해 주세요.';

  @override
  String get installGateBody => 'ilchon은 휴대폰에서 쓰는 앱이에요.\n휴대폰 카메라로 QR을 찍어서 열어 주세요.';

  @override
  String get installGateTitle => '휴대폰에서 열어 주세요';

  @override
  String get installInappBody => '지금은 다른 앱 안의 브라우저로 열려 있어요.\n여기서는 일부 기능이 막히거나 데이터가 사라질 수 있어요.';

  @override
  String get installInappMenuHint => '앱 메뉴에 [다른 브라우저로 열기]가 있다면 그걸 눌러도 돼요';

  @override
  String get installInappStep1 => '아래 버튼으로 링크를 복사해요';

  @override
  String get installInappStep2 => 'Safari나 Chrome을 열어요';

  @override
  String get installInappStep3 => '주소창에 붙여 넣고 이동해요';

  @override
  String get installInappTitle => 'Safari나 Chrome에서 열어 주세요';

  @override
  String get installIosContinue => '설치하지 않고 계속하기';

  @override
  String get installIosStep1 => '브라우저의 공유 버튼을 눌러요';

  @override
  String get installIosStep2 => '[홈 화면에 추가]를 눌러요';

  @override
  String get installIosStep3 => '홈 화면에 생긴 ilchon 아이콘으로 열어요';

  @override
  String get installIosTitle => '앱으로 설치하고 시작하세요';

  @override
  String get installIosWarn => '브라우저와 설치한 앱은 데이터를 따로 보관해요.\n여기서 만든 키는 설치한 앱에 없으니, 키를 만들기 전에 먼저 설치해 주세요.';

  @override
  String get installLinkCopied => '링크를 복사했어요';

  @override
  String get installLinkCopyFailed => '복사하지 못했어요. 주소창에서 현재 주소를 직접 복사해 주세요.';

  @override
  String get installManualStepsPrimary => '브라우저 메뉴에서 ‘홈 화면에 추가’를 눌러 설치해 주세요.';

  @override
  String get lockAppName => 'ilchon';

  @override
  String get lockBack => '뒤로';

  @override
  String get lockChooseBody => '앱을 열 때마다 잠금을 풀어야 해요';

  @override
  String get lockChooseNoneDev => '잠금 없이 (개발용)';

  @override
  String get lockChoosePasskey => '얼굴 인식이나 지문으로 잠그기';

  @override
  String get lockChoosePasskeyHelp => '이 기기의 패스키로 잠가요.\n패스키를 지우면 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해야 해요.';

  @override
  String get lockChoosePin => '6자리 PIN으로 잠그기';

  @override
  String get lockChoosePinHelp => '이 기기에서는 얼굴 인식이나 지문 잠금을 쓸 수 없어요.\nPIN을 잊으면 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해야 해요.';

  @override
  String get lockChooseTitle => '키를 어떻게 잠글까요?';

  @override
  String get lockCurrent => '지금 방식';

  @override
  String get lockCurrentPin => '지금 PIN';

  @override
  String get lockErrBusy => '처리 중이에요.\n잠시만 기다려 주세요.';

  @override
  String get lockErrCancelled => '취소했어요.\n다시 시도해 주세요.';

  @override
  String get lockErrCorrupt => '저장된 키가 손상됐어요.\n이 기기의 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.';

  @override
  String get lockErrGeneric => '문제가 생겼어요.\n다시 시도해 주세요.';

  @override
  String get lockErrIdentityExists => '다른 탭에서 이미 키를 만들었어요.\n새로고침해 주세요.';

  @override
  String get lockErrMnemonic => '단어의 철자나 순서가 맞지 않아요.\n다시 확인해 주세요.';

  @override
  String get lockErrNetwork => '인터넷 연결을 확인해 주세요';

  @override
  String get lockErrNotAllowed => '지금은 할 수 없어요.\n새로고침해 주세요.';

  @override
  String get lockErrPasskeyConfirm => '패스키를 만들었어요.\n한 번 더 눌러 얼굴 인식이나 지문으로 확인해 주세요.';

  @override
  String get lockErrPasskeyMismatch => '이 패스키로는 키를 풀 수 없어요.\n처음 잠근 패스키로 다시 시도해 주세요.';

  @override
  String get lockErrPinMismatch => '두 PIN이 달라요';

  @override
  String lockErrPinWait(String time) {
    return '$time 뒤에 다시 입력할 수 있어요';
  }

  @override
  String get lockErrPrf => '이 휴대폰은 얼굴 인식이나 지문 잠금을 지원하지 않아요.\n6자리 PIN으로 잠가 주세요.';

  @override
  String get lockErrPrfUnlock => '이 기기에서 패스키를 읽지 못했어요.\n패스키를 쓸 수 없다면 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.';

  @override
  String get lockErrReauth => '확인한 지 오래됐어요.\n창을 닫고 다시 열어 주세요.';

  @override
  String get lockErrResetFailed => '앱 데이터 삭제를 끝내지 못했어요.\n다른 탭을 닫고 다시 시도해 주세요.';

  @override
  String get lockErrStorageDamaged => '이 휴대폰의 저장 데이터를 읽을 수 없어요';

  @override
  String get lockErrStorageUnavailable => '저장 공간을 읽지 못했어요.\n앱을 다시 열어 주세요.';

  @override
  String get lockErrWeakPin => '같은 숫자나 이어지는 숫자가 아닌 6자리로 정해 주세요';

  @override
  String get lockErrWrongPin => 'PIN이 맞지 않아요';

  @override
  String get lockLockAction => '잠그고 시작하기';

  @override
  String get lockLockSave => '이 방식으로 바꾸기';

  @override
  String get lockLockScope => '잠금을 풀어야 이 휴대폰에 저장된 키, 일촌, 대화, 계좌번호를 읽을 수 있어요.';

  @override
  String get lockNext => '다음';

  @override
  String get lockPasskeyMissingHint => '패스키를 지웠다면 이 기기의 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.';

  @override
  String get lockPathNew => '새로 시작하기';

  @override
  String get lockPathNewHelp => '새 키와 12단어를 만들어요';

  @override
  String get lockPathRestore => '12단어로 복구';

  @override
  String get lockPathRestoreHelp => '키와 백업한 일촌을 복구해요.\n대화와 매물은 돌아오지 않아요.';

  @override
  String get lockPin => 'PIN 6자리';

  @override
  String get lockPinConfirm => 'PIN 한 번 더';

  @override
  String get lockReauthAction => '본인 확인';

  @override
  String get lockReauthPasskeyBody => '내 키를 지키려고 한 번 더 확인해요.\n얼굴 인식이나 지문으로 확인해 주세요.';

  @override
  String get lockReauthPinBody => '계속하려면 PIN을 입력해 주세요';

  @override
  String get lockResetBody =>
      '이 기기의 일촌 앱에서 키, 일촌 목록, 대화, 올린 매물을 삭제해요.\n12단어를 준비해 주세요. 키와 백업된 일촌은 복구할 수 있고, 대화와 올린 매물은 복구되지 않아요.';

  @override
  String get lockResetConfirm => '앱 데이터 삭제';

  @override
  String get lockResetFailed => '앱 데이터를 삭제하지 못했어요';

  @override
  String get lockResetLink => '이 기기의 일촌 앱 데이터 삭제';

  @override
  String get lockResetTitle => '이 기기의 일촌 앱 데이터를 삭제할까요?';

  @override
  String get lockRestoreContinue => '이대로 계속';

  @override
  String lockRestoreCount(int n) {
    return '지금 $n단어예요.\n12단어를 모두 넣어 주세요.';
  }

  @override
  String get lockRestoreField => '12단어';

  @override
  String get lockRestoreHelp => '띄어쓰기로 나눠 순서대로 넣어 주세요';

  @override
  String get lockRestoreNotFound => '이 12단어로 저장된 일촌 목록을 찾지 못했어요.\n12단어를 다시 확인해 주세요.';

  @override
  String lockRestoreNotInList(String list) {
    return '$list번째 단어는 단어 목록에 없어요';
  }

  @override
  String lockRestoreNotInListMany(String list) {
    return '$list번째 단어는 단어 목록에 없어요';
  }

  @override
  String get lockRestoreRetype => '다시 입력';

  @override
  String get lockRestoreTitle => '12단어로 복구';

  @override
  String lockRestoreUnknown(String list) {
    return '$list번째 단어를 확인해 주세요';
  }

  @override
  String lockRestoreUnknownMany(String list) {
    return '$list번째 단어를 확인해 주세요';
  }

  @override
  String get lockSetupIntro => '만난 사람하고만 비트코인을 거래해요.\n먼저 이 휴대폰에 내 키를 만들어요.';

  @override
  String get lockStartNoLockDev => '잠금 없이 시작하기';

  @override
  String get lockUnlock => '잠금 해제';

  @override
  String get lockUnlockPasskeyBody => '얼굴 인식이나 지문으로 잠금을 풀어요';

  @override
  String get lockUnlockPinBody => 'PIN 6자리를 입력해 잠금을 풀어요';

  @override
  String get lockUnlockTitle => '잠겨 있어요';

  @override
  String get lockWordsBody =>
      '휴대폰을 잃어도 이 12단어로 키와 일촌 목록을 복구할 수 있어요.\n12단어를 본 사람은 누구나 내 행세를 할 수 있으니 종이에 적어 나만 아는 곳에 보관해 주세요.';

  @override
  String get lockWordsCheckRequired => '적어 두었다고 체크해 주세요';

  @override
  String get lockWordsCopied => '12단어를 복사했어요';

  @override
  String get lockWordsCopy => '12단어 복사';

  @override
  String get lockWordsCopyFailed => '복사하지 못했어요. 직접 적어 주세요.';

  @override
  String get lockWordsPhishing => '12단어를 묻는 사람이나 링크는 사기예요.\nilchon 앱 밖에서는 12단어를 넣지 마세요.';

  @override
  String get lockWordsSaved => '12단어를 순서대로 적어 두었어요';

  @override
  String get lockWordsTitle => '12단어를 적어 두세요';

  @override
  String get pinForgotLink => 'PIN을 잊으셨나요?';

  @override
  String get pinKeypadClear => '전체 지우기';

  @override
  String get pinKeypadDelete => '지우기';

  @override
  String get pinKeypadShuffle => '키패드 섞기';

  @override
  String get pinSetupSaving => '안전하게 저장하고 있어요';

  @override
  String get pinSetupStep1Title => 'PIN 6자리를 입력해 주세요';

  @override
  String get pinSetupStep2Title => '한 번 더 입력해 주세요';

  @override
  String pinStepProgress(int step) {
    return '$step / 2';
  }

  @override
  String get pinUnlockChecking => '확인하고 있어요';

  @override
  String get pinUnlockPrompt => 'PIN 6자리를 입력해 주세요';

  @override
  String get roomActivePlaceJump => '대화에서 보기';

  @override
  String get roomActivePlacePinned => '지금 거래의 받을 곳';

  @override
  String get roomAddressShared => '받을 주소 메시지를 보냈어요.\n들어왔는지는 지갑에서 확인해 주세요.';

  @override
  String get roomAddressWait => '상대에게 받을 주소를 요청해 주세요.\n받으면 카드의 주소와 금액을 확인하고 지갑에서 보내 주세요.';

  @override
  String get roomAddressWaitDeposit => '받을 주소가 와 있어도 입금을 확인하기 전에는 보내지 마세요';

  @override
  String get roomAgreeAgain => '이전 매물 대신 금액과 가격을 다시 확인해요';

  @override
  String get roomAgreeStep => '금액과 가격 맞추기';

  @override
  String get roomAllDone => '남은 금액이 없어 제안을 내렸어요.\n대화는 계속할 수 있어요.';

  @override
  String get roomAskAccount => '채팅에서 판매자 계좌를 물어봐요';

  @override
  String get roomBuy => '구매';

  @override
  String get roomBuyDone => '비트코인이 들어오면 [거래 완료] 누르기';

  @override
  String get roomBuyDoneOnchain => '지갑에 들어온 것이 보이면 완료로 표시해 주세요.\n온체인은 블록에 담기기까지 10분 넘게 걸릴 수 있어요.';

  @override
  String get roomBuyInvoice => '비트코인 받을 곳 보내기';

  @override
  String get roomBuyInvoiceWallet => '비트코인을 받으려면 지갑이 있어야 해요';

  @override
  String roomBuyRole(String currency) {
    return '나는 $currency를 보내고 sats를 받아요';
  }

  @override
  String roomBuyTransfer(String currency) {
    return '판매자 계좌로 $currency 이체하기';
  }

  @override
  String get roomChipAskAccount => '계좌 물어보기';

  @override
  String get roomChipAskInvoice => '받을 곳 요청하기';

  @override
  String get roomChipSendAccount => '내 계좌 보내기';

  @override
  String get roomCopied => '복사했어요';

  @override
  String get roomCopy => '복사';

  @override
  String get roomCopyAddress => '주소 복사';

  @override
  String get roomCopyAddressOnly => '주소만 복사';

  @override
  String get roomCopyFailed => '복사하지 못했어요';

  @override
  String get roomCopyLink => '링크 복사';

  @override
  String get roomDoneAmountLabel => '거래한 금액';

  @override
  String roomDoneApply(String amount) {
    return '나도 $amount 완료로 표시';
  }

  @override
  String roomDoneAsk(String amount) {
    return '$amount을 거래 완료로 표시하면 되돌릴 수 없어요.\n정말 표시하시겠어요?';
  }

  @override
  String get roomDoneCheckBuyer => '입금 보낸 내역과 비트코인을 받은 지갑 내역을 다시 확인해 주세요.';

  @override
  String get roomDoneCheckSeller => '계좌 입금 금액·입금자명과 비트코인 전송 완료 여부를 확인해 주세요.';

  @override
  String get roomDoneCompleted => '두 사람 모두 완료로 표시했어요.\n거래가 끝났어요.';

  @override
  String get roomDoneConfirm => '완료로 표시';

  @override
  String get roomDoneConfirmShort => '완료로 표시';

  @override
  String get roomDoneConsequence => '내 남은 금액 차감';

  @override
  String get roomDoneDeductMine => '확인하면 내 매물의 남은 금액에서 차감돼요.';

  @override
  String get roomDoneErrPositive => '0보다 큰 금액을 입력해 주세요';

  @override
  String roomDoneErrTooMuch(String amount) {
    return '내 남은 금액 $amount보다 클 수 없어요';
  }

  @override
  String get roomDoneFailed => '완료로 표시하지 못했어요.\n다시 시도해 주세요.';

  @override
  String roomDoneHelper(String amount) {
    return '일부만 거래했으면 실제 거래액만 입력해 주세요.\n내 남은 금액 $amount에서 차감되고, 전액 차감되면 매물을 내려요.';
  }

  @override
  String roomDoneMismatchStatus(String mine, String peer) {
    return '금액이 서로 달라요 (내 입력 $mine / 상대 입력 $peer). 대화로 맞춰 주세요.';
  }

  @override
  String get roomDoneMyConfirmedLabel => '내가 확인할 거래 금액';

  @override
  String get roomDoneNotice1 => '이 앱은 돈을 옮기지 않아요.\n원화는 계좌이체로, 비트코인은 각자의 지갑으로 직접 주고받아요.';

  @override
  String get roomDoneNotice1Onchain => '이 앱은 돈을 옮기지 않아요.\n원화는 계좌이체로, 비트코인은 각자의 지갑으로 직접 주고받아요.';

  @override
  String roomDoneNotice2(String name) {
    return '계좌이체 내역의 입금자명이 $name님의 실제 이름과 일치하는지 꼭 확인해 주세요.';
  }

  @override
  String get roomDoneOk => '거래 완료로 표시했어요';

  @override
  String roomDonePeerMarkedLabel(String amount) {
    return '상대가 표시한 금액: $amount';
  }

  @override
  String get roomDoneSellerFirst => '비트코인을 보낸 뒤에 눌러 주세요.\n누르면 지금 받을 곳이 비활성화돼요.';

  @override
  String get roomDoneTitle => '거래 완료로 표시';

  @override
  String get roomDoneWaiting => '내가 완료로 표시했어요.\n상대가 표시하면 거래가 끝나요.';

  @override
  String roomDoneWaitingStatus(String amount) {
    return '내가 $amount 완료로 표시했어요 · 상대 확인을 기다리고 있어요';
  }

  @override
  String get roomDraftHint => '미리 채워진 첫 인사예요. 바로 보내거나 고쳐서 보낼 수 있어요.';

  @override
  String get roomEmptyBody => '대화를 시작해 보세요.\n거래 금액과 결제 방식을 정해 주세요.';

  @override
  String get roomEmptyEither => '대화를 시작해 보세요.\n매물에 맞는 라이트닝 인보이스나 온체인 주소를 주고받을 수 있어요.';

  @override
  String get roomEmptyOnchain => '대화를 시작해 보세요.\n상대 온체인 주소를 받거나 내 주소를 보낼 수 있어요.';

  @override
  String get roomEmptyTitle => '아직 대화가 없어요';

  @override
  String roomFee(String fee) {
    return '프리미엄 $fee';
  }

  @override
  String get roomInputPlaceholder => '메시지 입력';

  @override
  String get roomInvAnyAmount => '금액 없음';

  @override
  String get roomInvConfirmDeposit => '입금을 확인한 뒤에 열어요.';

  @override
  String get roomInvExpired => '만료됨';

  @override
  String roomInvExpiresAt(String time) {
    return '$time에 만료';
  }

  @override
  String roomInvFiat(String amount) {
    return '내 가격으로 약 $amount';
  }

  @override
  String get roomInvHideQr => 'QR 닫기';

  @override
  String get roomInvInactive => '지금 거래의 받을 곳이 아니에요.\n비트코인을 보내지 마세요.';

  @override
  String get roomInvIssueDifferentAmount => '거래 금액과 달라요.';

  @override
  String get roomInvIssueExpired => '만료된 인보이스예요.\n결제하지 말고 새 인보이스를 받아 주세요.';

  @override
  String roomInvIssueNetwork(String network) {
    return '비트코인 메인넷 인보이스가 아니에요($network).\n결제하지 마세요.';
  }

  @override
  String get roomInvIssueNoAmount => '금액이 들어 있지 않은 인보이스예요.\n지갑에서 합의한 금액을 직접 넣어야 해요.';

  @override
  String get roomInvIssueNoAmountOnchain => '금액이 들어 있지 않은 주소예요.\n지갑에서 합의한 금액을 직접 넣어야 해요.';

  @override
  String get roomInvIssueOver => '거래 금액보다 많이 청구했어요.\n결제 전에 금액을 다시 확인해 주세요.';

  @override
  String get roomInvIssueOverOnchain => '거래 금액보다 많은 금액이 들어 있는 주소예요.\n보내기 전에 금액을 다시 확인해 주세요.';

  @override
  String get roomInvIssueSoon => '곧 만료돼요.\n늦으면 새 인보이스를 받아 주세요.';

  @override
  String get roomInvLabel => '라이트닝 인보이스';

  @override
  String roomInvLeftDays(int n) {
    return '$n일 남음';
  }

  @override
  String roomInvLeftHours(int n) {
    return '$n시간 남음';
  }

  @override
  String roomInvLeftMinutes(int n) {
    return '$n분 남음';
  }

  @override
  String roomInvLeftSeconds(int n) {
    return '$n초 남음';
  }

  @override
  String get roomInvMemo => '보낸 사람 메모';

  @override
  String roomInvMemoQuote(String memo) {
    return '“$memo”';
  }

  @override
  String get roomInvNotPayer => '구매자는 인보이스를 결제하지 않고, 비트코인은 판매자가 보내요.\n결제하라고 하면 이상한 요청이에요.';

  @override
  String get roomInvNotPayerOnchain => '구매자는 이 주소로 보내지 않고, 비트코인은 판매자가 보내요.\n보내라고 하면 이상한 요청이에요.';

  @override
  String get roomInvOpenHint => '복사한 인보이스를 지갑의 보내기 화면에 붙여넣어요. 보내기 전에 입금을 확인해요.';

  @override
  String get roomInvOpenHintOnchain => '복사한 링크를 지갑의 보내기 화면에 붙여넣어요. 주소만 복사했다면 카드의 금액을 입력해요. 보내기 전에 입금을 확인해요.';

  @override
  String get roomInvOpenHintOnchainNoAmount => '복사한 주소를 지갑의 보내기 화면에 붙여넣고 합의한 금액을 입력해요. 보내기 전에 입금을 확인해요.';

  @override
  String get roomInvOpenWallet => '지갑 앱으로 열기';

  @override
  String get roomInvShowQr => 'QR 보기';

  @override
  String get roomInvWalletNotFound => '지갑 앱이 열렸는지 확인할 수 없어요.\n다시 시도하기 전에 지갑에서 송금 내역을 확인해 주세요.';

  @override
  String get roomInvoiceExpiredBuy => '보낸 인보이스가 만료됐어요.\n아직 결제되지 않았다면 지갑에서 새로 만들어 보내 주세요.';

  @override
  String get roomInvoiceExpiredSell => '상대 인보이스가 만료됐어요.\n아직 결제하지 않았다면 새 인보이스를 요청해 주세요.';

  @override
  String get roomInvoiceReceived => '입금을 확인했다면 채팅의 인보이스 카드에서 금액과 만료를 확인하고 [지갑에서 열기]를 눌러 주세요.';

  @override
  String get roomInvoiceShared => '지갑에서 만든 라이트닝 인보이스나 받을 온체인 주소를 붙여넣어 주세요.';

  @override
  String get roomInvoiceWait => '상대에게 인보이스를 요청해 주세요.\n받으면 복사해 지갑에 붙여넣어 주세요.';

  @override
  String get roomInvoiceWaitDeposit => '인보이스가 와 있어도 입금을 확인하기 전에는 결제하지 마세요';

  @override
  String get roomJPY => '엔화';

  @override
  String get roomKRW => '원화';

  @override
  String get roomManualChecks => '앱은 돈을 옮기거나 입금·결제를 확인하지 않아요.\n은행과 내 지갑에서 직접 확인해 주세요.';

  @override
  String get roomMarkDone => '거래 완료';

  @override
  String get roomMe => '나';

  @override
  String get roomMsgAskAccount => '입금할 계좌를 알려 주세요.';

  @override
  String get roomMsgAskInvoice => '비트코인 받을 곳(라이트닝 인보이스나 온체인 주소)을 보내 주세요.';

  @override
  String get roomMsgAskInvoiceLightning => '비트코인 받을 라이트닝 인보이스를 보내 주세요.';

  @override
  String get roomMsgAskInvoiceOnchain => '비트코인 받을 온체인 주소를 보내 주세요.';

  @override
  String get roomMsgSendAccount => '입금 계좌: ';

  @override
  String get roomNeutralHint => '내 거래 제안이 없어요.\n채팅에서 누가 사고파는지, 금액과 가격을 먼저 확인해 주세요.';

  @override
  String get roomNeutralRole => '먼저 거래 방향을 확인해요';

  @override
  String get roomNextSteps => '다음 할 일';

  @override
  String get roomNoBasisHint => '먼저 거래할 매물을 고르거나 채팅으로 금액과 방식을 합의해 주세요.';

  @override
  String get roomNoRate => '시세가 없어요.\n거래할 sats와 가격을 채팅에서 직접 정해 주세요.';

  @override
  String get roomNotMatched => '지금은 이 일촌과 매물이 맞지 않아요.\n대화는 계속할 수 있어요.';

  @override
  String get roomOnchainLabel => '온체인 주소';

  @override
  String get roomOpeningLoading => '대화방을 여는 중이에요';

  @override
  String get roomPartialDone => '완료 금액을 차감했어요.\n남은 금액은 새로 매물을 맞춰 거래해 주세요.';

  @override
  String get roomPasteCheck => '붙여넣었어요.\n금액을 확인한 뒤 보내 주세요.';

  @override
  String get roomPasteDenied => '클립보드를 읽지 못했어요.\n입력칸에 직접 붙여넣어 주세요.';

  @override
  String get roomPasteEmpty => '클립보드가 비어 있어요';

  @override
  String get roomPasteExpired => '이미 만료된 인보이스예요.\n지갑에서 새로 만들어 주세요.';

  @override
  String get roomPasteInvalid => '인보이스 형식이 올바르지 않아요.\n지갑에서 다시 복사해 주세요.';

  @override
  String get roomPasteNetwork => '비트코인 메인넷 인보이스가 아니에요.\n메인넷 지갑에서 만들어 주세요.';

  @override
  String get roomPasteNotInvoice => '라이트닝 인보이스가 아니에요.\nlnbc로 시작하는 인보이스를 복사해 주세요.';

  @override
  String roomPeerBuyer(String name) {
    return '$name님은 구매자';
  }

  @override
  String roomPeerSeller(String name) {
    return '$name님은 판매자';
  }

  @override
  String get roomRateWarningStale => '오래된 시세로 계산했어요. 송금 전 최신 시세를 확인해 주세요.';

  @override
  String get roomRateWarningUnavailable => '시세를 불러오지 못해 환산 금액을 표시할 수 없어요. 대화로 합의해 주세요.';

  @override
  String get roomReceiveEmbeddedAmount => '붙여넣은 요청에 담긴 금액으로 보낼게요.';

  @override
  String get roomReceiveMethodMismatchLightning => '이 거래 조건은 라이트닝만 받아요. 라이트닝 인보이스를 붙여넣어 주세요.';

  @override
  String get roomReceiveMethodMismatchOnchain => '이 거래 조건은 온체인만 받아요. 온체인 주소를 붙여넣어 주세요.';

  @override
  String get roomReceivePromptBoth => '지갑에서 만든 라이트닝 인보이스나 받을 온체인 주소를 붙여넣어 주세요.';

  @override
  String get roomReceivePromptLightning => '지갑에서 만든 라이트닝 인보이스를 붙여넣어 주세요.';

  @override
  String get roomReceivePromptOnchain => '지갑에서 만든 받을 온체인 주소를 붙여넣어 주세요.';

  @override
  String get roomRefLabel => '참고 시세 환산';

  @override
  String roomReopenAt(String time) {
    return '연결을 다시 여는 중이에요.\n$time쯤 다시 이어져요.';
  }

  @override
  String get roomReopenScan => '연결이 아직 다시 열리지 않았어요.\n만나서 QR을 서로 찍으면 바로 이어져요.';

  @override
  String get roomReopenSoon => '연결을 다시 여는 중이에요.\n잠시 뒤 다시 이어져요.';

  @override
  String get roomReqAddressHint => '라이트닝 인보이스 또는 온체인 주소';

  @override
  String get roomReqAddressLabel => '비트코인 받을 곳';

  @override
  String get roomReqAmountLabel => '받을 금액';

  @override
  String get roomReqChanged => '그사이 매물이 바뀌어 보내지 않았어요.\n금액을 다시 확인해 주세요.';

  @override
  String get roomReqCustom => '금액 직접 입력';

  @override
  String get roomReqErrAddrLightning => '라이트닝 인보이스예요.\n여기에는 온체인 주소를 넣어 주세요.';

  @override
  String get roomReqErrAddrTestnet => '테스트넷 주소예요.\n메인넷 주소를 넣어 주세요.';

  @override
  String get roomReqErrAddrTypo => '주소가 한 글자라도 다르면 안 돼요.\n지갑에서 다시 복사해 주세요.';

  @override
  String get roomReqErrAddrUnsupported => '이 종류의 주소는 아직 쓸 수 없어요.\n지갑에서 다른 주소를 받아 주세요.';

  @override
  String get roomReqErrBadAddress => '비트코인 메인넷 온체인 주소를 확인해 주세요.';

  @override
  String get roomReqErrBadLnAddress => '라이트닝 주소 형식이 아니에요';

  @override
  String get roomReqErrMismatch => '받아온 인보이스가 요청과 달라서 보내지 않았어요';

  @override
  String roomReqErrRange(int min, int max) {
    return '이 지갑은 $min~$max sats만 받아요';
  }

  @override
  String get roomReqErrRefused => '지갑 서비스가 인보이스를 만들어 주지 않았어요';

  @override
  String get roomReqErrReused => '이 대화방에서 이미 보낸 주소예요.\n지갑에서 새 주소를 받아 주세요.';

  @override
  String get roomReqErrRoom => '지금은 이 대화방으로 보낼 수 없어요.\n잠시 뒤 다시 시도해 주세요.';

  @override
  String get roomReqErrUnreachable => '지갑 서비스에 연결하지 못했어요';

  @override
  String get roomReqFetching => '지갑 서비스에서 인보이스를 받아오는 중이에요';

  @override
  String get roomReqNoAddress => '설정에 라이트닝 주소를 넣어 두면 앱이 인보이스를 받아와요';

  @override
  String get roomReqNoRate => '시세를 불러오지 못해 금액을 계산할 수 없어요';

  @override
  String get roomReqOnchainManual => '주소를 채팅으로 직접 보내도 돼요';

  @override
  String get roomReqPaste => '붙여넣기';

  @override
  String get roomReqPasteInvoice => '인보이스 직접 붙여넣기';

  @override
  String roomReqPreset(String amount) {
    return '정해진 금액으로 · $amount';
  }

  @override
  String roomReqSats(String sats) {
    return '약 $sats sats';
  }

  @override
  String get roomReqSend => '보내기';

  @override
  String roomReqTooMuch(String max) {
    return '거래 가능 금액($max)까지 보낼 수 있어요';
  }

  @override
  String get roomRoleBuyer => '나는 구매자';

  @override
  String get roomRoleSeller => '나는 판매자';

  @override
  String roomSatsAtBoth(String fee) {
    return '프리미엄 $fee 기준';
  }

  @override
  String roomSatsAtMine(String fee) {
    return '내 프리미엄 기준 $fee';
  }

  @override
  String roomSatsAtTheirs(String fee) {
    return '상대 프리미엄 기준 $fee';
  }

  @override
  String get roomSatsHint => '두 값 사이에서 가격을 정해 보세요';

  @override
  String get roomSatsUnit => 'sats';

  @override
  String get roomSelectOfferMine => '내 매물로 진행';

  @override
  String get roomSelectOfferTheirs => '일촌 매물로 진행';

  @override
  String get roomSell => '판매';

  @override
  String get roomSellAccount => '채팅으로 내 계좌 알려 주기';

  @override
  String get roomSellDone => '전송을 확인한 뒤 [거래 완료] 누르기';

  @override
  String get roomSellPay => '상대 인보이스를 내 라이트닝 지갑으로 결제하기';

  @override
  String get roomSellPayOnchain => '앱은 블록체인을 조회하지 않아요.\n지갑에서 보내기를 마쳤으면 완료로 표시해 주세요.';

  @override
  String get roomSellPayOnchainFee => '온체인 수수료는 보내는 내 지갑이 더해요';

  @override
  String get roomSellPayOnchainTitle => '상대가 보낸 주소로 내 비트코인 지갑에서 보내기';

  @override
  String roomSellPayTo(String name) {
    return '보낼 상대: $name님\n입금자 이름이 이 사람과 같은지 확인한 뒤에 보내 주세요.';
  }

  @override
  String roomSellRole(String currency) {
    return '나는 $currency를 받고 sats를 보내요';
  }

  @override
  String get roomSellVerify => '내 은행에서 입금 확인하기';

  @override
  String get roomSend => '보내기';

  @override
  String get roomSendFailed => '메시지를 보내지 못했어요.\n다시 시도해 주세요.';

  @override
  String get roomSendLightning => '라이트닝 인보이스 보내기';

  @override
  String get roomSendOnchain => '온체인 주소 보내기';

  @override
  String get roomSep => ' · ';

  @override
  String get roomShowEarlier => '이전 메시지 보기';

  @override
  String get roomStatusFailed => '전송 실패 · 다시 보내기';

  @override
  String get roomStatusSending => '보내는 중...';

  @override
  String roomStepGo(int n, String title) {
    return '$n, $title';
  }

  @override
  String roomStepGoChecked(int n, String title) {
    return '$n, $title, 인보이스 보냄';
  }

  @override
  String roomStepGoCheckedOnchain(int n, String title) {
    return '$n, $title, 주소 보냄';
  }

  @override
  String get roomStepNext => '다음';

  @override
  String get roomStepPrev => '이전';

  @override
  String roomStepSummary(int n, int total, String title) {
    return '$n/$total단계 · $title';
  }

  @override
  String get roomStepsLabel => '거래 단계';

  @override
  String get roomSummaryTitle => '거래 조건';

  @override
  String get roomSummaryToggle => '거래 조건 접기/펼치기';

  @override
  String roomSysChangedAmount(String from, String to) {
    return '상대가 매물을 바꿨어요: 금액 $from → $to';
  }

  @override
  String roomSysChangedBoth(String amountFrom, String amountTo, String feeFrom, String feeTo) {
    return '상대가 매물을 바꿨어요: 금액 $amountFrom → $amountTo, 프리미엄 $feeFrom → $feeTo';
  }

  @override
  String roomSysChangedFee(String from, String to) {
    return '상대가 매물을 바꿨어요: 프리미엄 $from → $to';
  }

  @override
  String roomSysDoneMine(String amount) {
    return '$amount 거래를 완료로 표시했어요';
  }

  @override
  String roomSysDoneTheirs(String amount) {
    return '상대가 $amount 거래를 완료로 표시했어요';
  }

  @override
  String get roomSysMatched => '서로 매물이 맞았어요.\n여기서 거래를 이야기해 보세요.';

  @override
  String roomSysMoneyJPY(String amount) {
    return '$amount엔';
  }

  @override
  String roomSysMoneyKRW(String amount) {
    return '$amount원';
  }

  @override
  String roomSysMoneyUSD(String amount) {
    return '\$$amount';
  }

  @override
  String get roomSysReopened => '상대와의 연결이 다시 열렸어요.\n계좌나 주소를 받으면 직접 확인해 주세요.';

  @override
  String roomTooLong(int max) {
    return '메시지가 너무 길어요.\n$max자까지 보낼 수 있어요.';
  }

  @override
  String get roomTradable => '거래 가능 금액';

  @override
  String roomTradableShort(String amount) {
    return '$amount 거래 가능';
  }

  @override
  String get roomUSD => '달러';

  @override
  String get roomUnavailableBody => '이 일촌의 대화방을 열 수 없어요. 일촌 목록으로 돌아가 다시 확인해 주세요.';

  @override
  String get roomUnnamed => '이름 없는 일촌';

  @override
  String get roomVerifyName => '입금자명이 상대 본인인지 꼭 확인해 주세요';

  @override
  String get roomWalletOpenUncertain => '지갑 앱이 열렸는지 확인할 수 없어요.\n지갑에서 먼저 송금 내역을 확인한 뒤 다시 시도하거나 주소를 복사해 주세요.';

  @override
  String get roomWalletRetryOpen => '다시 열기';

  @override
  String get roomWriteAccount => '계좌 메시지 쓰기';

  @override
  String get settingsAppTitle => '앱 설정';

  @override
  String get settingsBackupCheckingBody => '중계 서버에 저장된 사본을 직접 읽어 확인해요.';

  @override
  String get settingsBackupCheckingTitle => '백업 상태를 확인하고 있어요';

  @override
  String get settingsBackupEmptyBody => '일촌을 추가하면 중계 서버에 암호화해 자동으로 백업해요.';

  @override
  String get settingsBackupEmptyTitle => '백업할 일촌이 아직 없어요';

  @override
  String get settingsBackupExportFailed => '백업 파일을 저장하지 못했어요.';

  @override
  String get settingsBackupExportFile => '백업 파일 저장';

  @override
  String get settingsBackupExported => '암호화된 백업 파일을 저장했어요.';

  @override
  String get settingsBackupIdleBody => '지금 확인을 누르면 중계 서버에 사본이 있는지 직접 확인해요.';

  @override
  String get settingsBackupIdleTitle => '백업 상태를 아직 확인하지 않았어요';

  @override
  String get settingsBackupImportFile => '백업 파일 불러오기';

  @override
  String get settingsBackupImportInvalid => '이 계정으로 열 수 없는 손상되었거나 다른 키의 백업 파일이에요.';

  @override
  String settingsBackupImported(int count) {
    return '$count명의 일촌을 백업 파일에서 불러왔어요.';
  }

  @override
  String get settingsBackupImportedNone => '백업 파일 확인을 마쳤어요. 새로 추가할 일촌은 없어요.';

  @override
  String settingsBackupLastChecked(String date) {
    return '마지막 확인 $date';
  }

  @override
  String get settingsBackupNewerBody => '최신 버전으로 업데이트한 뒤 다시 확인해 주세요.';

  @override
  String get settingsBackupNewerTitle => '더 새 버전의 백업이 있어요';

  @override
  String get settingsBackupPartialTitle => '일촌 목록 백업이 일부만 저장됐어요';

  @override
  String settingsBackupRelayCount(int total, int verified) {
    return '중계 서버 $total곳 중 $verified곳에 저장되어 있어요.';
  }

  @override
  String get settingsBackupTitle => '일촌 목록 백업';

  @override
  String get settingsBackupUnavailableBody => '인터넷 연결을 확인한 뒤 다시 확인하거나 백업 파일을 저장해 두세요.';

  @override
  String get settingsBackupUnavailableTitle => '중계 서버 백업을 확인하지 못했어요';

  @override
  String get settingsBackupVerifiedTitle => '일촌 목록이 백업됐어요';

  @override
  String get settingsBackupVerifyNow => '지금 확인';

  @override
  String get settingsClose => '닫기';

  @override
  String get settingsCopied => '복사 완료';

  @override
  String get settingsCopy => '복사';

  @override
  String get settingsCopyFailed => '복사하지 못했어요';

  @override
  String get settingsHideKey => '공개키 숨기기';

  @override
  String get settingsLanguage => '언어';

  @override
  String get settingsLegalDraftNote => '첫 출시용 안내 초안이에요. 정식 법률 검토와 약관은 추후 반영할 예정이에요.';

  @override
  String get settingsLegalPrivacyBody =>
      '전화번호, 계좌번호, 대화와 거래 내역은 중앙 서버에 수집·저장하지 않고 이 기기에 암호화해 보관해요.\n다만 메시지와 일촌 백업 전달, 시세 조회를 위해 Nostr 중계 서버와 시세 API에 접속할 때 기기 IP가 해당 서버에 노출될 수 있고, 암호화된 이벤트의 방 식별자·크기·시각은 중계 서버가 볼 수 있어요.\n기기를 지우거나 초기화하기 전에 12단어를 반드시 안전한 곳에 적어 보관해 주세요.';

  @override
  String get settingsLegalPrivacyHeading => '개인정보 처리 안내';

  @override
  String get settingsLegalRow => '이용 안내 및 개인정보';

  @override
  String get settingsLegalTermsBody =>
      'ilchon은 중앙 서버, 중개, 에스크로, 자산 보관 없이 일촌과 직접 거래하도록 돕는 도구예요.\n비트코인 전송, 원화 입금 확인, 거래 상대방 판단은 모두 본인 책임으로 진행해 주세요.';

  @override
  String get settingsLegalTermsHeading => '거래와 책임 안내';

  @override
  String get settingsLegalTitle => '이용 안내 및 개인정보';

  @override
  String get settingsLimit1 => '에스크로가 없어요.\n상대를 믿고 거래해야 해요.';

  @override
  String get settingsLimit2 => '계좌 이체는 은행이 볼 수 있어요';

  @override
  String get settingsLimit3 => '작정한 일촌은 방향을 바꿔 가며 내 거래 방향을 떠볼 수 있어요';

  @override
  String get settingsLimit4 => '대화와 매물은 이 휴대폰에만 있어요.\n12단어로 복구해도 지난 대화는 돌아오지 않아요.';

  @override
  String get settingsLimit5 => '아직 초기 개발 단계인 소프트웨어를 바탕으로 만들었어요';

  @override
  String get settingsLimitsTitle => '한계';

  @override
  String get settingsLnChecking => '주소를 확인하는 중이에요';

  @override
  String get settingsLnConfirmBody =>
      '앱이 이 지갑 서비스에 직접 요청해 주소를 확인하고, 대화방에서 인보이스를 받을 때도 여기에 요청해요. 그 서비스는 내 IP 주소와 요청 시각, 금액을 봐요.\n라이트닝 주소는 일촌에게 보내지 않아요.';

  @override
  String get settingsLnConfirmOk => '확인하고 저장';

  @override
  String get settingsLnConfirmTitle => '이 지갑 서비스에 확인할까요?';

  @override
  String get settingsLnErrBadAddress => '라이트닝 주소 형식이 아니에요';

  @override
  String get settingsLnErrRefused => '지갑 서비스가 인보이스를 만들어 주지 않았어요';

  @override
  String get settingsLnErrSave => '저장하지 못했어요.\n다시 시도해 주세요.';

  @override
  String get settingsLnErrUnreachable => '지갑 서비스에 연결하지 못했어요';

  @override
  String get settingsLnHelper => '지갑 앱에 있는 이름@도메인 주소예요.\n넣어 두면 대화방에서 인보이스를 앱이 받아와요.';

  @override
  String get settingsLnNone => '넣지 않음';

  @override
  String get settingsLnRemove => '삭제';

  @override
  String get settingsLnRemoved => '라이트닝 주소를 삭제했어요';

  @override
  String get settingsLnSave => '저장';

  @override
  String get settingsLnSaved => '라이트닝 주소를 저장했어요';

  @override
  String get settingsLnTitle => '라이트닝 주소';

  @override
  String get settingsLockChange => '잠금 방식 바꾸기';

  @override
  String get settingsLockChanged => '잠금 방식을 바꿨어요';

  @override
  String get settingsLockMethod => '잠금 방식';

  @override
  String get settingsLockNone => '잠금 없음 (개발용)';

  @override
  String get settingsLockNoneBadge => '암호화 안 됨';

  @override
  String get settingsLockNow => '지금 잠그기';

  @override
  String get settingsLockPasskey => '얼굴 인식 / 지문';

  @override
  String get settingsLockPin => 'PIN';

  @override
  String get settingsLockSave => '이 방식으로 바꾸기';

  @override
  String get settingsLockUnknown => '알 수 없음';

  @override
  String get settingsNpub => '내 공개키 (npub)';

  @override
  String get settingsRelayAdd => '추가';

  @override
  String get settingsRelayAddAnyway => '그래도 추가';

  @override
  String get settingsRelayAddHelp => '기본 중계 서버는 실제 테스트를 통과한 곳이에요.\n다른 중계 서버를 넣으면 앱이 먼저 한도를 확인해요.';

  @override
  String get settingsRelayAddLabel => '다른 중계 서버 추가';

  @override
  String get settingsRelayApply => '저장하고 다시 시작';

  @override
  String get settingsRelayApplyBody => '앱이 다시 시작돼요. 새 설정은 내 연락용 정보와 앞으로 만드는 대화에 쓰여요.\n이미 있는 대화는 만들 때의 중계 서버를 계속 써요.';

  @override
  String get settingsRelayApplyNote => '바꾼 설정은 저장하고 다시 시작해야 적용돼요';

  @override
  String get settingsRelayApplyTitle => '중계 서버 목록을 바꿀까요?';

  @override
  String get settingsRelayCheck => '확인';

  @override
  String get settingsRelayCheckLimit => '이 확인은 중계 서버가 공개한 정보만 봐요.\n실제로 메시지를 받아 주는지는 써 봐야 알 수 있어요.';

  @override
  String get settingsRelayCheckOk => '알려진 문제가 없어요';

  @override
  String get settingsRelayCount => '연결된 중계 서버';

  @override
  String get settingsRelayDefaults => '기본 중계 서버로 되돌리기';

  @override
  String get settingsRelayDefaultsBody =>
      '앱이 다시 시작돼요. 직접 고른 중계 서버 목록은 삭제되고, 내 연락용 정보와 앞으로 만드는 대화에 기본 중계 서버가 쓰여요.\n이미 있는 대화는 만들 때의 중계 서버를 계속 써요.';

  @override
  String get settingsRelayDefaultsConfirm => '되돌리고 다시 시작';

  @override
  String get settingsRelayDefaultsTitle => '기본 중계 서버로 되돌릴까요?';

  @override
  String get settingsRelayErrDup => '이미 목록에 있는 중계 서버예요';

  @override
  String get settingsRelayErrHost => '공개된 중계 서버 주소만 쓸 수 있어요.\nIP 주소, localhost, 내부망 주소는 쓸 수 없어요.';

  @override
  String settingsRelayErrMax(int n) {
    return '중계 서버는 최대 $n곳까지 쓸 수 있어요';
  }

  @override
  String settingsRelayErrMin(int n) {
    return '중계 서버는 최소 $n곳이 있어야 해요';
  }

  @override
  String get settingsRelayErrSave => '목록을 저장하지 못했어요.\n브라우저 저장 공간을 확인해 주세요.';

  @override
  String get settingsRelayErrUrl => 'wss://로 시작하는 중계 서버 주소를 입력해 주세요';

  @override
  String get settingsRelayFallbackNow => '고른 중계 서버가 응답하지 않아 지금은 기본 중계 서버를 쓰고 있어요';

  @override
  String settingsRelayMinNote(int n) {
    return '중계 서버는 최소 $n곳이 있어야 해요.\n한 곳이 멈춰도 동작하도록요.';
  }

  @override
  String get settingsRelayName => '이름';

  @override
  String get settingsRelayNew => '추가 예정';

  @override
  String get settingsRelayNoDefault =>
      '기본 중계 서버가 없으면 기본 서버를 쓰는 일촌에게 초대와 메시지가 늦거나 닿지 않을 수 있어요.\n기본 중계 서버를 하나 이상 남겨 두는 걸 권해요.';

  @override
  String get settingsRelayOff => '끊김';

  @override
  String get settingsRelayOn => '연결됨';

  @override
  String settingsRelayRemove(String host) {
    return '$host 제거';
  }

  @override
  String get settingsRelayRow => '중계 서버';

  @override
  String get settingsRelaySize => '메시지 크기 한도';

  @override
  String get settingsRelaySoftware => '소프트웨어';

  @override
  String get settingsRelayStatusConnected => '연결됨';

  @override
  String get settingsRelayStatusConnecting => '연결 중';

  @override
  String get settingsRelayStatusOffline => '오프라인';

  @override
  String get settingsRelayStrict => '자동으로 넘어가지 않기';

  @override
  String get settingsRelayStrictHelp => '고른 중계 서버가 모두 응답하지 않아도 기본 중계 서버로 넘어가지 않고 연결 화면에서 기다려요.';

  @override
  String get settingsRelaySubs => '구독 한도';

  @override
  String get settingsRelayUnknown => '알 수 없음';

  @override
  String get settingsRelayWarnAuthRequired => '인증을 요구하는 중계 서버예요.\n지금 앱은 이런 중계 서버에서 초대를 받지 못해요.';

  @override
  String get settingsRelayWarnFewSubscriptions => '구독 한도가 낮아요.\n일촌이 많아지면 일부 대화가 아무 표시 없이 메시지를 못 받을 수 있어요.';

  @override
  String get settingsRelayWarnNoInfo => '중계 서버 정보를 가져오지 못했어요.\n꺼져 있거나 정보를 공개하지 않는 중계 서버일 수 있어요.';

  @override
  String get settingsRelayWarnPaymentRequired => '유료 중계 서버예요.\n메시지마다 일회용 키를 쓰는 방식이라 메시지가 거절돼요.';

  @override
  String get settingsRelayWarnRestrictedWrites => '허락된 사람만 쓸 수 있는 중계 서버예요.\n일회용 키로 보낸 메시지가 거절될 수 있어요.';

  @override
  String get settingsRelayWarnSmallMessages => '메시지 크기 한도가 작아요.\n사람이 많은 방의 초대가 거절될 수 있어요.';

  @override
  String get settingsRelaysEmpty => '중계 서버 정보가 아직 없어요';

  @override
  String get settingsRelockHelp => '앱을 떠난 뒤 설정한 시간이 지나면 다시 잠겨요.\n잠금을 풀고 최근 보던 흐름으로 돌아갈 수 있어요.';

  @override
  String settingsRelockMin(int n) {
    return '$n분';
  }

  @override
  String get settingsRelockSaveFailed => '자동 잠금 시간을 저장하지 못했어요';

  @override
  String get settingsRelockTitle => '자동 잠금';

  @override
  String get settingsReset => '이 기기의 일촌 앱 데이터 삭제';

  @override
  String get settingsResetBody =>
      '이 기기의 일촌 앱에서 키, 일촌 목록, 대화, 올린 매물을 삭제해요.\n12단어를 준비해 주세요. 키와 백업된 일촌은 복구할 수 있고, 대화와 올린 매물은 복구되지 않아요.';

  @override
  String get settingsResetConfirm => '앱 데이터 삭제';

  @override
  String get settingsResetFailed => '앱 데이터를 삭제하지 못했어요';

  @override
  String get settingsResetFailedTabs => '앱 데이터 삭제를 끝내지 못했어요.\n다른 탭을 닫고 다시 시도해 주세요.';

  @override
  String get settingsResetHelp => '이 기기의 일촌 앱에서 키, 일촌 목록, 대화, 올린 매물을 삭제해요.';

  @override
  String get settingsResetTitle => '이 기기의 일촌 앱 데이터를 삭제할까요?';

  @override
  String get settingsRevealKey => '공개키 보기';

  @override
  String get settingsSecAbout => '앱 정보';

  @override
  String get settingsSecAdvanced => '고급';

  @override
  String get settingsSecDanger => '앱 데이터 삭제';

  @override
  String get settingsSecDisplay => '화면';

  @override
  String get settingsSecGeneral => '일반';

  @override
  String get settingsSecKey => '내 키';

  @override
  String get settingsSecProtect => '키 보호';

  @override
  String get settingsSecReceive => '받기';

  @override
  String get settingsSecSupport => '문의';

  @override
  String get settingsSecretWords => '12단어 보기';

  @override
  String get settingsSee1 => '중계 서버는 암호문만 봐요.\n누가 무엇을 얼마에 거래하려는지 알 수 없어요.';

  @override
  String get settingsSee2 => '내가 고른 일촌만 내 매물을 볼 수 있어요.\n뺀 일촌과 삭제한 일촌에게는 이후 매물을 보내지 않아요.';

  @override
  String get settingsSee3 => '방향이 반대이고 통화가 같은 일촌만 금액과 프리미엄을 봐요';

  @override
  String get settingsSeeTitle => '누가 무엇을 보나요';

  @override
  String get settingsSupportBody =>
      '문제가 생기면 기록을 복사해 전달해 주세요.\n앱이 스스로 보내지 않고, 기록에는 거래와 일촌 내용 없이 앱 상태와 연결 상태 같은 기술 정보만 담겨요.';

  @override
  String get settingsSupportCopy => '문의 기록 복사';

  @override
  String settingsSupportVersion(String v) {
    return '버전 $v';
  }

  @override
  String get settingsTheme => '테마';

  @override
  String get settingsThemeDark => '어두운 테마';

  @override
  String get settingsThemeLight => '밝은 테마';

  @override
  String get settingsThemeTitle => '테마 선택';

  @override
  String get settingsTitle => '설정';

  @override
  String get settingsWordsPinWait => 'PIN을 여러 번 틀렸어요.\n잠시 뒤에 다시 입력해 주세요.';

  @override
  String get settingsWordsSheetTitle => '내 12단어';

  @override
  String get settingsWordsSheetWarn => '이 12단어를 본 사람은 누구나 내 행세를 할 수 있어요.\n사진을 찍거나 메신저에 붙여 넣지 마세요.';

  @override
  String get setupLeaveDiscardRestoreBody => '처음으로 돌아가면 복구한 내용을 다시 입력해야 해요.';

  @override
  String get setupLeaveDiscardTitle => '지금 돌아가면 입력 내용이 사라져요';

  @override
  String get setupLeaveDiscardWordsBody => '처음으로 돌아가면 방금 확인한 12단어는 더 이상 사용할 수 없어요.';

  @override
  String get setupRestoreContinue => '이대로 이어가기';

  @override
  String get setupRestoreContinueUnchecked => '확인 없이 이어가기';

  @override
  String get setupRestoreDamagedBody => '중계 서버에 저장된 백업이 손상됐어요. 다시 시도해 주세요.';

  @override
  String get setupRestoreDamagedTitle => '백업을 읽을 수 없어요';

  @override
  String get setupRestoreFoundBody => 'PIN을 정하면 백업한 일촌이 돌아와요.\n복구한 일촌에게는 매물 공유가 꺼져 있어요.';

  @override
  String get setupRestoreFoundTitle => '백업을 찾았어요';

  @override
  String get setupRestoreFromFile => '백업 파일로 복구';

  @override
  String get setupRestoreNetworkBody => '백업을 확인하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.\n확인 없이 이어가면 일촌은 돌아오지 않아요.';

  @override
  String get setupRestoreNetworkTitle => '백업을 확인하지 못했어요';

  @override
  String get setupRestoreNewerBody => '최신 버전으로 업데이트한 뒤 다시 복구해 주세요.';

  @override
  String get setupRestoreNewerTitle => '백업이 더 새 버전이에요';

  @override
  String get setupRestoreNothingBody =>
      '이 12단어로 만든 백업을 찾지 못했어요.\n계속하면 같은 키로 시작해요. 직접 만났을 때 ‘일촌 추가’에서 서로의 QR을 다시 찍어 주세요.';

  @override
  String get setupRestoreNothingTitle => '찾은 백업이 없어요';

  @override
  String get setupRestoreRetry => '다시 확인';

  @override
  String get setupRestoreSearching => '백업을 찾는 중이에요';

  @override
  String get setupRestoreSearchingBody => '중계 서버에서 이 12단어로 만든 백업이 있는지 확인해요.\n화면을 닫지 말고 잠시만 기다려 주세요.';

  @override
  String get setupWalletSeparateNote => '일촌에서 안전하게 대화할 내 키를 만들어요. 비트코인 송금·보관에는 별도 지갑 앱이 필요해요.';

  @override
  String get shellBanner => '초기 버전 · 실제 거래는 본인 책임';

  @override
  String get shellBootErrorBody => '시작하지 못했어요.\n다시 시도해 주세요.';

  @override
  String get shellBootErrorTab => '이미 다른 탭에서 열려 있어요.\n그 탭을 닫고 다시 시도해 주세요.';

  @override
  String get shellBootErrorTitle => '시작하지 못했어요';

  @override
  String get shellBootLine => '여는 중이에요';

  @override
  String get shellBootSlow => '조금 오래 걸리고 있어요';

  @override
  String get shellBootTitle => 'ilchon';

  @override
  String get shellConnBody => '연결되면 저절로 이어져요';

  @override
  String get shellConnRelaySettings => '중계 서버 설정';

  @override
  String get shellConnStrict => '직접 고른 중계 서버만 쓰도록 설정되어 있어요';

  @override
  String get shellConnTitle => '인터넷 연결을 확인해 주세요';

  @override
  String get shellCrashBody => '화면을 표시하지 못했어요.\n새로고침해 주세요.';

  @override
  String get shellCrashReload => '새로고침';

  @override
  String get shellCrashTitle => '문제가 생겼어요';

  @override
  String get shellInstallAndroidTitle => '앱으로 설치하고 시작하세요';

  @override
  String get shellIntro1 => '직접 만나 서로의 QR을 찍은 사람하고만 거래해요';

  @override
  String get shellIntro2 => '내가 올린 매물은 내가 고른 일촌에게만 보내요';

  @override
  String get shellIntro3 => '일촌 전용 서버도, 계정도 없어요.\n대화는 중계 서버를 거쳐 암호화돼 오가요.';

  @override
  String get shellIntroDismiss => '안내 닫기';

  @override
  String get shellIntroTitle => '일촌끼리만 거래해요';

  @override
  String get shellOfflineBanner => '오프라인이에요. 연결이 돌아온 뒤 실패한 메시지는 다시 보내 주세요.';

  @override
  String get shellReload => '새로고침';

  @override
  String get shellReplacedBody => '이 기기에서 계속 쓰려면 일촌 앱 데이터를 삭제한 뒤 12단어로 다시 복구해 주세요.\n내가 복구한 적이 없다면 12단어가 새었을 수 있어요.';

  @override
  String get shellReplacedRestore => '12단어로 다시 복구';

  @override
  String get shellReplacedTitle => '다른 휴대폰에서 복구되어 이 휴대폰은 더 쓸 수 없어요';

  @override
  String get shellResetFailedAgain => '앱 데이터 삭제를 끝내지 못했어요.\n다른 탭을 모두 닫았는지 확인해 주세요.';

  @override
  String get shellResetFailedBody => '이 기기에 일촌 앱 데이터 일부가 남아 있어요.\n다른 탭을 닫고 다시 삭제해 주세요.';

  @override
  String get shellResetFailedTitle => '앱 데이터 삭제를 끝내지 못했어요';

  @override
  String get shellResetRetry => '삭제 다시 시도';

  @override
  String get shellRetry => '다시 시도';

  @override
  String get shellSplashLoading => '불러오고 있어요';

  @override
  String get shellSplashSlow => '시간이 오래 걸리고 있어요.\n눌러서 새로고침해 주세요.';

  @override
  String get shellStorageDamagedBody => '이 기기에 저장된 일촌 앱 데이터가 손상됐어요.\n앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.';

  @override
  String get shellStorageDamagedTitle => '저장 데이터를 읽을 수 없어요';

  @override
  String get shellStorageQuotaBody => '휴대폰의 저장 공간을 확보한 뒤 앱을 다시 열어 주세요.';

  @override
  String get shellStorageQuotaTitle => '저장 공간이 부족해요';

  @override
  String get shellStorageReset => '앱 데이터 삭제';

  @override
  String get shellStorageResetFailed => '앱 데이터를 삭제하지 못했어요.\n다시 시도해 주세요.';

  @override
  String get shellStorageUnavailableBody => '앱을 다시 열어 주세요.\n계속되면 사파리나 크롬으로 열어 주세요.';

  @override
  String get shellStorageUnavailableTitle => '저장 공간을 읽지 못했어요';

  @override
  String get shellStoreNewerBody => '이 앱보다 새 버전으로 저장된 데이터라서 지금은 열 수 없어요.\n새로고침해서 최신 버전으로 열어 주세요.';

  @override
  String get shellStoreNewerTitle => '이 휴대폰의 저장 데이터가 더 새 버전이에요';

  @override
  String get shellTabBoard => '매물';

  @override
  String get shellTabContacts => '일촌';

  @override
  String get shellTabSettings => '설정';

  @override
  String get uiBack => '뒤로';

  @override
  String get uiCancel => '취소';

  @override
  String get uiClose => '닫기';

  @override
  String get uiConfirm => '확인';

  @override
  String get uiCopyLogCopied => '복사했어요';

  @override
  String get uiCopyLogCopy => '기록 복사';

  @override
  String get uiCopyLogFailed => '복사하지 못했어요';

  @override
  String get uiLoading => '불러오는 중';

  @override
  String get uiQrCode => 'QR 코드';
}
