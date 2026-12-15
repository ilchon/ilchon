// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'ilchon_localizations_en.dart';
import 'ilchon_localizations_ja.dart';
import 'ilchon_localizations_ko.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of IlchonLocalizations
/// returned by `IlchonLocalizations.of(context)`.
///
/// Applications need to include `IlchonLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/ilchon_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: IlchonLocalizations.localizationsDelegates,
///   supportedLocales: IlchonLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the IlchonLocalizations.supportedLocales
/// property.
abstract class IlchonLocalizations {
  IlchonLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static IlchonLocalizations? of(BuildContext context) {
    return Localizations.of<IlchonLocalizations>(context, IlchonLocalizations);
  }

  static const LocalizationsDelegate<IlchonLocalizations> delegate = _IlchonLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('ja'), Locale('ko')];

  /// 새 일촌 기존 매물 미공유 상태 설명
  ///
  /// In ko, this message translates to:
  /// **'현재 매물에는 포함되지 않았어요.\n다음 매물은 기본으로 공유해요.'**
  String get audienceExcludedCurrentNote;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'바꾸지 못했어요.\n잠시 뒤에 다시 시도해 주세요.'**
  String get audienceFailed;

  /// 받는 일촌을 변경하는 시점 안내
  ///
  /// In ko, this message translates to:
  /// **'스위치를 바꾸면 현재 올린 매물과 다음 매물에 바로 적용돼요.'**
  String get audienceImmediateNote;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'켜 둔 일촌에게만 내 매물 알림이 가요'**
  String get audienceIntro;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'백업에서 돌아온 일촌이라 꺼져 있어요.\n켜면 내 매물이 가요.'**
  String get audienceRestoredNote;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'내 매물을 받을 일촌'**
  String get audienceTitle;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'구매'**
  String get boardActionBuy;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'판매'**
  String get boardActionSell;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+1만'**
  String get boardAddJPY0;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+5만'**
  String get boardAddJPY1;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+10만'**
  String get boardAddJPY2;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+50만'**
  String get boardAddJPY3;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+1만'**
  String get boardAddKRW0;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+5만'**
  String get boardAddKRW1;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+10만'**
  String get boardAddKRW2;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+100만'**
  String get boardAddKRW3;

  /// 사토시 빠른 입력 버튼 1
  ///
  /// In ko, this message translates to:
  /// **'+1만 sats'**
  String get boardAddSats0;

  /// 사토시 빠른 입력 버튼 2
  ///
  /// In ko, this message translates to:
  /// **'+5만 sats'**
  String get boardAddSats1;

  /// 사토시 빠른 입력 버튼 3
  ///
  /// In ko, this message translates to:
  /// **'+10만 sats'**
  String get boardAddSats2;

  /// 사토시 빠른 입력 버튼 4
  ///
  /// In ko, this message translates to:
  /// **'+100만 sats'**
  String get boardAddSats3;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+10'**
  String get boardAddUSD0;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+50'**
  String get boardAddUSD1;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+100'**
  String get boardAddUSD2;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'+500'**
  String get boardAddUSD3;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'비트코인을 얼마어치 거래할지 적어요'**
  String get boardAmountHelper;

  /// 사토시 수량 입력 도움말
  ///
  /// In ko, this message translates to:
  /// **'거래할 비트코인 수량을 사토시(sats)로 적어요'**
  String get boardAmountHelperSats;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'금액'**
  String get boardAmountLabel;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'받는 일촌'**
  String get boardAudience;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'맞는 판매자를 눌러 방을 열어요.\n받을 라이트닝 인보이스를 보내요.'**
  String get boardBuyerHint;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'맞는 판매자를 눌러 방을 열어요.\n받을 곳(라이트닝 인보이스나 온체인 주소)을 보내요.'**
  String get boardBuyerHintAny;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'맞는 판매자를 눌러 방을 열어요.\n받을 온체인 주소를 보내요.'**
  String get boardBuyerHintOnchain;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'방향, 단위, 거래 방식을 바꾸면 바뀐 매물이 고른 일촌에게 다시 전달돼요.'**
  String get boardChangeWarn;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'맞는 일촌을 찾으면 여기에 보여요'**
  String get boardCheckingBody;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌을 확인하고 있어요'**
  String get boardCheckingTitle;

  /// 조건을 받을 일촌 선택 버튼
  ///
  /// In ko, this message translates to:
  /// **'받을 일촌 선택'**
  String get boardChooseViewers;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'구매'**
  String get boardColBuy;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'판매'**
  String get boardColSell;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가'**
  String get boardConnect;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가'**
  String get boardConnectFirst;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'엔화'**
  String get boardCurJPY;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'원화'**
  String get boardCurKRW;

  /// 사토시 단위 이름
  ///
  /// In ko, this message translates to:
  /// **'사토시'**
  String get boardCurSats;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'달러'**
  String get boardCurUSD;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'통화'**
  String get boardCurrencyLabel;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'수정'**
  String get boardEdit;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'고른 일촌에게만 암호화해 보내요.\n원하지 않는 일촌은 뺄 수 있어요.'**
  String get boardEmptyBody;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'직접 만나 서로의 QR을 찍어 일촌을 추가해요.\n매물을 올리면 고른 일촌에게 전달돼요.'**
  String get boardEmptyNoContacts;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물을 올리기 전에는 아무것도 보이지 않아요'**
  String get boardEmptyTitle;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'금액을 0보다 크게 적어 주세요'**
  String get boardErrAmount;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'프리미엄은 −50%에서 +50% 사이로 적어 주세요'**
  String get boardErrFee;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'금액이나 프리미엄이 허용 범위를 벗어났어요.\n금액을 줄이고, 프리미엄은 −50%에서 +50% 사이로 적어 주세요.'**
  String get boardErrRange;

  /// 매물 만료 일수 표시
  ///
  /// In ko, this message translates to:
  /// **'{days}일 뒤 자동 만료'**
  String boardExpiresDays(int days);

  /// 매물 만료 시간 표시
  ///
  /// In ko, this message translates to:
  /// **'{hours}시간 뒤 자동 만료'**
  String boardExpiresHours(int hours);

  /// 1시간 미만 만료 표시
  ///
  /// In ko, this message translates to:
  /// **'곧 자동 만료돼요'**
  String get boardExpiresSoon;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'시세보다 비싸게는 +, 싸게는 −로 적어요'**
  String get boardFeeHelper;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'프리미엄 (시세 대비 %)'**
  String get boardFeeLabel;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'부호 바꾸기'**
  String get boardFlipSign;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'내 매물은 내가 고른 일촌에게만 보내며, 일촌이 아닌 사람은 볼 수 없어요'**
  String get boardFootnote;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'시세'**
  String get boardMarket;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'금액·프리미엄만 바꿔도 바뀐 매물이 고른 일촌에게 바로 반영돼요'**
  String get boardMatchesKept;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'하나는 꼭 골라야 해요'**
  String get boardMethodHint;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'거래 방식'**
  String get boardMethodLabel;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'내 매물'**
  String get boardMine;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'올려 둔 매물이 없어요'**
  String get boardMyEmpty;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'아직 일촌이 없어요.\n직접 만나 추가한 일촌에게 매물을 보낼 수 있어요.'**
  String get boardNoContacts;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'아직 일촌이 없어요'**
  String get boardNoContactsTitle;

  /// 조건 수정 시 다시 전달되는 범위 안내
  ///
  /// In ko, this message translates to:
  /// **'바뀐 매물은 내가 고른 일촌에게 다시 전달돼요.'**
  String get boardOfferEditNotice;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'{side} · {currency}'**
  String boardOfferMeta(String side, String currency);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'{side} · {currency} · {method}'**
  String boardOfferMetaMethod(String side, String currency, String method);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'라이트닝만'**
  String get boardOnlyLightning;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'온체인만'**
  String get boardOnlyOnchain;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'눌러서 대화방 열기'**
  String get boardOpenRoomHint;

  /// 조건 목록, 거래 요청 첫 인사
  ///
  /// In ko, this message translates to:
  /// **'안녕하세요, {amount}어치 사고 싶어요. 가능할까요?'**
  String boardOpeningBuy(String amount);

  /// 조건 목록, 거래 요청 첫 인사
  ///
  /// In ko, this message translates to:
  /// **'안녕하세요, {amount}어치 팔고 싶어요. 가능할까요?'**
  String boardOpeningSell(String amount);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'엔화 ¥'**
  String get boardOptJPY;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'원화 ₩'**
  String get boardOptKRW;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'라이트닝'**
  String get boardOptLightning;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'온체인'**
  String get boardOptOnchain;

  /// 사토시 선택지
  ///
  /// In ko, this message translates to:
  /// **'사토시 (sats)'**
  String get boardOptSats;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'달러 \$'**
  String get boardOptUSD;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물 올리기'**
  String get boardPost;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물을 올리지 못했어요.\n잠시 뒤에 다시 시도해 주세요.'**
  String get boardPostFailed;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물을 올렸어요'**
  String get boardPosted;

  /// 받은 매물 등록 경과 일수
  ///
  /// In ko, this message translates to:
  /// **'{days}일 전 등록'**
  String boardPostedDaysAgo(int days);

  /// 받은 매물 등록 경과 시간
  ///
  /// In ko, this message translates to:
  /// **'{hours}시간 전 등록'**
  String boardPostedHoursAgo(int hours);

  /// 방금 등록한 매물 표시
  ///
  /// In ko, this message translates to:
  /// **'방금 등록'**
  String get boardPostedJustNow;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'{amount}어치를 시세 {fee}에 사요'**
  String boardPreviewBuy(String amount, String fee);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'{amount}어치를 시세대로 사요'**
  String boardPreviewBuyFlat(String amount);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'금액을 적으면 여기에 미리 보여요'**
  String get boardPreviewEmpty;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'지금 시세로 약 {sats} sats'**
  String boardPreviewSats(String sats);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'{amount}어치를 시세 {fee}에 팔아요'**
  String boardPreviewSell(String amount, String fee);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'{amount}어치를 시세대로 팔아요'**
  String boardPreviewSellFlat(String amount);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌 {asked}명 중 {answered}명 확인했어요'**
  String boardProgress(int asked, int answered);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌 {asked}명 모두 확인했어요'**
  String boardProgressAll(int asked);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌 한 명을 확인했어요'**
  String get boardProgressAllOne;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌 {asked}명 중 {answered}명 확인했어요'**
  String boardProgressOne(int asked, int answered);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌에게 조용히 물어보고 있어요'**
  String get boardProgressStarting;

  /// 현재 참고 시세 표시
  ///
  /// In ko, this message translates to:
  /// **'참고 시세 · 1 BTC ≈ {amount}'**
  String boardRateLabel(String amount);

  /// 시세 재시도 버튼
  ///
  /// In ko, this message translates to:
  /// **'시세 다시 확인'**
  String get boardRateRetry;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'1 BTC ≈ {list}'**
  String boardRates(String list);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'시세를 확인할 수 없어 sats 예상 수량은 표시하지 않아요'**
  String get boardRatesUnavailable;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌이 올린 매물'**
  String get boardReceivedTitle;

  /// 참고 원화 환산 금액
  ///
  /// In ko, this message translates to:
  /// **'지금 시세로 약 {amount}'**
  String boardRefKrw(String amount);

  /// 시세 불러오는 중 안내
  ///
  /// In ko, this message translates to:
  /// **'시세를 불러오는 중이에요.'**
  String get boardRefLoading;

  /// 참고 사토시 환산 수량
  ///
  /// In ko, this message translates to:
  /// **'지금 시세로 약 {sats} sats'**
  String boardRefSats(String sats);

  /// 오래된 시세 경고
  ///
  /// In ko, this message translates to:
  /// **'마지막으로 확인한 시세 기준이에요. 거래 전 최신 시세를 확인해 주세요.'**
  String get boardRefStale;

  /// 시세 조회 실패 안내
  ///
  /// In ko, this message translates to:
  /// **'시세를 불러오지 못했어요. 입력한 금액만 매물에 표시돼요.'**
  String get boardRefUnavailable;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'≈ {sats} sats'**
  String boardSats(String sats);

  /// 사토시 수량 형식
  ///
  /// In ko, this message translates to:
  /// **'{sats} sats'**
  String boardSatsUnit(String sats);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'맞는 구매자를 눌러 방을 열어요.\n입금을 확인한 뒤 인보이스에 비트코인을 보내요.'**
  String get boardSellerHint;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'맞는 구매자를 눌러 방을 열어요.\n입금을 확인한 뒤 상대가 보낸 받을 곳으로 비트코인을 보내요.'**
  String get boardSellerHintAny;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'맞는 구매자를 눌러 방을 열어요.\n입금을 확인한 뒤 상대 주소로 비트코인을 보내요.'**
  String get boardSellerHintOnchain;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌 {count}명에게 보내는 중이에요'**
  String boardSendSending(int count);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'고른 일촌에게 모두 보냈어요'**
  String get boardSendSent;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물 수정하기'**
  String get boardSheetEdit;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물 올리기'**
  String get boardSheetNew;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'올린 매물은 내가 고른 일촌에게만 암호화해 보내요'**
  String get boardSheetPrivacy;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'비트코인을 주고받으려면 비트코인 지갑이 있어야 해요'**
  String get boardSheetWallet;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'{currency}를 주고 비트코인을 받아요'**
  String boardSideBuy(String currency);

  /// 사토시 구매 방향 설명
  ///
  /// In ko, this message translates to:
  /// **'비트코인을 사고 원화를 보내요'**
  String get boardSideBuySats;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'방향'**
  String get boardSideLabel;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'비트코인을 주고 {currency}를 받아요'**
  String boardSideSell(String currency);

  /// 사토시 판매 방향 설명
  ///
  /// In ko, this message translates to:
  /// **'비트코인을 보내고 원화를 받아요'**
  String get boardSideSellSats;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'금액 가까운 순'**
  String get boardSortAmount;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'프리미엄 유리한 순'**
  String get boardSortFee;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'정렬'**
  String get boardSortLabel;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'등록됨 · 일촌에게 보내는 중 {answered}/{asked}'**
  String boardStatusChecking(int answered, int asked);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'등록됨 · 맞는 일촌 {count}명'**
  String boardStatusMatchOne(int count);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'등록됨 · 맞는 일촌 {count}명'**
  String boardStatusMatches(int count);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'등록됨 · 일촌 추가 필요'**
  String get boardStatusNoContacts;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'등록됨 · 맞는 일촌 없음'**
  String get boardStatusNoMatch;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'수정하기'**
  String get boardSubmitEdit;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물 올리기'**
  String get boardSubmitNew;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물'**
  String get boardTitle;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'거래 가능'**
  String get boardTradable;

  /// 매물 올리기 단위 선택 라벨
  ///
  /// In ko, this message translates to:
  /// **'거래 단위'**
  String get boardUnitLabel;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물을 수정했어요'**
  String get boardUpdated;

  /// 매물을 볼 일촌 안내
  ///
  /// In ko, this message translates to:
  /// **'일촌을 추가하면 내 매물을 보낼 수 있어요.'**
  String get boardViewersAdd;

  /// 매물을 볼 일촌 안내
  ///
  /// In ko, this message translates to:
  /// **'받을 일촌 선택'**
  String get boardViewersChoose;

  /// 매물을 볼 일촌 안내
  ///
  /// In ko, this message translates to:
  /// **'받을 일촌 {count}명'**
  String boardViewersCount(int count);

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'일촌이 매물을 올리면 여기에 나타나요'**
  String get boardWaitBody;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'아직 올라온 매물이 없어요'**
  String get boardWaitTitle;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'내리기'**
  String get boardWithdraw;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'내 매물을 받은 일촌의 매물 목록에서도 사라져요.'**
  String get boardWithdrawBody;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물을 내리지 못했어요.\n잠시 뒤에 다시 시도해 주세요.'**
  String get boardWithdrawFailed;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물을 내릴까요?'**
  String get boardWithdrawTitle;

  /// 조건 목록, 조건 올리기
  ///
  /// In ko, this message translates to:
  /// **'매물을 내렸어요'**
  String get boardWithdrawn;

  /// 조건 목록에서 일촌이 없을 때의 안내
  ///
  /// In ko, this message translates to:
  /// **'직접 만나 QR을 찍어 일촌을 추가하면 서로 매물을 주고받고 거래할 수 있어요.'**
  String get boardZeroContactsBody;

  /// 조건 목록에서 일촌이 없을 때의 제목
  ///
  /// In ko, this message translates to:
  /// **'아직 추가한 일촌이 없어요'**
  String get boardZeroContactsTitle;

  /// 채팅 목록 완료 미리보기
  ///
  /// In ko, this message translates to:
  /// **'{amount} 거래 완료 표시'**
  String chatsDonePreview(String amount);

  /// 채팅 목록 빈 화면 안내
  ///
  /// In ko, this message translates to:
  /// **'매물이나 일촌에서 대화를 시작해 보세요.'**
  String get chatsEmptyBody;

  /// 채팅 목록 기본 미리보기
  ///
  /// In ko, this message translates to:
  /// **'아직 주고받은 메시지가 없어요'**
  String get chatsEmptyPreview;

  /// 채팅 목록 빈 화면 제목
  ///
  /// In ko, this message translates to:
  /// **'진행 중인 대화가 없어요'**
  String get chatsEmptyTitle;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대가 아직 내 QR을 찍지 않았다면 내 QR을 보여 주세요.'**
  String get connectAlreadyBody;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'이미 일촌이에요'**
  String get connectAlreadyTitle;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'다른 앱이 카메라를 쓰고 있어요.\n아래에 코드를 붙여넣어 주세요.'**
  String get connectCamBusy;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'카메라 권한이 꺼져 있어요.\n권한을 켜거나 아래에 코드를 붙여넣어 주세요.'**
  String get connectCamDenied;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'카메라를 허용하거나 아래에 코드를 붙여넣어 주세요.'**
  String get connectCamDismissed;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'카메라를 쓰지 못했어요.\n다시 시도하거나 아래에 코드를 붙여넣어 주세요.'**
  String get connectCamFailed;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'코드를 붙여넣거나 HTTPS로 열어 주세요.'**
  String get connectCamHttps;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'카메라를 찾지 못했어요.\n아래에 코드를 붙여넣어 주세요.'**
  String get connectCamNone;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'카메라를 쓸 수 없어요. 아래에 코드를 붙여넣어 주세요.'**
  String get connectCamUnavailable;

  /// 카메라를 켜기 전 안내
  ///
  /// In ko, this message translates to:
  /// **'카메라로 상대의 QR을 찍어요.'**
  String get connectCameraIntro;

  /// 카메라 권한을 요청하는 동안 보이는 안내
  ///
  /// In ko, this message translates to:
  /// **'브라우저에서 카메라를 허용해 주세요.'**
  String get connectCameraRequest;

  /// 카메라 권한을 거부했을 때 보이는 안내
  ///
  /// In ko, this message translates to:
  /// **'브라우저의 이 사이트 설정에서 카메라를 허용해 주세요.'**
  String get connectCameraSettings;

  /// QR 스캔에 쓸 카메라를 여는 버튼
  ///
  /// In ko, this message translates to:
  /// **'카메라 켜기'**
  String get connectCameraStart;

  /// 카메라 권한 요청이나 QR 스캔을 멈추는 버튼
  ///
  /// In ko, this message translates to:
  /// **'카메라 끄기'**
  String get connectCameraStop;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get connectClose;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'코드를 복사했어요'**
  String get connectCopied;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'코드 복사'**
  String get connectCopy;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'복사하지 못했어요'**
  String get connectCopyFailed;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'이제 서로 매물을 주고받고 대화방에서 거래할 수 있어요.'**
  String get connectDoneBody;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'일촌을 추가했어요'**
  String get connectDoneTitle;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'코드가 만료됐어요.\n상대의 새 QR을 다시 찍어 주세요.'**
  String get connectErrExpired;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가용 QR이 아니에요.\n상대의 일촌 추가 화면에 뜬 QR을 찍어 주세요.'**
  String get connectErrInvalid;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'인터넷 연결을 확인하고 다시 시도해 주세요.'**
  String get connectErrNetwork;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대 앱이 더 새 버전이에요.\n앱을 새로 고친 뒤 다시 시도해 주세요.'**
  String get connectErrPeerNewer;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'내 QR이에요.\n상대의 QR을 찍어 주세요.'**
  String get connectErrSelf;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'시간이 지났어요.\n서로의 새 QR을 찍어 주세요.'**
  String get connectErrTimeout;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'문제가 생겼어요.\n다시 시도해 주세요.'**
  String get connectErrUnknown;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'일촌을 추가하지 못했어요'**
  String get connectFailedTitle;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'내 QR 보여 주기'**
  String get connectGoMine;

  /// 상대 코드 입력란으로 이동하는 버튼
  ///
  /// In ko, this message translates to:
  /// **'코드 직접 입력하기'**
  String get connectJumpPaste;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'직접 만나 서로의 QR을 찍어 주세요.'**
  String get connectLead;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'일촌을 추가하고 있어요'**
  String get connectLinking;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대가 아직 내 QR을 찍지 않았다면 지금 보여 주세요.\n추가가 끝날 때까지 기다려 주세요.'**
  String get connectLinkingBody;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대에게 이 화면을 보여 주세요'**
  String get connectMineHint;

  /// 일촌 추가 화면에 표시되는 내 QR 이미지의 접근성 이름
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가용 내 QR 코드'**
  String get connectMyQrImageLabel;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'나만 보는 이름이에요.\n일촌 목록을 복구하면 이름도 함께 돌아와요.'**
  String get connectNameHelper;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'이 사람을 뭐라고 부를까요?'**
  String get connectNameLabel;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'예: 강남 밋업 민수'**
  String get connectNamePlaceholder;

  /// 일촌 추가 성공 뒤 이름 저장 실패 안내
  ///
  /// In ko, this message translates to:
  /// **'일촌은 추가됐지만 이름을 저장하지 못했어요.\n일촌 정보에서 다시 입력해 주세요.'**
  String get connectNameSaveFailed;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'카메라가 안 될 때'**
  String get connectNoCamera;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'코드 직접 입력하기'**
  String get connectPaste;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'붙여넣을 코드가 없어요'**
  String get connectPasteEmpty;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대가 복사한 코드를 붙여넣어 주세요.'**
  String get connectPasteHelper;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대 코드'**
  String get connectPasteLabel;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'ilchon:…'**
  String get connectPastePlaceholder;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가'**
  String get connectPasteSubmit;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'준비하는 중이에요'**
  String get connectPreparing;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'다시 시도'**
  String get connectRetry;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'{s}초 뒤 새 코드로 바뀌어요'**
  String connectRotatesIn(int s);

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'저장하고 닫기'**
  String get connectSaveAndClose;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'이름을 저장하지 못했어요'**
  String get connectSaveFailed;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대 QR을 확인했어요.\n이제 내 QR을 보여 주세요.'**
  String get connectScanDone;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대 화면의 QR을 네모 안에 맞춰 주세요'**
  String get connectScanHint;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'휴대폰에서는 카메라가 여기서 열려요.\n이 화면에서는 아래에 상대 코드를 붙여넣어 주세요.'**
  String get connectScanPlaceholder;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대가 내 QR을 찍으면 일촌 목록에 추가돼요.'**
  String get connectScannedHint;

  /// 일촌 추가 시 조건 공유 스위치 설명
  ///
  /// In ko, this message translates to:
  /// **'켜면 방금 추가한 일촌에게 현재 내 매물을 바로 보내요.\n새 매물은 기본으로 공유해요.'**
  String get connectShareOfferHelp;

  /// 일촌을 추가할 때 현재 조건을 함께 보낼지 고르는 스위치
  ///
  /// In ko, this message translates to:
  /// **'지금 올린 내 매물도 보내기'**
  String get connectShareOfferTitle;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'나중에 할게요'**
  String get connectSkip;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대가 내 QR을 찍기'**
  String get connectStep1;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'내가 상대 QR을 찍기'**
  String get connectStep2;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'완료'**
  String get connectStepDone;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'아직'**
  String get connectStepTodo;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'기다리는 중'**
  String get connectStepWaiting;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'내 QR'**
  String get connectTabMine;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대 QR 찍기'**
  String get connectTabScan;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가'**
  String get connectTitle;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'화면 선택'**
  String get connectViewLabel;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'상대 확인만 남았어요'**
  String get connectWaitingPeer;

  /// 연결(QR)
  ///
  /// In ko, this message translates to:
  /// **'이 화면을 닫아도, 상대가 확인하면 일촌 목록에 추가돼요.\n추가되지 않으면 서로의 새 QR을 찍어 주세요.'**
  String get connectWaitingPeerBody;

  /// 일촌 탭의 진행 중인 대화 목록 제목
  ///
  /// In ko, this message translates to:
  /// **'진행 중인 대화방'**
  String get contactsActiveTradesTitle;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름을 붙여 주세요'**
  String get contactsAddName;

  /// 일촌 상세에서 조건 공유 설정 변경 실패 안내
  ///
  /// In ko, this message translates to:
  /// **'매물 공유 설정을 바꾸지 못했어요'**
  String get contactsAudienceFailed;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'다시 여는 중'**
  String get contactsBadgeReopening;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'복구됨'**
  String get contactsBadgeRestored;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'연결 상태'**
  String get contactsChannelLabel;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'연결됨'**
  String get contactsChannelOpen;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'연결을 다시 여는 중이에요.\n보낸 메시지는 잠시 뒤 이어서 가요.'**
  String get contactsChannelReopening;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가'**
  String get contactsConnect;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'{n}명'**
  String contactsCount(int n);

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'일촌 삭제'**
  String get contactsDelete;

  /// 일촌 상세의 삭제 버튼
  ///
  /// In ko, this message translates to:
  /// **'일촌 삭제'**
  String get contactsDeleteAction;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'상대에게 알리지 않고 앞으로 내 매물을 보내지 않아요. 이미 받은 매물은 상대에게 남아 있을 수 있어요.\n다시 일촌으로 추가하려면 직접 만나 서로의 QR을 찍어야 해요.'**
  String get contactsDeleteBody;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'삭제'**
  String get contactsDeleteConfirm;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'일촌을 삭제하지 못했어요'**
  String get contactsDeleteFailed;

  /// 일촌 삭제 성공 안내
  ///
  /// In ko, this message translates to:
  /// **'일촌을 삭제했어요'**
  String get contactsDeleteSuccess;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'일촌 삭제'**
  String get contactsDeleteTitle;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'삭제했어요'**
  String get contactsDeleted;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'직접 만나 서로의 QR을 찍어 일촌을 추가해요.'**
  String get contactsEmptyBody;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'아직 일촌이 없어요'**
  String get contactsEmptyTitle;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'직접 만나 추가한 일촌을 볼 수 있어요.'**
  String get contactsIntro;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'공개키 {key}'**
  String contactsKeyLabel(String key);

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'나만 보는 이름이에요.\n일촌 목록을 복구하면 이름도 함께 돌아와요.'**
  String get contactsNameHelper;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름'**
  String get contactsNameLabel;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'예: 강남 밋업 민수'**
  String get contactsNamePlaceholder;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'NIP-05 확인'**
  String get contactsNostrCheck;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'노스터 공개키'**
  String get contactsNostrInput;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'npub, nprofile 또는 64자리 16진수 공개키를 입력해 주세요.'**
  String get contactsNostrInvalid;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'연결'**
  String get contactsNostrLink;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'불러오기'**
  String get contactsNostrLoad;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이 도메인에서 이 계정을 확인하지 못했어요'**
  String get contactsNostrNotConfirmed;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'프로필을 불러오지 못했어요.\n공개키와 인터넷 연결을 확인하고 다시 시도해 주세요.'**
  String get contactsNostrNotFound;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이 도메인이 이 계정을 가리켜요'**
  String get contactsNostrPointsHere;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'공개된 노스터 프로필을 이 휴대폰에서만 보여줘요. 상대에게 알리지 않고, 사진도 불러오지 않아요.\n조회할 때 공개 중계 서버 세 곳이 내 IP와 조회한 공개키를 볼 수 있고, NIP-05를 확인하면 그 도메인 서버도 내 IP를 볼 수 있어요.'**
  String get contactsNostrPrivacy;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이 휴대폰에 저장하지 못했어요.\n브라우저 저장 공간을 확인해 주세요.'**
  String get contactsNostrStorageFailed;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'노스터 프로필 연결'**
  String get contactsNostrTitle;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'연결 해제'**
  String get contactsNostrUnlink;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름 없는 노스터 프로필'**
  String get contactsNostrUnnamed;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'npub를 입력한 사람이 정말 그 계정 주인인지는 확인하지 않아요.\n직접 만난 상대에게 물어봐 주세요.'**
  String get contactsNostrWarning;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'대화방 열기'**
  String get contactsOpenRoom;

  /// 일촌 상세에서 이번 매물만 제외된 상태 요약
  ///
  /// In ko, this message translates to:
  /// **'이번 매물 제외 · 다음 매물 받음'**
  String get contactsReceivesCurrentExcluded;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'내 매물 공유'**
  String get contactsReceivesLabel;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'안 받아요'**
  String get contactsReceivesNo;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'받아요'**
  String get contactsReceivesYes;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름 저장'**
  String get contactsSave;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름을 저장하지 못했어요'**
  String get contactsSaveFailed;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름을 저장했어요'**
  String get contactsSaved;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'찾는 일촌이 없어요'**
  String get contactsSearchEmpty;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름으로 찾기'**
  String get contactsSearchLabel;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'일촌 관리'**
  String get contactsSheetTitle;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'{date}에 추가'**
  String contactsSince(String date);

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'일촌'**
  String get contactsTitle;

  /// 일촌 목록
  ///
  /// In ko, this message translates to:
  /// **'이름 없음'**
  String get contactsUnnamed;

  /// 이 기기에서 아직 보지 않은 메시지 표시
  ///
  /// In ko, this message translates to:
  /// **'새 메시지'**
  String get contactsUnreadBadge;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'일촌 추가'**
  String get homeActionConnect;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'앱 설정'**
  String get homeActionSettings;

  /// 하단 채팅 탭 이름
  ///
  /// In ko, this message translates to:
  /// **'채팅'**
  String get homeTabChats;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'일촌'**
  String get homeTabContacts;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'매물'**
  String get homeTabOffers;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'홈 화면에 설치하면 앱처럼 쓸 수 있어요'**
  String get installAndroidBody;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'설치하기'**
  String get installAndroidButton;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'Chrome 오른쪽 위 ⋮ 메뉴 → [앱 설치] 또는 [홈 화면에 추가]'**
  String get installAndroidManual;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'링크 복사'**
  String get installCopyLink;

  /// 설치 링크를 복사할 수 없을 때의 대안
  ///
  /// In ko, this message translates to:
  /// **'복사하지 못했어요. 주소창에서 현재 주소를 직접 복사해 주세요.'**
  String get installCopyUrlFallback;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'ilchon은 휴대폰에서 쓰는 앱이에요.\n휴대폰 카메라로 QR을 찍어서 열어 주세요.'**
  String get installGateBody;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'휴대폰에서 열어 주세요'**
  String get installGateTitle;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'지금은 다른 앱 안의 브라우저로 열려 있어요.\n여기서는 일부 기능이 막히거나 데이터가 사라질 수 있어요.'**
  String get installInappBody;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'앱 메뉴에 [다른 브라우저로 열기]가 있다면 그걸 눌러도 돼요'**
  String get installInappMenuHint;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'아래 버튼으로 링크를 복사해요'**
  String get installInappStep1;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'Safari나 Chrome을 열어요'**
  String get installInappStep2;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'주소창에 붙여 넣고 이동해요'**
  String get installInappStep3;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'Safari나 Chrome에서 열어 주세요'**
  String get installInappTitle;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'설치하지 않고 계속하기'**
  String get installIosContinue;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'브라우저의 공유 버튼을 눌러요'**
  String get installIosStep1;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'[홈 화면에 추가]를 눌러요'**
  String get installIosStep2;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'홈 화면에 생긴 ilchon 아이콘으로 열어요'**
  String get installIosStep3;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'앱으로 설치하고 시작하세요'**
  String get installIosTitle;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'브라우저와 설치한 앱은 데이터를 따로 보관해요.\n여기서 만든 키는 설치한 앱에 없으니, 키를 만들기 전에 먼저 설치해 주세요.'**
  String get installIosWarn;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'링크를 복사했어요'**
  String get installLinkCopied;

  /// 설치 안내
  ///
  /// In ko, this message translates to:
  /// **'복사하지 못했어요. 주소창에서 현재 주소를 직접 복사해 주세요.'**
  String get installLinkCopyFailed;

  /// 브라우저에서 앱을 수동 설치하는 방법
  ///
  /// In ko, this message translates to:
  /// **'브라우저 메뉴에서 ‘홈 화면에 추가’를 눌러 설치해 주세요.'**
  String get installManualStepsPrimary;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'ilchon'**
  String get lockAppName;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'뒤로'**
  String get lockBack;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'앱을 열 때마다 잠금을 풀어야 해요'**
  String get lockChooseBody;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'잠금 없이 (개발용)'**
  String get lockChooseNoneDev;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'얼굴 인식이나 지문으로 잠그기'**
  String get lockChoosePasskey;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 패스키로 잠가요.\n패스키를 지우면 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해야 해요.'**
  String get lockChoosePasskeyHelp;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'6자리 PIN으로 잠그기'**
  String get lockChoosePin;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 기기에서는 얼굴 인식이나 지문 잠금을 쓸 수 없어요.\nPIN을 잊으면 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해야 해요.'**
  String get lockChoosePinHelp;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'키를 어떻게 잠글까요?'**
  String get lockChooseTitle;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'지금 방식'**
  String get lockCurrent;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'지금 PIN'**
  String get lockCurrentPin;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'처리 중이에요.\n잠시만 기다려 주세요.'**
  String get lockErrBusy;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'취소했어요.\n다시 시도해 주세요.'**
  String get lockErrCancelled;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'저장된 키가 손상됐어요.\n이 기기의 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.'**
  String get lockErrCorrupt;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'문제가 생겼어요.\n다시 시도해 주세요.'**
  String get lockErrGeneric;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'다른 탭에서 이미 키를 만들었어요.\n새로고침해 주세요.'**
  String get lockErrIdentityExists;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'단어의 철자나 순서가 맞지 않아요.\n다시 확인해 주세요.'**
  String get lockErrMnemonic;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'인터넷 연결을 확인해 주세요'**
  String get lockErrNetwork;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'지금은 할 수 없어요.\n새로고침해 주세요.'**
  String get lockErrNotAllowed;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'패스키를 만들었어요.\n한 번 더 눌러 얼굴 인식이나 지문으로 확인해 주세요.'**
  String get lockErrPasskeyConfirm;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 패스키로는 키를 풀 수 없어요.\n처음 잠근 패스키로 다시 시도해 주세요.'**
  String get lockErrPasskeyMismatch;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'두 PIN이 달라요'**
  String get lockErrPinMismatch;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'{time} 뒤에 다시 입력할 수 있어요'**
  String lockErrPinWait(String time);

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 휴대폰은 얼굴 인식이나 지문 잠금을 지원하지 않아요.\n6자리 PIN으로 잠가 주세요.'**
  String get lockErrPrf;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 기기에서 패스키를 읽지 못했어요.\n패스키를 쓸 수 없다면 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.'**
  String get lockErrPrfUnlock;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'확인한 지 오래됐어요.\n창을 닫고 다시 열어 주세요.'**
  String get lockErrReauth;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제를 끝내지 못했어요.\n다른 탭을 닫고 다시 시도해 주세요.'**
  String get lockErrResetFailed;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 휴대폰의 저장 데이터를 읽을 수 없어요'**
  String get lockErrStorageDamaged;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'저장 공간을 읽지 못했어요.\n앱을 다시 열어 주세요.'**
  String get lockErrStorageUnavailable;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'같은 숫자나 이어지는 숫자가 아닌 6자리로 정해 주세요'**
  String get lockErrWeakPin;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'PIN이 맞지 않아요'**
  String get lockErrWrongPin;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'잠그고 시작하기'**
  String get lockLockAction;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 방식으로 바꾸기'**
  String get lockLockSave;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'잠금을 풀어야 이 휴대폰에 저장된 키, 일촌, 대화, 계좌번호를 읽을 수 있어요.'**
  String get lockLockScope;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get lockNext;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'패스키를 지웠다면 이 기기의 일촌 앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.'**
  String get lockPasskeyMissingHint;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'새로 시작하기'**
  String get lockPathNew;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'새 키와 12단어를 만들어요'**
  String get lockPathNewHelp;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어로 복구'**
  String get lockPathRestore;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'키와 백업한 일촌을 복구해요.\n대화와 매물은 돌아오지 않아요.'**
  String get lockPathRestoreHelp;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'PIN 6자리'**
  String get lockPin;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'PIN 한 번 더'**
  String get lockPinConfirm;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'본인 확인'**
  String get lockReauthAction;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'내 키를 지키려고 한 번 더 확인해요.\n얼굴 인식이나 지문으로 확인해 주세요.'**
  String get lockReauthPasskeyBody;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'계속하려면 PIN을 입력해 주세요'**
  String get lockReauthPinBody;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 일촌 앱에서 키, 일촌 목록, 대화, 올린 매물을 삭제해요.\n12단어를 준비해 주세요. 키와 백업된 일촌은 복구할 수 있고, 대화와 올린 매물은 복구되지 않아요.'**
  String get lockResetBody;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제'**
  String get lockResetConfirm;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터를 삭제하지 못했어요'**
  String get lockResetFailed;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 일촌 앱 데이터 삭제'**
  String get lockResetLink;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 일촌 앱 데이터를 삭제할까요?'**
  String get lockResetTitle;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이대로 계속'**
  String get lockRestoreContinue;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'지금 {n}단어예요.\n12단어를 모두 넣어 주세요.'**
  String lockRestoreCount(int n);

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어'**
  String get lockRestoreField;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'띄어쓰기로 나눠 순서대로 넣어 주세요'**
  String get lockRestoreHelp;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'이 12단어로 저장된 일촌 목록을 찾지 못했어요.\n12단어를 다시 확인해 주세요.'**
  String get lockRestoreNotFound;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'{list}번째 단어는 단어 목록에 없어요'**
  String lockRestoreNotInList(String list);

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'{list}번째 단어는 단어 목록에 없어요'**
  String lockRestoreNotInListMany(String list);

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'다시 입력'**
  String get lockRestoreRetype;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어로 복구'**
  String get lockRestoreTitle;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'{list}번째 단어를 확인해 주세요'**
  String lockRestoreUnknown(String list);

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'{list}번째 단어를 확인해 주세요'**
  String lockRestoreUnknownMany(String list);

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'만난 사람하고만 비트코인을 거래해요.\n먼저 이 휴대폰에 내 키를 만들어요.'**
  String get lockSetupIntro;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'잠금 없이 시작하기'**
  String get lockStartNoLockDev;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'잠금 해제'**
  String get lockUnlock;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'얼굴 인식이나 지문으로 잠금을 풀어요'**
  String get lockUnlockPasskeyBody;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'PIN 6자리를 입력해 잠금을 풀어요'**
  String get lockUnlockPinBody;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'잠겨 있어요'**
  String get lockUnlockTitle;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'휴대폰을 잃어도 이 12단어로 키와 일촌 목록을 복구할 수 있어요.\n12단어를 본 사람은 누구나 내 행세를 할 수 있으니 종이에 적어 나만 아는 곳에 보관해 주세요.'**
  String get lockWordsBody;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'적어 두었다고 체크해 주세요'**
  String get lockWordsCheckRequired;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어를 복사했어요'**
  String get lockWordsCopied;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어 복사'**
  String get lockWordsCopy;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'복사하지 못했어요. 직접 적어 주세요.'**
  String get lockWordsCopyFailed;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어를 묻는 사람이나 링크는 사기예요.\nilchon 앱 밖에서는 12단어를 넣지 마세요.'**
  String get lockWordsPhishing;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어를 순서대로 적어 두었어요'**
  String get lockWordsSaved;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'12단어를 적어 두세요'**
  String get lockWordsTitle;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'PIN을 잊으셨나요?'**
  String get pinForgotLink;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'전체 지우기'**
  String get pinKeypadClear;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'지우기'**
  String get pinKeypadDelete;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'키패드 섞기'**
  String get pinKeypadShuffle;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'안전하게 저장하고 있어요'**
  String get pinSetupSaving;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'PIN 6자리를 입력해 주세요'**
  String get pinSetupStep1Title;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'한 번 더 입력해 주세요'**
  String get pinSetupStep2Title;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'{step} / 2'**
  String pinStepProgress(int step);

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'확인하고 있어요'**
  String get pinUnlockChecking;

  /// 잠금, 키 만들기, 12단어
  ///
  /// In ko, this message translates to:
  /// **'PIN 6자리를 입력해 주세요'**
  String get pinUnlockPrompt;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'대화에서 보기'**
  String get roomActivePlaceJump;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지금 거래의 받을 곳'**
  String get roomActivePlacePinned;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'받을 주소 메시지를 보냈어요.\n들어왔는지는 지갑에서 확인해 주세요.'**
  String get roomAddressShared;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대에게 받을 주소를 요청해 주세요.\n받으면 카드의 주소와 금액을 확인하고 지갑에서 보내 주세요.'**
  String get roomAddressWait;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'받을 주소가 와 있어도 입금을 확인하기 전에는 보내지 마세요'**
  String get roomAddressWaitDeposit;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이전 매물 대신 금액과 가격을 다시 확인해요'**
  String get roomAgreeAgain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'금액과 가격 맞추기'**
  String get roomAgreeStep;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'남은 금액이 없어 제안을 내렸어요.\n대화는 계속할 수 있어요.'**
  String get roomAllDone;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'채팅에서 판매자 계좌를 물어봐요'**
  String get roomAskAccount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'구매'**
  String get roomBuy;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인이 들어오면 [거래 완료] 누르기'**
  String get roomBuyDone;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지갑에 들어온 것이 보이면 완료로 표시해 주세요.\n온체인은 블록에 담기기까지 10분 넘게 걸릴 수 있어요.'**
  String get roomBuyDoneOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 받을 곳 보내기'**
  String get roomBuyInvoice;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인을 받으려면 지갑이 있어야 해요'**
  String get roomBuyInvoiceWallet;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'나는 {currency}를 보내고 sats를 받아요'**
  String roomBuyRole(String currency);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'판매자 계좌로 {currency} 이체하기'**
  String roomBuyTransfer(String currency);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'계좌 물어보기'**
  String get roomChipAskAccount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'받을 곳 요청하기'**
  String get roomChipAskInvoice;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내 계좌 보내기'**
  String get roomChipSendAccount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'복사했어요'**
  String get roomCopied;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'복사'**
  String get roomCopy;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'주소 복사'**
  String get roomCopyAddress;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'주소만 복사'**
  String get roomCopyAddressOnly;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'복사하지 못했어요'**
  String get roomCopyFailed;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'링크 복사'**
  String get roomCopyLink;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래한 금액'**
  String get roomDoneAmountLabel;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'나도 {amount} 완료로 표시'**
  String roomDoneApply(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{amount}을 거래 완료로 표시하면 되돌릴 수 없어요.\n정말 표시하시겠어요?'**
  String roomDoneAsk(String amount);

  /// 구매자가 거래 완료 표시 전에 확인할 내역
  ///
  /// In ko, this message translates to:
  /// **'입금 보낸 내역과 비트코인을 받은 지갑 내역을 다시 확인해 주세요.'**
  String get roomDoneCheckBuyer;

  /// 판매자가 거래 완료 표시 전에 확인할 내역
  ///
  /// In ko, this message translates to:
  /// **'계좌 입금 금액·입금자명과 비트코인 전송 완료 여부를 확인해 주세요.'**
  String get roomDoneCheckSeller;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'두 사람 모두 완료로 표시했어요.\n거래가 끝났어요.'**
  String get roomDoneCompleted;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'완료로 표시'**
  String get roomDoneConfirm;

  /// 금액은 본문에서 따로 보여 주는 거래 완료 버튼
  ///
  /// In ko, this message translates to:
  /// **'완료로 표시'**
  String get roomDoneConfirmShort;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내 남은 금액 차감'**
  String get roomDoneConsequence;

  /// 내 조건으로 진행한 거래의 금액 차감 안내
  ///
  /// In ko, this message translates to:
  /// **'확인하면 내 매물의 남은 금액에서 차감돼요.'**
  String get roomDoneDeductMine;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'0보다 큰 금액을 입력해 주세요'**
  String get roomDoneErrPositive;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내 남은 금액 {amount}보다 클 수 없어요'**
  String roomDoneErrTooMuch(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'완료로 표시하지 못했어요.\n다시 시도해 주세요.'**
  String get roomDoneFailed;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'일부만 거래했으면 실제 거래액만 입력해 주세요.\n내 남은 금액 {amount}에서 차감되고, 전액 차감되면 매물을 내려요.'**
  String roomDoneHelper(String amount);

  /// 서로 완료로 표시한 금액이 다를 때의 상태
  ///
  /// In ko, this message translates to:
  /// **'금액이 서로 달라요 (내 입력 {mine} / 상대 입력 {peer}). 대화로 맞춰 주세요.'**
  String roomDoneMismatchStatus(String mine, String peer);

  /// 거래 완료를 확인할 금액의 입력란 이름
  ///
  /// In ko, this message translates to:
  /// **'내가 확인할 거래 금액'**
  String get roomDoneMyConfirmedLabel;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이 앱은 돈을 옮기지 않아요.\n원화는 계좌이체로, 비트코인은 각자의 지갑으로 직접 주고받아요.'**
  String get roomDoneNotice1;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이 앱은 돈을 옮기지 않아요.\n원화는 계좌이체로, 비트코인은 각자의 지갑으로 직접 주고받아요.'**
  String get roomDoneNotice1Onchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'계좌이체 내역의 입금자명이 {name}님의 실제 이름과 일치하는지 꼭 확인해 주세요.'**
  String roomDoneNotice2(String name);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 완료로 표시했어요'**
  String get roomDoneOk;

  /// 상대가 완료로 표시한 거래 금액
  ///
  /// In ko, this message translates to:
  /// **'상대가 표시한 금액: {amount}'**
  String roomDonePeerMarkedLabel(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인을 보낸 뒤에 눌러 주세요.\n누르면 지금 받을 곳이 비활성화돼요.'**
  String get roomDoneSellerFirst;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 완료로 표시'**
  String get roomDoneTitle;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내가 완료로 표시했어요.\n상대가 표시하면 거래가 끝나요.'**
  String get roomDoneWaiting;

  /// 내가 완료를 표시한 뒤 상대 확인을 기다리는 상태
  ///
  /// In ko, this message translates to:
  /// **'내가 {amount} 완료로 표시했어요 · 상대 확인을 기다리고 있어요'**
  String roomDoneWaitingStatus(String amount);

  /// 대화 입력창에 미리 채운 초안 설명
  ///
  /// In ko, this message translates to:
  /// **'미리 채워진 첫 인사예요. 바로 보내거나 고쳐서 보낼 수 있어요.'**
  String get roomDraftHint;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'대화를 시작해 보세요.\n거래 금액과 결제 방식을 정해 주세요.'**
  String get roomEmptyBody;

  /// 결제 방식을 고를 수 있는 거래의 빈 대화방 안내
  ///
  /// In ko, this message translates to:
  /// **'대화를 시작해 보세요.\n매물에 맞는 라이트닝 인보이스나 온체인 주소를 주고받을 수 있어요.'**
  String get roomEmptyEither;

  /// 온체인만 허용하는 거래의 빈 대화방 안내
  ///
  /// In ko, this message translates to:
  /// **'대화를 시작해 보세요.\n상대 온체인 주소를 받거나 내 주소를 보낼 수 있어요.'**
  String get roomEmptyOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'아직 대화가 없어요'**
  String get roomEmptyTitle;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'프리미엄 {fee}'**
  String roomFee(String fee);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'메시지 입력'**
  String get roomInputPlaceholder;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'금액 없음'**
  String get roomInvAnyAmount;

  /// 지갑 앱 열기 전 안내
  ///
  /// In ko, this message translates to:
  /// **'입금을 확인한 뒤에 열어요.'**
  String get roomInvConfirmDeposit;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'만료됨'**
  String get roomInvExpired;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{time}에 만료'**
  String roomInvExpiresAt(String time);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내 가격으로 약 {amount}'**
  String roomInvFiat(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'QR 닫기'**
  String get roomInvHideQr;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지금 거래의 받을 곳이 아니에요.\n비트코인을 보내지 마세요.'**
  String get roomInvInactive;

  /// 거래방. 결제 요청 금액이 합의한 금액보다 적을 때 표시하는 안내
  ///
  /// In ko, this message translates to:
  /// **'거래 금액과 달라요.'**
  String get roomInvIssueDifferentAmount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'만료된 인보이스예요.\n결제하지 말고 새 인보이스를 받아 주세요.'**
  String get roomInvIssueExpired;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 메인넷 인보이스가 아니에요({network}).\n결제하지 마세요.'**
  String roomInvIssueNetwork(String network);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'금액이 들어 있지 않은 인보이스예요.\n지갑에서 합의한 금액을 직접 넣어야 해요.'**
  String get roomInvIssueNoAmount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'금액이 들어 있지 않은 주소예요.\n지갑에서 합의한 금액을 직접 넣어야 해요.'**
  String get roomInvIssueNoAmountOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 금액보다 많이 청구했어요.\n결제 전에 금액을 다시 확인해 주세요.'**
  String get roomInvIssueOver;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 금액보다 많은 금액이 들어 있는 주소예요.\n보내기 전에 금액을 다시 확인해 주세요.'**
  String get roomInvIssueOverOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'곧 만료돼요.\n늦으면 새 인보이스를 받아 주세요.'**
  String get roomInvIssueSoon;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 인보이스'**
  String get roomInvLabel;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}일 남음'**
  String roomInvLeftDays(int n);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}시간 남음'**
  String roomInvLeftHours(int n);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}분 남음'**
  String roomInvLeftMinutes(int n);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}초 남음'**
  String roomInvLeftSeconds(int n);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'보낸 사람 메모'**
  String get roomInvMemo;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'“{memo}”'**
  String roomInvMemoQuote(String memo);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'구매자는 인보이스를 결제하지 않고, 비트코인은 판매자가 보내요.\n결제하라고 하면 이상한 요청이에요.'**
  String get roomInvNotPayer;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'구매자는 이 주소로 보내지 않고, 비트코인은 판매자가 보내요.\n보내라고 하면 이상한 요청이에요.'**
  String get roomInvNotPayerOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'복사한 인보이스를 지갑의 보내기 화면에 붙여넣어요. 보내기 전에 입금을 확인해요.'**
  String get roomInvOpenHint;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'복사한 링크를 지갑의 보내기 화면에 붙여넣어요. 주소만 복사했다면 카드의 금액을 입력해요. 보내기 전에 입금을 확인해요.'**
  String get roomInvOpenHintOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'복사한 주소를 지갑의 보내기 화면에 붙여넣고 합의한 금액을 입력해요. 보내기 전에 입금을 확인해요.'**
  String get roomInvOpenHintOnchainNoAmount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지갑 앱으로 열기'**
  String get roomInvOpenWallet;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'QR 보기'**
  String get roomInvShowQr;

  /// 지갑 앱 열기 실패 안내
  ///
  /// In ko, this message translates to:
  /// **'지갑 앱이 열렸는지 확인할 수 없어요.\n다시 시도하기 전에 지갑에서 송금 내역을 확인해 주세요.'**
  String get roomInvWalletNotFound;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'보낸 인보이스가 만료됐어요.\n아직 결제되지 않았다면 지갑에서 새로 만들어 보내 주세요.'**
  String get roomInvoiceExpiredBuy;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대 인보이스가 만료됐어요.\n아직 결제하지 않았다면 새 인보이스를 요청해 주세요.'**
  String get roomInvoiceExpiredSell;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'입금을 확인했다면 채팅의 인보이스 카드에서 금액과 만료를 확인하고 [지갑에서 열기]를 눌러 주세요.'**
  String get roomInvoiceReceived;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지갑에서 만든 라이트닝 인보이스나 받을 온체인 주소를 붙여넣어 주세요.'**
  String get roomInvoiceShared;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대에게 인보이스를 요청해 주세요.\n받으면 복사해 지갑에 붙여넣어 주세요.'**
  String get roomInvoiceWait;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'인보이스가 와 있어도 입금을 확인하기 전에는 결제하지 마세요'**
  String get roomInvoiceWaitDeposit;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'엔화'**
  String get roomJPY;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'원화'**
  String get roomKRW;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'앱은 돈을 옮기거나 입금·결제를 확인하지 않아요.\n은행과 내 지갑에서 직접 확인해 주세요.'**
  String get roomManualChecks;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 완료'**
  String get roomMarkDone;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'나'**
  String get roomMe;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'입금할 계좌를 알려 주세요.'**
  String get roomMsgAskAccount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 받을 곳(라이트닝 인보이스나 온체인 주소)을 보내 주세요.'**
  String get roomMsgAskInvoice;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 받을 라이트닝 인보이스를 보내 주세요.'**
  String get roomMsgAskInvoiceLightning;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 받을 온체인 주소를 보내 주세요.'**
  String get roomMsgAskInvoiceOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'입금 계좌: '**
  String get roomMsgSendAccount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내 거래 제안이 없어요.\n채팅에서 누가 사고파는지, 금액과 가격을 먼저 확인해 주세요.'**
  String get roomNeutralHint;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'먼저 거래 방향을 확인해요'**
  String get roomNeutralRole;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'다음 할 일'**
  String get roomNextSteps;

  /// 거래에 사용할 조건이 정해지지 않은 경우의 안내
  ///
  /// In ko, this message translates to:
  /// **'먼저 거래할 매물을 고르거나 채팅으로 금액과 방식을 합의해 주세요.'**
  String get roomNoBasisHint;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'시세가 없어요.\n거래할 sats와 가격을 채팅에서 직접 정해 주세요.'**
  String get roomNoRate;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지금은 이 일촌과 매물이 맞지 않아요.\n대화는 계속할 수 있어요.'**
  String get roomNotMatched;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'온체인 주소'**
  String get roomOnchainLabel;

  /// 대화방을 열 때의 로딩 상태
  ///
  /// In ko, this message translates to:
  /// **'대화방을 여는 중이에요'**
  String get roomOpeningLoading;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'완료 금액을 차감했어요.\n남은 금액은 새로 매물을 맞춰 거래해 주세요.'**
  String get roomPartialDone;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'붙여넣었어요.\n금액을 확인한 뒤 보내 주세요.'**
  String get roomPasteCheck;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'클립보드를 읽지 못했어요.\n입력칸에 직접 붙여넣어 주세요.'**
  String get roomPasteDenied;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'클립보드가 비어 있어요'**
  String get roomPasteEmpty;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이미 만료된 인보이스예요.\n지갑에서 새로 만들어 주세요.'**
  String get roomPasteExpired;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'인보이스 형식이 올바르지 않아요.\n지갑에서 다시 복사해 주세요.'**
  String get roomPasteInvalid;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 메인넷 인보이스가 아니에요.\n메인넷 지갑에서 만들어 주세요.'**
  String get roomPasteNetwork;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 인보이스가 아니에요.\nlnbc로 시작하는 인보이스를 복사해 주세요.'**
  String get roomPasteNotInvoice;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{name}님은 구매자'**
  String roomPeerBuyer(String name);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{name}님은 판매자'**
  String roomPeerSeller(String name);

  /// 거래방 오래된 시세 경고
  ///
  /// In ko, this message translates to:
  /// **'오래된 시세로 계산했어요. 송금 전 최신 시세를 확인해 주세요.'**
  String get roomRateWarningStale;

  /// 거래방 시세 불가 경고
  ///
  /// In ko, this message translates to:
  /// **'시세를 불러오지 못해 환산 금액을 표시할 수 없어요. 대화로 합의해 주세요.'**
  String get roomRateWarningUnavailable;

  /// 받을 곳을 공유할 때 붙여넣은 요청에 담긴 금액을 쓴다는 안내
  ///
  /// In ko, this message translates to:
  /// **'붙여넣은 요청에 담긴 금액으로 보낼게요.'**
  String get roomReceiveEmbeddedAmount;

  /// 라이트닝만 허용하는 조건에 다른 방식을 입력했을 때의 오류
  ///
  /// In ko, this message translates to:
  /// **'이 거래 조건은 라이트닝만 받아요. 라이트닝 인보이스를 붙여넣어 주세요.'**
  String get roomReceiveMethodMismatchLightning;

  /// 온체인만 허용하는 조건에 다른 방식을 입력했을 때의 오류
  ///
  /// In ko, this message translates to:
  /// **'이 거래 조건은 온체인만 받아요. 온체인 주소를 붙여넣어 주세요.'**
  String get roomReceiveMethodMismatchOnchain;

  /// 두 결제 방식을 모두 허용하는 받기 화면의 입력 안내
  ///
  /// In ko, this message translates to:
  /// **'지갑에서 만든 라이트닝 인보이스나 받을 온체인 주소를 붙여넣어 주세요.'**
  String get roomReceivePromptBoth;

  /// 라이트닝 받기 화면의 입력 안내
  ///
  /// In ko, this message translates to:
  /// **'지갑에서 만든 라이트닝 인보이스를 붙여넣어 주세요.'**
  String get roomReceivePromptLightning;

  /// 온체인 받기 화면의 입력 안내
  ///
  /// In ko, this message translates to:
  /// **'지갑에서 만든 받을 온체인 주소를 붙여넣어 주세요.'**
  String get roomReceivePromptOnchain;

  /// 거래방 참고 환산 제목
  ///
  /// In ko, this message translates to:
  /// **'참고 시세 환산'**
  String get roomRefLabel;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'연결을 다시 여는 중이에요.\n{time}쯤 다시 이어져요.'**
  String roomReopenAt(String time);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'연결이 아직 다시 열리지 않았어요.\n만나서 QR을 서로 찍으면 바로 이어져요.'**
  String get roomReopenScan;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'연결을 다시 여는 중이에요.\n잠시 뒤 다시 이어져요.'**
  String get roomReopenSoon;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 인보이스 또는 온체인 주소'**
  String get roomReqAddressHint;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 받을 곳'**
  String get roomReqAddressLabel;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'받을 금액'**
  String get roomReqAmountLabel;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'그사이 매물이 바뀌어 보내지 않았어요.\n금액을 다시 확인해 주세요.'**
  String get roomReqChanged;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'금액 직접 입력'**
  String get roomReqCustom;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 인보이스예요.\n여기에는 온체인 주소를 넣어 주세요.'**
  String get roomReqErrAddrLightning;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'테스트넷 주소예요.\n메인넷 주소를 넣어 주세요.'**
  String get roomReqErrAddrTestnet;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'주소가 한 글자라도 다르면 안 돼요.\n지갑에서 다시 복사해 주세요.'**
  String get roomReqErrAddrTypo;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이 종류의 주소는 아직 쓸 수 없어요.\n지갑에서 다른 주소를 받아 주세요.'**
  String get roomReqErrAddrUnsupported;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'비트코인 메인넷 온체인 주소를 확인해 주세요.'**
  String get roomReqErrBadAddress;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 주소 형식이 아니에요'**
  String get roomReqErrBadLnAddress;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'받아온 인보이스가 요청과 달라서 보내지 않았어요'**
  String get roomReqErrMismatch;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이 지갑은 {min}~{max} sats만 받아요'**
  String roomReqErrRange(int min, int max);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지갑 서비스가 인보이스를 만들어 주지 않았어요'**
  String get roomReqErrRefused;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이 대화방에서 이미 보낸 주소예요.\n지갑에서 새 주소를 받아 주세요.'**
  String get roomReqErrReused;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지금은 이 대화방으로 보낼 수 없어요.\n잠시 뒤 다시 시도해 주세요.'**
  String get roomReqErrRoom;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지갑 서비스에 연결하지 못했어요'**
  String get roomReqErrUnreachable;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'지갑 서비스에서 인보이스를 받아오는 중이에요'**
  String get roomReqFetching;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'설정에 라이트닝 주소를 넣어 두면 앱이 인보이스를 받아와요'**
  String get roomReqNoAddress;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'시세를 불러오지 못해 금액을 계산할 수 없어요'**
  String get roomReqNoRate;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'주소를 채팅으로 직접 보내도 돼요'**
  String get roomReqOnchainManual;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'붙여넣기'**
  String get roomReqPaste;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'인보이스 직접 붙여넣기'**
  String get roomReqPasteInvoice;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'정해진 금액으로 · {amount}'**
  String roomReqPreset(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'약 {sats} sats'**
  String roomReqSats(String sats);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'보내기'**
  String get roomReqSend;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 가능 금액({max})까지 보낼 수 있어요'**
  String roomReqTooMuch(String max);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'나는 구매자'**
  String get roomRoleBuyer;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'나는 판매자'**
  String get roomRoleSeller;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'프리미엄 {fee} 기준'**
  String roomSatsAtBoth(String fee);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내 프리미엄 기준 {fee}'**
  String roomSatsAtMine(String fee);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대 프리미엄 기준 {fee}'**
  String roomSatsAtTheirs(String fee);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'두 값 사이에서 가격을 정해 보세요'**
  String get roomSatsHint;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'sats'**
  String get roomSatsUnit;

  /// 내 조건을 거래 기준으로 선택하는 버튼
  ///
  /// In ko, this message translates to:
  /// **'내 매물로 진행'**
  String get roomSelectOfferMine;

  /// 일촌 조건을 거래 기준으로 선택하는 버튼
  ///
  /// In ko, this message translates to:
  /// **'일촌 매물로 진행'**
  String get roomSelectOfferTheirs;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'판매'**
  String get roomSell;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'채팅으로 내 계좌 알려 주기'**
  String get roomSellAccount;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'전송을 확인한 뒤 [거래 완료] 누르기'**
  String get roomSellDone;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대 인보이스를 내 라이트닝 지갑으로 결제하기'**
  String get roomSellPay;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'앱은 블록체인을 조회하지 않아요.\n지갑에서 보내기를 마쳤으면 완료로 표시해 주세요.'**
  String get roomSellPayOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'온체인 수수료는 보내는 내 지갑이 더해요'**
  String get roomSellPayOnchainFee;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대가 보낸 주소로 내 비트코인 지갑에서 보내기'**
  String get roomSellPayOnchainTitle;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'보낼 상대: {name}님\n입금자 이름이 이 사람과 같은지 확인한 뒤에 보내 주세요.'**
  String roomSellPayTo(String name);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'나는 {currency}를 받고 sats를 보내요'**
  String roomSellRole(String currency);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'내 은행에서 입금 확인하기'**
  String get roomSellVerify;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'보내기'**
  String get roomSend;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'메시지를 보내지 못했어요.\n다시 시도해 주세요.'**
  String get roomSendFailed;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 인보이스 보내기'**
  String get roomSendLightning;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'온체인 주소 보내기'**
  String get roomSendOnchain;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **' · '**
  String get roomSep;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이전 메시지 보기'**
  String get roomShowEarlier;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'전송 실패 · 다시 보내기'**
  String get roomStatusFailed;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'보내는 중...'**
  String get roomStatusSending;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}, {title}'**
  String roomStepGo(int n, String title);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}, {title}, 인보이스 보냄'**
  String roomStepGoChecked(int n, String title);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}, {title}, 주소 보냄'**
  String roomStepGoCheckedOnchain(int n, String title);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'다음'**
  String get roomStepNext;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이전'**
  String get roomStepPrev;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{n}/{total}단계 · {title}'**
  String roomStepSummary(int n, int total, String title);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 단계'**
  String get roomStepsLabel;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 조건'**
  String get roomSummaryTitle;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 조건 접기/펼치기'**
  String get roomSummaryToggle;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대가 매물을 바꿨어요: 금액 {from} → {to}'**
  String roomSysChangedAmount(String from, String to);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대가 매물을 바꿨어요: 금액 {amountFrom} → {amountTo}, 프리미엄 {feeFrom} → {feeTo}'**
  String roomSysChangedBoth(String amountFrom, String amountTo, String feeFrom, String feeTo);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대가 매물을 바꿨어요: 프리미엄 {from} → {to}'**
  String roomSysChangedFee(String from, String to);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{amount} 거래를 완료로 표시했어요'**
  String roomSysDoneMine(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대가 {amount} 거래를 완료로 표시했어요'**
  String roomSysDoneTheirs(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'서로 매물이 맞았어요.\n여기서 거래를 이야기해 보세요.'**
  String get roomSysMatched;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{amount}엔'**
  String roomSysMoneyJPY(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{amount}원'**
  String roomSysMoneyKRW(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'\${amount}'**
  String roomSysMoneyUSD(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'상대와의 연결이 다시 열렸어요.\n계좌나 주소를 받으면 직접 확인해 주세요.'**
  String get roomSysReopened;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'메시지가 너무 길어요.\n{max}자까지 보낼 수 있어요.'**
  String roomTooLong(int max);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'거래 가능 금액'**
  String get roomTradable;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'{amount} 거래 가능'**
  String roomTradableShort(String amount);

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'달러'**
  String get roomUSD;

  /// 대화방을 열 수 없을 때의 복귀 안내
  ///
  /// In ko, this message translates to:
  /// **'이 일촌의 대화방을 열 수 없어요. 일촌 목록으로 돌아가 다시 확인해 주세요.'**
  String get roomUnavailableBody;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'이름 없는 일촌'**
  String get roomUnnamed;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'입금자명이 상대 본인인지 꼭 확인해 주세요'**
  String get roomVerifyName;

  /// 지갑 앱 열기 결과를 확인할 수 없을 때의 안내
  ///
  /// In ko, this message translates to:
  /// **'지갑 앱이 열렸는지 확인할 수 없어요.\n지갑에서 먼저 송금 내역을 확인한 뒤 다시 시도하거나 주소를 복사해 주세요.'**
  String get roomWalletOpenUncertain;

  /// 지갑 앱을 다시 여는 버튼
  ///
  /// In ko, this message translates to:
  /// **'다시 열기'**
  String get roomWalletRetryOpen;

  /// 거래방
  ///
  /// In ko, this message translates to:
  /// **'계좌 메시지 쓰기'**
  String get roomWriteAccount;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱 설정'**
  String get settingsAppTitle;

  /// 일촌 목록 백업 상태 확인 중 안내
  ///
  /// In ko, this message translates to:
  /// **'중계 서버에 저장된 사본을 직접 읽어 확인해요.'**
  String get settingsBackupCheckingBody;

  /// 일촌 목록 백업 상태 확인 중 제목
  ///
  /// In ko, this message translates to:
  /// **'백업 상태를 확인하고 있어요'**
  String get settingsBackupCheckingTitle;

  /// 백업할 일촌이 없을 때 안내
  ///
  /// In ko, this message translates to:
  /// **'일촌을 추가하면 중계 서버에 암호화해 자동으로 백업해요.'**
  String get settingsBackupEmptyBody;

  /// 백업할 일촌이 없을 때 제목
  ///
  /// In ko, this message translates to:
  /// **'백업할 일촌이 아직 없어요'**
  String get settingsBackupEmptyTitle;

  /// 백업 파일 저장 실패 토스트
  ///
  /// In ko, this message translates to:
  /// **'백업 파일을 저장하지 못했어요.'**
  String get settingsBackupExportFailed;

  /// 암호화 백업 파일 저장 버튼
  ///
  /// In ko, this message translates to:
  /// **'백업 파일 저장'**
  String get settingsBackupExportFile;

  /// 백업 파일 저장 완료 토스트
  ///
  /// In ko, this message translates to:
  /// **'암호화된 백업 파일을 저장했어요.'**
  String get settingsBackupExported;

  /// 백업 상태 확인 전 안내
  ///
  /// In ko, this message translates to:
  /// **'지금 확인을 누르면 중계 서버에 사본이 있는지 직접 확인해요.'**
  String get settingsBackupIdleBody;

  /// 백업 상태 확인 전 제목
  ///
  /// In ko, this message translates to:
  /// **'백업 상태를 아직 확인하지 않았어요'**
  String get settingsBackupIdleTitle;

  /// 암호화 백업 파일 불러오기 버튼
  ///
  /// In ko, this message translates to:
  /// **'백업 파일 불러오기'**
  String get settingsBackupImportFile;

  /// 백업 파일 불러오기 실패 토스트
  ///
  /// In ko, this message translates to:
  /// **'이 계정으로 열 수 없는 손상되었거나 다른 키의 백업 파일이에요.'**
  String get settingsBackupImportInvalid;

  /// 백업 파일에서 일촌 불러오기 성공 토스트
  ///
  /// In ko, this message translates to:
  /// **'{count}명의 일촌을 백업 파일에서 불러왔어요.'**
  String settingsBackupImported(int count);

  /// 백업 파일에 새 일촌이 없을 때 토스트
  ///
  /// In ko, this message translates to:
  /// **'백업 파일 확인을 마쳤어요. 새로 추가할 일촌은 없어요.'**
  String get settingsBackupImportedNone;

  /// 백업 마지막 확인 날짜
  ///
  /// In ko, this message translates to:
  /// **'마지막 확인 {date}'**
  String settingsBackupLastChecked(String date);

  /// 더 새 버전 백업 발견 안내
  ///
  /// In ko, this message translates to:
  /// **'최신 버전으로 업데이트한 뒤 다시 확인해 주세요.'**
  String get settingsBackupNewerBody;

  /// 더 새 버전 백업 발견 제목
  ///
  /// In ko, this message translates to:
  /// **'더 새 버전의 백업이 있어요'**
  String get settingsBackupNewerTitle;

  /// 일부 중계 서버에만 백업이 확인됐을 때 제목
  ///
  /// In ko, this message translates to:
  /// **'일촌 목록 백업이 일부만 저장됐어요'**
  String get settingsBackupPartialTitle;

  /// 실측 백업 저장 릴레이 수 안내
  ///
  /// In ko, this message translates to:
  /// **'중계 서버 {total}곳 중 {verified}곳에 저장되어 있어요.'**
  String settingsBackupRelayCount(int total, int verified);

  /// 설정 내 일촌 목록 백업 카드 라벨
  ///
  /// In ko, this message translates to:
  /// **'일촌 목록 백업'**
  String get settingsBackupTitle;

  /// 중계 서버 백업 확인 실패 안내
  ///
  /// In ko, this message translates to:
  /// **'인터넷 연결을 확인한 뒤 다시 확인하거나 백업 파일을 저장해 두세요.'**
  String get settingsBackupUnavailableBody;

  /// 중계 서버 백업 확인 실패 제목
  ///
  /// In ko, this message translates to:
  /// **'중계 서버 백업을 확인하지 못했어요'**
  String get settingsBackupUnavailableTitle;

  /// 일촌 목록 백업 정상 확인 제목
  ///
  /// In ko, this message translates to:
  /// **'일촌 목록이 백업됐어요'**
  String get settingsBackupVerifiedTitle;

  /// 백업 상태 즉시 확인 버튼
  ///
  /// In ko, this message translates to:
  /// **'지금 확인'**
  String get settingsBackupVerifyNow;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get settingsClose;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'복사 완료'**
  String get settingsCopied;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'복사'**
  String get settingsCopy;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'복사하지 못했어요'**
  String get settingsCopyFailed;

  /// 공개키를 접는 버튼
  ///
  /// In ko, this message translates to:
  /// **'공개키 숨기기'**
  String get settingsHideKey;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'언어'**
  String get settingsLanguage;

  /// 이용 안내 및 개인정보 시트 초안 안내
  ///
  /// In ko, this message translates to:
  /// **'첫 출시용 안내 초안이에요. 정식 법률 검토와 약관은 추후 반영할 예정이에요.'**
  String get settingsLegalDraftNote;

  /// 개인정보 처리 안내 본문
  ///
  /// In ko, this message translates to:
  /// **'전화번호, 계좌번호, 대화와 거래 내역은 중앙 서버에 수집·저장하지 않고 이 기기에 암호화해 보관해요.\n다만 메시지와 일촌 백업 전달, 시세 조회를 위해 Nostr 중계 서버와 시세 API에 접속할 때 기기 IP가 해당 서버에 노출될 수 있고, 암호화된 이벤트의 방 식별자·크기·시각은 중계 서버가 볼 수 있어요.\n기기를 지우거나 초기화하기 전에 12단어를 반드시 안전한 곳에 적어 보관해 주세요.'**
  String get settingsLegalPrivacyBody;

  /// 개인정보 처리 안내 제목
  ///
  /// In ko, this message translates to:
  /// **'개인정보 처리 안내'**
  String get settingsLegalPrivacyHeading;

  /// 설정 앱 정보 항목
  ///
  /// In ko, this message translates to:
  /// **'이용 안내 및 개인정보'**
  String get settingsLegalRow;

  /// 거래 및 책임 안내 본문
  ///
  /// In ko, this message translates to:
  /// **'ilchon은 중앙 서버, 중개, 에스크로, 자산 보관 없이 일촌과 직접 거래하도록 돕는 도구예요.\n비트코인 전송, 원화 입금 확인, 거래 상대방 판단은 모두 본인 책임으로 진행해 주세요.'**
  String get settingsLegalTermsBody;

  /// 거래 및 책임 안내 제목
  ///
  /// In ko, this message translates to:
  /// **'거래와 책임 안내'**
  String get settingsLegalTermsHeading;

  /// 이용 안내 및 개인정보 시트 제목
  ///
  /// In ko, this message translates to:
  /// **'이용 안내 및 개인정보'**
  String get settingsLegalTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'에스크로가 없어요.\n상대를 믿고 거래해야 해요.'**
  String get settingsLimit1;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'계좌 이체는 은행이 볼 수 있어요'**
  String get settingsLimit2;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'작정한 일촌은 방향을 바꿔 가며 내 거래 방향을 떠볼 수 있어요'**
  String get settingsLimit3;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'대화와 매물은 이 휴대폰에만 있어요.\n12단어로 복구해도 지난 대화는 돌아오지 않아요.'**
  String get settingsLimit4;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'아직 초기 개발 단계인 소프트웨어를 바탕으로 만들었어요'**
  String get settingsLimit5;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'한계'**
  String get settingsLimitsTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'주소를 확인하는 중이에요'**
  String get settingsLnChecking;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱이 이 지갑 서비스에 직접 요청해 주소를 확인하고, 대화방에서 인보이스를 받을 때도 여기에 요청해요. 그 서비스는 내 IP 주소와 요청 시각, 금액을 봐요.\n라이트닝 주소는 일촌에게 보내지 않아요.'**
  String get settingsLnConfirmBody;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'확인하고 저장'**
  String get settingsLnConfirmOk;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 지갑 서비스에 확인할까요?'**
  String get settingsLnConfirmTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 주소 형식이 아니에요'**
  String get settingsLnErrBadAddress;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'지갑 서비스가 인보이스를 만들어 주지 않았어요'**
  String get settingsLnErrRefused;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'저장하지 못했어요.\n다시 시도해 주세요.'**
  String get settingsLnErrSave;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'지갑 서비스에 연결하지 못했어요'**
  String get settingsLnErrUnreachable;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'지갑 앱에 있는 이름@도메인 주소예요.\n넣어 두면 대화방에서 인보이스를 앱이 받아와요.'**
  String get settingsLnHelper;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'넣지 않음'**
  String get settingsLnNone;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'삭제'**
  String get settingsLnRemove;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 주소를 삭제했어요'**
  String get settingsLnRemoved;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'저장'**
  String get settingsLnSave;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 주소를 저장했어요'**
  String get settingsLnSaved;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'라이트닝 주소'**
  String get settingsLnTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'잠금 방식 바꾸기'**
  String get settingsLockChange;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'잠금 방식을 바꿨어요'**
  String get settingsLockChanged;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'잠금 방식'**
  String get settingsLockMethod;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'잠금 없음 (개발용)'**
  String get settingsLockNone;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'암호화 안 됨'**
  String get settingsLockNoneBadge;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'지금 잠그기'**
  String get settingsLockNow;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'얼굴 인식 / 지문'**
  String get settingsLockPasskey;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'PIN'**
  String get settingsLockPin;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 방식으로 바꾸기'**
  String get settingsLockSave;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'알 수 없음'**
  String get settingsLockUnknown;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'내 공개키 (npub)'**
  String get settingsNpub;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'추가'**
  String get settingsRelayAdd;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'그래도 추가'**
  String get settingsRelayAddAnyway;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'기본 중계 서버는 실제 테스트를 통과한 곳이에요.\n다른 중계 서버를 넣으면 앱이 먼저 한도를 확인해요.'**
  String get settingsRelayAddHelp;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'다른 중계 서버 추가'**
  String get settingsRelayAddLabel;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'저장하고 다시 시작'**
  String get settingsRelayApply;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱이 다시 시작돼요. 새 설정은 내 연락용 정보와 앞으로 만드는 대화에 쓰여요.\n이미 있는 대화는 만들 때의 중계 서버를 계속 써요.'**
  String get settingsRelayApplyBody;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'바꾼 설정은 저장하고 다시 시작해야 적용돼요'**
  String get settingsRelayApplyNote;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버 목록을 바꿀까요?'**
  String get settingsRelayApplyTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'확인'**
  String get settingsRelayCheck;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 확인은 중계 서버가 공개한 정보만 봐요.\n실제로 메시지를 받아 주는지는 써 봐야 알 수 있어요.'**
  String get settingsRelayCheckLimit;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'알려진 문제가 없어요'**
  String get settingsRelayCheckOk;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'연결된 중계 서버'**
  String get settingsRelayCount;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'기본 중계 서버로 되돌리기'**
  String get settingsRelayDefaults;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱이 다시 시작돼요. 직접 고른 중계 서버 목록은 삭제되고, 내 연락용 정보와 앞으로 만드는 대화에 기본 중계 서버가 쓰여요.\n이미 있는 대화는 만들 때의 중계 서버를 계속 써요.'**
  String get settingsRelayDefaultsBody;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'되돌리고 다시 시작'**
  String get settingsRelayDefaultsConfirm;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'기본 중계 서버로 되돌릴까요?'**
  String get settingsRelayDefaultsTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이미 목록에 있는 중계 서버예요'**
  String get settingsRelayErrDup;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'공개된 중계 서버 주소만 쓸 수 있어요.\nIP 주소, localhost, 내부망 주소는 쓸 수 없어요.'**
  String get settingsRelayErrHost;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버는 최대 {n}곳까지 쓸 수 있어요'**
  String settingsRelayErrMax(int n);

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버는 최소 {n}곳이 있어야 해요'**
  String settingsRelayErrMin(int n);

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'목록을 저장하지 못했어요.\n브라우저 저장 공간을 확인해 주세요.'**
  String get settingsRelayErrSave;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'wss://로 시작하는 중계 서버 주소를 입력해 주세요'**
  String get settingsRelayErrUrl;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'고른 중계 서버가 응답하지 않아 지금은 기본 중계 서버를 쓰고 있어요'**
  String get settingsRelayFallbackNow;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버는 최소 {n}곳이 있어야 해요.\n한 곳이 멈춰도 동작하도록요.'**
  String settingsRelayMinNote(int n);

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이름'**
  String get settingsRelayName;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'추가 예정'**
  String get settingsRelayNew;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'기본 중계 서버가 없으면 기본 서버를 쓰는 일촌에게 초대와 메시지가 늦거나 닿지 않을 수 있어요.\n기본 중계 서버를 하나 이상 남겨 두는 걸 권해요.'**
  String get settingsRelayNoDefault;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'끊김'**
  String get settingsRelayOff;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'연결됨'**
  String get settingsRelayOn;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'{host} 제거'**
  String settingsRelayRemove(String host);

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버'**
  String get settingsRelayRow;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'메시지 크기 한도'**
  String get settingsRelaySize;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'소프트웨어'**
  String get settingsRelaySoftware;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'연결됨'**
  String get settingsRelayStatusConnected;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'연결 중'**
  String get settingsRelayStatusConnecting;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'오프라인'**
  String get settingsRelayStatusOffline;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'자동으로 넘어가지 않기'**
  String get settingsRelayStrict;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'고른 중계 서버가 모두 응답하지 않아도 기본 중계 서버로 넘어가지 않고 연결 화면에서 기다려요.'**
  String get settingsRelayStrictHelp;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'구독 한도'**
  String get settingsRelaySubs;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'알 수 없음'**
  String get settingsRelayUnknown;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'인증을 요구하는 중계 서버예요.\n지금 앱은 이런 중계 서버에서 초대를 받지 못해요.'**
  String get settingsRelayWarnAuthRequired;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'구독 한도가 낮아요.\n일촌이 많아지면 일부 대화가 아무 표시 없이 메시지를 못 받을 수 있어요.'**
  String get settingsRelayWarnFewSubscriptions;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버 정보를 가져오지 못했어요.\n꺼져 있거나 정보를 공개하지 않는 중계 서버일 수 있어요.'**
  String get settingsRelayWarnNoInfo;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'유료 중계 서버예요.\n메시지마다 일회용 키를 쓰는 방식이라 메시지가 거절돼요.'**
  String get settingsRelayWarnPaymentRequired;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'허락된 사람만 쓸 수 있는 중계 서버예요.\n일회용 키로 보낸 메시지가 거절될 수 있어요.'**
  String get settingsRelayWarnRestrictedWrites;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'메시지 크기 한도가 작아요.\n사람이 많은 방의 초대가 거절될 수 있어요.'**
  String get settingsRelayWarnSmallMessages;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버 정보가 아직 없어요'**
  String get settingsRelaysEmpty;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱을 떠난 뒤 설정한 시간이 지나면 다시 잠겨요.\n잠금을 풀고 최근 보던 흐름으로 돌아갈 수 있어요.'**
  String get settingsRelockHelp;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'{n}분'**
  String settingsRelockMin(int n);

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'자동 잠금 시간을 저장하지 못했어요'**
  String get settingsRelockSaveFailed;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'자동 잠금'**
  String get settingsRelockTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 일촌 앱 데이터 삭제'**
  String get settingsReset;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 일촌 앱에서 키, 일촌 목록, 대화, 올린 매물을 삭제해요.\n12단어를 준비해 주세요. 키와 백업된 일촌은 복구할 수 있고, 대화와 올린 매물은 복구되지 않아요.'**
  String get settingsResetBody;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제'**
  String get settingsResetConfirm;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터를 삭제하지 못했어요'**
  String get settingsResetFailed;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제를 끝내지 못했어요.\n다른 탭을 닫고 다시 시도해 주세요.'**
  String get settingsResetFailedTabs;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 일촌 앱에서 키, 일촌 목록, 대화, 올린 매물을 삭제해요.'**
  String get settingsResetHelp;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 기기의 일촌 앱 데이터를 삭제할까요?'**
  String get settingsResetTitle;

  /// 공개키를 펼치는 버튼
  ///
  /// In ko, this message translates to:
  /// **'공개키 보기'**
  String get settingsRevealKey;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱 정보'**
  String get settingsSecAbout;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'고급'**
  String get settingsSecAdvanced;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제'**
  String get settingsSecDanger;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'화면'**
  String get settingsSecDisplay;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'일반'**
  String get settingsSecGeneral;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'내 키'**
  String get settingsSecKey;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'키 보호'**
  String get settingsSecProtect;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'받기'**
  String get settingsSecReceive;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'문의'**
  String get settingsSecSupport;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'12단어 보기'**
  String get settingsSecretWords;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'중계 서버는 암호문만 봐요.\n누가 무엇을 얼마에 거래하려는지 알 수 없어요.'**
  String get settingsSee1;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'내가 고른 일촌만 내 매물을 볼 수 있어요.\n뺀 일촌과 삭제한 일촌에게는 이후 매물을 보내지 않아요.'**
  String get settingsSee2;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'방향이 반대이고 통화가 같은 일촌만 금액과 프리미엄을 봐요'**
  String get settingsSee3;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'누가 무엇을 보나요'**
  String get settingsSeeTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'문제가 생기면 기록을 복사해 전달해 주세요.\n앱이 스스로 보내지 않고, 기록에는 거래와 일촌 내용 없이 앱 상태와 연결 상태 같은 기술 정보만 담겨요.'**
  String get settingsSupportBody;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'문의 기록 복사'**
  String get settingsSupportCopy;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'버전 {v}'**
  String settingsSupportVersion(String v);

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'테마'**
  String get settingsTheme;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'어두운 테마'**
  String get settingsThemeDark;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'밝은 테마'**
  String get settingsThemeLight;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'테마 선택'**
  String get settingsThemeTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get settingsTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'PIN을 여러 번 틀렸어요.\n잠시 뒤에 다시 입력해 주세요.'**
  String get settingsWordsPinWait;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'내 12단어'**
  String get settingsWordsSheetTitle;

  /// 설정
  ///
  /// In ko, this message translates to:
  /// **'이 12단어를 본 사람은 누구나 내 행세를 할 수 있어요.\n사진을 찍거나 메신저에 붙여 넣지 마세요.'**
  String get settingsWordsSheetWarn;

  /// 복구 설정을 중단하면 복구 정보를 다시 입력해야 한다는 안내
  ///
  /// In ko, this message translates to:
  /// **'처음으로 돌아가면 복구한 내용을 다시 입력해야 해요.'**
  String get setupLeaveDiscardRestoreBody;

  /// 설정 중 시작 화면으로 돌아가기 전 확인창 제목
  ///
  /// In ko, this message translates to:
  /// **'지금 돌아가면 입력 내용이 사라져요'**
  String get setupLeaveDiscardTitle;

  /// 새 키 설정을 중단하면 생성한 12단어가 남지 않는다는 안내
  ///
  /// In ko, this message translates to:
  /// **'처음으로 돌아가면 방금 확인한 12단어는 더 이상 사용할 수 없어요.'**
  String get setupLeaveDiscardWordsBody;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'이대로 이어가기'**
  String get setupRestoreContinue;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'확인 없이 이어가기'**
  String get setupRestoreContinueUnchecked;

  /// Damaged backup notice body
  ///
  /// In ko, this message translates to:
  /// **'중계 서버에 저장된 백업이 손상됐어요. 다시 시도해 주세요.'**
  String get setupRestoreDamagedBody;

  /// Damaged backup notice title
  ///
  /// In ko, this message translates to:
  /// **'백업을 읽을 수 없어요'**
  String get setupRestoreDamagedTitle;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'PIN을 정하면 백업한 일촌이 돌아와요.\n복구한 일촌에게는 매물 공유가 꺼져 있어요.'**
  String get setupRestoreFoundBody;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'백업을 찾았어요'**
  String get setupRestoreFoundTitle;

  /// 복원 단계에서 암호화 백업 파일로 일촌 목록 복구 버튼
  ///
  /// In ko, this message translates to:
  /// **'백업 파일로 복구'**
  String get setupRestoreFromFile;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'백업을 확인하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.\n확인 없이 이어가면 일촌은 돌아오지 않아요.'**
  String get setupRestoreNetworkBody;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'백업을 확인하지 못했어요'**
  String get setupRestoreNetworkTitle;

  /// Newer backup notice body
  ///
  /// In ko, this message translates to:
  /// **'최신 버전으로 업데이트한 뒤 다시 복구해 주세요.'**
  String get setupRestoreNewerBody;

  /// Newer backup notice title
  ///
  /// In ko, this message translates to:
  /// **'백업이 더 새 버전이에요'**
  String get setupRestoreNewerTitle;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'이 12단어로 만든 백업을 찾지 못했어요.\n계속하면 같은 키로 시작해요. 직접 만났을 때 ‘일촌 추가’에서 서로의 QR을 다시 찍어 주세요.'**
  String get setupRestoreNothingBody;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'찾은 백업이 없어요'**
  String get setupRestoreNothingTitle;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'다시 확인'**
  String get setupRestoreRetry;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'백업을 찾는 중이에요'**
  String get setupRestoreSearching;

  /// 설정(복원)
  ///
  /// In ko, this message translates to:
  /// **'중계 서버에서 이 12단어로 만든 백업이 있는지 확인해요.\n화면을 닫지 말고 잠시만 기다려 주세요.'**
  String get setupRestoreSearchingBody;

  /// 일촌 키와 비트코인 지갑의 용도를 구분하는 안내
  ///
  /// In ko, this message translates to:
  /// **'일촌에서 안전하게 대화할 내 키를 만들어요. 비트코인 송금·보관에는 별도 지갑 앱이 필요해요.'**
  String get setupWalletSeparateNote;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'초기 버전 · 실제 거래는 본인 책임'**
  String get shellBanner;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'시작하지 못했어요.\n다시 시도해 주세요.'**
  String get shellBootErrorBody;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'이미 다른 탭에서 열려 있어요.\n그 탭을 닫고 다시 시도해 주세요.'**
  String get shellBootErrorTab;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'시작하지 못했어요'**
  String get shellBootErrorTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'여는 중이에요'**
  String get shellBootLine;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'조금 오래 걸리고 있어요'**
  String get shellBootSlow;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'ilchon'**
  String get shellBootTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'연결되면 저절로 이어져요'**
  String get shellConnBody;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'중계 서버 설정'**
  String get shellConnRelaySettings;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'직접 고른 중계 서버만 쓰도록 설정되어 있어요'**
  String get shellConnStrict;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'인터넷 연결을 확인해 주세요'**
  String get shellConnTitle;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'화면을 표시하지 못했어요.\n새로고침해 주세요.'**
  String get shellCrashBody;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'새로고침'**
  String get shellCrashReload;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'문제가 생겼어요'**
  String get shellCrashTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'앱으로 설치하고 시작하세요'**
  String get shellInstallAndroidTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'직접 만나 서로의 QR을 찍은 사람하고만 거래해요'**
  String get shellIntro1;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'내가 올린 매물은 내가 고른 일촌에게만 보내요'**
  String get shellIntro2;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'일촌 전용 서버도, 계정도 없어요.\n대화는 중계 서버를 거쳐 암호화돼 오가요.'**
  String get shellIntro3;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'안내 닫기'**
  String get shellIntroDismiss;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'일촌끼리만 거래해요'**
  String get shellIntroTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'오프라인이에요. 연결이 돌아온 뒤 실패한 메시지는 다시 보내 주세요.'**
  String get shellOfflineBanner;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'새로고침'**
  String get shellReload;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'이 기기에서 계속 쓰려면 일촌 앱 데이터를 삭제한 뒤 12단어로 다시 복구해 주세요.\n내가 복구한 적이 없다면 12단어가 새었을 수 있어요.'**
  String get shellReplacedBody;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'12단어로 다시 복구'**
  String get shellReplacedRestore;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'다른 휴대폰에서 복구되어 이 휴대폰은 더 쓸 수 없어요'**
  String get shellReplacedTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제를 끝내지 못했어요.\n다른 탭을 모두 닫았는지 확인해 주세요.'**
  String get shellResetFailedAgain;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'이 기기에 일촌 앱 데이터 일부가 남아 있어요.\n다른 탭을 닫고 다시 삭제해 주세요.'**
  String get shellResetFailedBody;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제를 끝내지 못했어요'**
  String get shellResetFailedTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'삭제 다시 시도'**
  String get shellResetRetry;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'다시 시도'**
  String get shellRetry;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'불러오고 있어요'**
  String get shellSplashLoading;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'시간이 오래 걸리고 있어요.\n눌러서 새로고침해 주세요.'**
  String get shellSplashSlow;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'이 기기에 저장된 일촌 앱 데이터가 손상됐어요.\n앱 데이터를 삭제한 뒤 12단어로 복구해 주세요.'**
  String get shellStorageDamagedBody;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'저장 데이터를 읽을 수 없어요'**
  String get shellStorageDamagedTitle;

  /// Storage quota notice body
  ///
  /// In ko, this message translates to:
  /// **'휴대폰의 저장 공간을 확보한 뒤 앱을 다시 열어 주세요.'**
  String get shellStorageQuotaBody;

  /// Storage quota notice title
  ///
  /// In ko, this message translates to:
  /// **'저장 공간이 부족해요'**
  String get shellStorageQuotaTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터 삭제'**
  String get shellStorageReset;

  /// 손상된 저장 공간을 초기화하지 못했을 때 보여 주는 안내
  ///
  /// In ko, this message translates to:
  /// **'앱 데이터를 삭제하지 못했어요.\n다시 시도해 주세요.'**
  String get shellStorageResetFailed;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'앱을 다시 열어 주세요.\n계속되면 사파리나 크롬으로 열어 주세요.'**
  String get shellStorageUnavailableBody;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'저장 공간을 읽지 못했어요'**
  String get shellStorageUnavailableTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'이 앱보다 새 버전으로 저장된 데이터라서 지금은 열 수 없어요.\n새로고침해서 최신 버전으로 열어 주세요.'**
  String get shellStoreNewerBody;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'이 휴대폰의 저장 데이터가 더 새 버전이에요'**
  String get shellStoreNewerTitle;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'매물'**
  String get shellTabBoard;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'일촌'**
  String get shellTabContacts;

  /// 앱 틀(배너, 첫 안내, 시작 화면)
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get shellTabSettings;

  /// 공통 버튼
  ///
  /// In ko, this message translates to:
  /// **'뒤로'**
  String get uiBack;

  /// 공통 버튼
  ///
  /// In ko, this message translates to:
  /// **'취소'**
  String get uiCancel;

  /// 공통 버튼
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get uiClose;

  /// 공통 버튼
  ///
  /// In ko, this message translates to:
  /// **'확인'**
  String get uiConfirm;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'복사했어요'**
  String get uiCopyLogCopied;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'기록 복사'**
  String get uiCopyLogCopy;

  /// 사전 밖 문구(오류 화면, 불러오는 화면, 거래방 시스템 줄)
  ///
  /// In ko, this message translates to:
  /// **'복사하지 못했어요'**
  String get uiCopyLogFailed;

  /// 공통 버튼
  ///
  /// In ko, this message translates to:
  /// **'불러오는 중'**
  String get uiLoading;

  /// 공통 버튼
  ///
  /// In ko, this message translates to:
  /// **'QR 코드'**
  String get uiQrCode;
}

class _IlchonLocalizationsDelegate extends LocalizationsDelegate<IlchonLocalizations> {
  const _IlchonLocalizationsDelegate();

  @override
  Future<IlchonLocalizations> load(Locale locale) {
    return SynchronousFuture<IlchonLocalizations>(lookupIlchonLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'ja', 'ko'].contains(locale.languageCode);

  @override
  bool shouldReload(_IlchonLocalizationsDelegate old) => false;
}

IlchonLocalizations lookupIlchonLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return IlchonLocalizationsEn();
    case 'ja':
      return IlchonLocalizationsJa();
    case 'ko':
      return IlchonLocalizationsKo();
  }

  throw FlutterError(
    'IlchonLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
