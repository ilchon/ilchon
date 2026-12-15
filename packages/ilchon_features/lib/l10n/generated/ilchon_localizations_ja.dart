// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'ilchon_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class IlchonLocalizationsJa extends IlchonLocalizations {
  IlchonLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get audienceExcludedCurrentNote => '現在の条件には含まれていません。\n次の条件から初期設定で共有されます。';

  @override
  String get audienceFailed => '変更できませんでした。\nしばらくしてからもう一度お試しください。';

  @override
  String get audienceImmediateNote => '切り替えると、いま出している条件と次に出す条件にすぐ反映されます。';

  @override
  String get audienceIntro => 'オンにした相手にだけ条件が届きます';

  @override
  String get audienceRestoredNote => 'バックアップから戻った相手なのでオフです。\nオンにすると条件が届きます。';

  @override
  String get audienceTitle => '条件を届ける相手';

  @override
  String get boardActionBuy => '購入';

  @override
  String get boardActionSell => '売却';

  @override
  String get boardAddJPY0 => '+1万';

  @override
  String get boardAddJPY1 => '+5万';

  @override
  String get boardAddJPY2 => '+10万';

  @override
  String get boardAddJPY3 => '+50万';

  @override
  String get boardAddKRW0 => '+1万';

  @override
  String get boardAddKRW1 => '+5万';

  @override
  String get boardAddKRW2 => '+10万';

  @override
  String get boardAddKRW3 => '+100万';

  @override
  String get boardAddSats0 => '+1万 sats';

  @override
  String get boardAddSats1 => '+5万 sats';

  @override
  String get boardAddSats2 => '+10万 sats';

  @override
  String get boardAddSats3 => '+100万 sats';

  @override
  String get boardAddUSD0 => '+10';

  @override
  String get boardAddUSD1 => '+50';

  @override
  String get boardAddUSD2 => '+100';

  @override
  String get boardAddUSD3 => '+500';

  @override
  String get boardAmountHelper => 'ビットコインをいくら分取引するか入力します';

  @override
  String get boardAmountHelperSats => '取引するビットコイン数量をサトシ(sats)で入力します';

  @override
  String get boardAmountLabel => '金額';

  @override
  String get boardAudience => '届ける相手';

  @override
  String get boardBuyerHint => '条件が合う売り手をタップしてルームを開きます。\n受け取り用のライトニングインボイスを送ります。';

  @override
  String get boardBuyerHintAny => '条件が合う売り手をタップしてルームを開きます。\n受取先（ライトニングインボイスまたはオンチェーンアドレス）を送ります。';

  @override
  String get boardBuyerHintOnchain => '条件が合う売り手をタップしてルームを開きます。\n受け取り用のオンチェーンアドレスを送ります。';

  @override
  String get boardChangeWarn => '売買の方向、通貨、取引方法を変えると、選んだつながりへ新しい条件が送り直されます。';

  @override
  String get boardCheckingBody => '条件が合うつながりが見つかると、ここに表示されます';

  @override
  String get boardCheckingTitle => 'つながりを確認しています';

  @override
  String get boardChooseViewers => '条件を受け取る相手を選択';

  @override
  String get boardColBuy => '購入';

  @override
  String get boardColSell => '売却';

  @override
  String get boardConnect => 'つながりを追加';

  @override
  String get boardConnectFirst => 'つながりを追加';

  @override
  String get boardCurJPY => '日本円';

  @override
  String get boardCurKRW => '韓国ウォン';

  @override
  String get boardCurSats => 'sats';

  @override
  String get boardCurUSD => '米ドル';

  @override
  String get boardCurrencyLabel => '通貨';

  @override
  String get boardEdit => '編集';

  @override
  String get boardEmptyBody => '選んだつながりにだけ暗号化して送ります。\n外したい相手は外せます。';

  @override
  String get boardEmptyNoContacts => '直接会ってお互いのQRコードを読み取り、つながりを追加します。\n条件を出すと、選んだ相手に届きます。';

  @override
  String get boardEmptyTitle => '条件を登録するまで、何も表示されません';

  @override
  String get boardErrAmount => '0より大きい金額を入力してください';

  @override
  String get boardErrFee => 'プレミアムは−50%から+50%の間で入力してください';

  @override
  String get boardErrRange => '金額またはプレミアムが範囲外です。\n金額を減らし、プレミアムは−50%〜+50%の間で入力してください。';

  @override
  String boardExpiresDays(int days) {
    return 'あと$days日で自動終了';
  }

  @override
  String boardExpiresHours(int hours) {
    return 'あと$hours時間で自動終了';
  }

  @override
  String get boardExpiresSoon => 'まもなく自動終了';

  @override
  String get boardFeeHelper => '相場より高くするなら+、安くするなら−で入力します';

  @override
  String get boardFeeLabel => 'プレミアム（相場比%）';

  @override
  String get boardFlipSign => '符号を切り替え';

  @override
  String get boardFootnote => '自分の条件は選んだつながりにだけ届き、つながり以外には見えません';

  @override
  String get boardMarket => '相場';

  @override
  String get boardMatchesKept => '金額・プレミアムだけを変えても、選んだつながりにすぐ反映されます';

  @override
  String get boardMethodHint => '少なくとも1つは選んでください';

  @override
  String get boardMethodLabel => '取引方法';

  @override
  String get boardMine => '自分の条件';

  @override
  String get boardMyEmpty => '掲載中の条件はありません';

  @override
  String get boardNoContacts => 'まだつながりがありません。\n直接会って追加した相手に条件を送れます。';

  @override
  String get boardNoContactsTitle => 'まだつながりがありません';

  @override
  String get boardOfferEditNotice => '変更した条件は、選んだ相手にもう一度送られます。';

  @override
  String boardOfferMeta(String side, String currency) {
    return '$side・$currency';
  }

  @override
  String boardOfferMetaMethod(String side, String currency, String method) {
    return '$side・$currency・$method';
  }

  @override
  String get boardOnlyLightning => 'ライトニングのみ';

  @override
  String get boardOnlyOnchain => 'オンチェーンのみ';

  @override
  String get boardOpenRoomHint => 'タップしてチャットを開く';

  @override
  String boardOpeningBuy(String amount) {
    return 'こんにちは、$amount分を買いたいです。可能でしょうか？';
  }

  @override
  String boardOpeningSell(String amount) {
    return 'こんにちは、$amount分を売りたいです。可能でしょうか？';
  }

  @override
  String get boardOptJPY => '円 ¥';

  @override
  String get boardOptKRW => 'ウォン ₩';

  @override
  String get boardOptLightning => 'ライトニング';

  @override
  String get boardOptOnchain => 'オンチェーン';

  @override
  String get boardOptSats => 'サトシ (sats)';

  @override
  String get boardOptUSD => 'ドル \$';

  @override
  String get boardPost => '条件を登録';

  @override
  String get boardPostFailed => '条件を登録できませんでした。\nしばらくしてからもう一度お試しください。';

  @override
  String get boardPosted => '条件を登録しました';

  @override
  String boardPostedDaysAgo(int days) {
    return '$days日前に登録';
  }

  @override
  String boardPostedHoursAgo(int hours) {
    return '$hours時間前に登録';
  }

  @override
  String get boardPostedJustNow => 'たった今登録';

  @override
  String boardPreviewBuy(String amount, String fee) {
    return '$amount分のビットコインを相場$feeで買います';
  }

  @override
  String boardPreviewBuyFlat(String amount) {
    return '$amount分のビットコインを相場どおりに買います';
  }

  @override
  String get boardPreviewEmpty => '金額を入力すると、ここにプレビューが表示されます';

  @override
  String boardPreviewSats(String sats) {
    return 'いまの相場で約$sats sats';
  }

  @override
  String boardPreviewSell(String amount, String fee) {
    return '$amount分のビットコインを相場$feeで売ります';
  }

  @override
  String boardPreviewSellFlat(String amount) {
    return '$amount分のビットコインを相場どおりに売ります';
  }

  @override
  String boardProgress(int asked, int answered) {
    return 'つながり$asked人のうち$answered人を確認しました';
  }

  @override
  String boardProgressAll(int asked) {
    return 'つながり$asked人全員を確認しました';
  }

  @override
  String get boardProgressAllOne => 'つながり1人を確認しました';

  @override
  String boardProgressOne(int asked, int answered) {
    return 'つながり$asked人のうち$answered人を確認しました';
  }

  @override
  String get boardProgressStarting => 'つながりに静かに問い合わせています';

  @override
  String boardRateLabel(String amount) {
    return '参考相場 · 1 BTC ≈ $amount';
  }

  @override
  String get boardRateRetry => '相場を再取得';

  @override
  String boardRates(String list) {
    return '1 BTC ≈ $list';
  }

  @override
  String get boardRatesUnavailable => '相場を確認できないため、satsの予想数量は表示しません';

  @override
  String get boardReceivedTitle => 'つながりが登録した条件';

  @override
  String boardRefKrw(String amount) {
    return '現在レートで約 $amount';
  }

  @override
  String get boardRefLoading => '相場を読み込んでいます。';

  @override
  String boardRefSats(String sats) {
    return '現在レートで約 $sats sats';
  }

  @override
  String get boardRefStale => '過去の相場に基づく目安です。取引前に最新相場を確認してください。';

  @override
  String get boardRefUnavailable => '相場を取得できませんでした。入力金額のみ表示します。';

  @override
  String boardSats(String sats) {
    return '≈ $sats sats';
  }

  @override
  String boardSatsUnit(String sats) {
    return '$sats sats';
  }

  @override
  String get boardSellerHint => '条件が合う買い手をタップしてルームを開きます。\n入金を確認してから、相手のライトニングインボイスにビットコインを送ります。';

  @override
  String get boardSellerHintAny => '条件が合う買い手をタップしてルームを開きます。\n入金を確認してから、相手が送った受取先にビットコインを送ります。';

  @override
  String get boardSellerHintOnchain => '条件が合う買い手をタップしてルームを開きます。\n入金を確認してから、相手のアドレスにビットコインを送ります。';

  @override
  String boardSendSending(int count) {
    return '$count人に送信中です';
  }

  @override
  String get boardSendSent => '選んだ全員に送りました';

  @override
  String get boardSheetEdit => '条件を編集';

  @override
  String get boardSheetNew => '条件を登録';

  @override
  String get boardSheetPrivacy => '登録した条件は、選んだつながりにだけ暗号化して送られます';

  @override
  String get boardSheetWallet => 'ビットコインを送受信するには、ビットコインウォレットが必要です';

  @override
  String boardSideBuy(String currency) {
    return '$currencyを払ってビットコインを受け取ります';
  }

  @override
  String get boardSideBuySats => 'ビットコインを受け取り通貨を送ります';

  @override
  String get boardSideLabel => '方向';

  @override
  String boardSideSell(String currency) {
    return 'ビットコインを送って$currencyを受け取ります';
  }

  @override
  String get boardSideSellSats => 'ビットコインを送り通貨を受け取ります';

  @override
  String get boardSortAmount => '金額が近い順';

  @override
  String get boardSortFee => 'プレミアムが有利な順';

  @override
  String get boardSortLabel => '並べ替え';

  @override
  String boardStatusChecking(int answered, int asked) {
    return '登録済み・送信中 $answered/$asked';
  }

  @override
  String boardStatusMatchOne(int count) {
    return '登録済み・一致$count人';
  }

  @override
  String boardStatusMatches(int count) {
    return '登録済み・一致$count人';
  }

  @override
  String get boardStatusNoContacts => '登録済み・共有するにはつながりを追加';

  @override
  String get boardStatusNoMatch => '登録済み・一致なし';

  @override
  String get boardSubmitEdit => '変更を保存';

  @override
  String get boardSubmitNew => '条件を登録';

  @override
  String get boardTitle => '取引条件の一覧';

  @override
  String get boardTradable => '取引可能';

  @override
  String get boardUnitLabel => '取引単位';

  @override
  String get boardUpdated => '条件を変更しました';

  @override
  String get boardViewersAdd => 'つながりを追加すると、自分の条件を送れます。';

  @override
  String get boardViewersChoose => '条件を受け取る相手を選択';

  @override
  String boardViewersCount(int count) {
    return '条件を受け取る相手：$count人';
  }

  @override
  String get boardWaitBody => 'つながりが条件を登録すると、ここに表示されます';

  @override
  String get boardWaitTitle => 'まだ出ている条件がありません';

  @override
  String get boardWithdraw => '取り下げる';

  @override
  String get boardWithdrawBody => '条件を受け取った相手の一覧からも表示が消えます。';

  @override
  String get boardWithdrawFailed => '条件を取り下げられませんでした。\nしばらくしてからもう一度お試しください。';

  @override
  String get boardWithdrawTitle => '条件を取り下げますか？';

  @override
  String get boardWithdrawn => '条件を取り下げました';

  @override
  String get boardZeroContactsBody => '直接会ってお互いのQRコードを読み取り、つながりを追加すると、条件をやり取りして取引できます。';

  @override
  String get boardZeroContactsTitle => 'まだつながりを追加していません';

  @override
  String chatsDonePreview(String amount) {
    return '$amount 取引完了';
  }

  @override
  String get chatsEmptyBody => '取引条件やつながりからチャットを始められます。';

  @override
  String get chatsEmptyPreview => 'まだメッセージはありません';

  @override
  String get chatsEmptyTitle => '進行中のチャットはありません';

  @override
  String get connectAlreadyBody => '相手がまだ読み取っていない場合は、自分のQRコードを見せてください。';

  @override
  String get connectAlreadyTitle => 'すでにつながっています';

  @override
  String get connectCamBusy => 'ほかのアプリがカメラを使っています。\n下にコードを貼り付けてください。';

  @override
  String get connectCamDenied => 'カメラの許可がオフになっています。\n許可をオンにするか、下にコードを貼り付けてください。';

  @override
  String get connectCamDismissed => 'カメラが許可されませんでした。\nQRを読み取るにはカメラを許可するか、下にコードを貼り付けてください。';

  @override
  String get connectCamFailed => 'カメラを使えませんでした。\nもう一度試すか、下にコードを貼り付けてください。';

  @override
  String get connectCamHttps => 'カメラはhttpsでのみ使えます。\n下にコードを貼り付けてください。';

  @override
  String get connectCamNone => 'カメラが見つかりませんでした。\n下にコードを貼り付けてください。';

  @override
  String get connectCamUnavailable => 'カメラを使えません。\n下にコードを貼り付けてください。';

  @override
  String get connectCameraIntro => 'Use your camera to scan their QR.';

  @override
  String get connectCameraRequest => 'Allow camera access in your browser.';

  @override
  String get connectCameraSettings => 'Allow camera access in your browser settings for this site.';

  @override
  String get connectCameraStart => 'Turn on camera';

  @override
  String get connectCameraStop => 'Turn off camera';

  @override
  String get connectClose => '閉じる';

  @override
  String get connectCopied => 'コードをコピーしました';

  @override
  String get connectCopy => 'コードをコピー';

  @override
  String get connectCopyFailed => 'コピーできませんでした';

  @override
  String get connectDoneBody => 'これでお互いに条件を送り、チャットで取引できます。';

  @override
  String get connectDoneTitle => 'つながりを追加しました';

  @override
  String get connectErrExpired => 'コードの有効期限が切れました。\n相手の新しいQRをもう一度読み取ってください。';

  @override
  String get connectErrInvalid => 'つながり追加用のQRコードではありません。\n相手の「つながりを追加」画面にあるQRコードを読み取ってください。';

  @override
  String get connectErrNetwork => 'インターネット接続を確認して、もう一度お試しください。';

  @override
  String get connectErrPeerNewer => '相手のアプリのほうが新しいです。\nアプリを更新してから、もう一度試してください。';

  @override
  String get connectErrSelf => '自分のQRです。\n相手のQRを読み取ってください。';

  @override
  String get connectErrTimeout => '時間切れです。\nお互いの新しいQRコードを読み取ってください。';

  @override
  String get connectErrUnknown => '問題が発生しました。\nもう一度試してください。';

  @override
  String get connectFailedTitle => 'つながりを追加できませんでした';

  @override
  String get connectGoMine => '自分のQRを見せる';

  @override
  String get connectJumpPaste => 'コードを手動で入力';

  @override
  String get connectLead => '直接会って、お互いのQRコードを読み取ってください。';

  @override
  String get connectLinking => 'つながりを追加しています';

  @override
  String get connectLinkingBody => '相手がまだ読み取っていなければ、自分のQRコードを見せてください。\n追加が終わるまでお待ちください。';

  @override
  String get connectMineHint => '相手にこの画面を見せてください';

  @override
  String get connectMyQrImageLabel => 'つながり追加用の自分のQRコード';

  @override
  String get connectNameHelper => 'この名前は自分にだけ表示されます。\nつながりを復元すると名前も戻ります。';

  @override
  String get connectNameLabel => 'この人を何と呼びますか？';

  @override
  String get connectNamePlaceholder => '例：渋谷ミートアップのケンタ';

  @override
  String get connectNameSaveFailed => 'つながりは追加されましたが、名前を保存できませんでした。\nつながりの詳細画面でもう一度入力してください。';

  @override
  String get connectNoCamera => 'カメラが使えないとき';

  @override
  String get connectPaste => 'コードを手動で入力';

  @override
  String get connectPasteEmpty => '貼り付けるコードがありません';

  @override
  String get connectPasteHelper => '相手がコピーしたコードを貼り付けてください。';

  @override
  String get connectPasteLabel => '相手のコード';

  @override
  String get connectPastePlaceholder => 'ilchon:…';

  @override
  String get connectPasteSubmit => 'つながりを追加';

  @override
  String get connectPreparing => '準備しています';

  @override
  String get connectRetry => 'もう一度試す';

  @override
  String connectRotatesIn(int s) {
    return '$s秒後に新しいコードに変わります';
  }

  @override
  String get connectSaveAndClose => '保存して閉じる';

  @override
  String get connectSaveFailed => '名前を保存できませんでした';

  @override
  String get connectScanDone => '相手のQRコードを確認しました。\n次は自分のQRコードを見せてください。';

  @override
  String get connectScanHint => '相手の画面のQRを枠の中に合わせてください';

  @override
  String get connectScanPlaceholder => 'スマホではここでカメラが開きます。\nこの画面では、下に相手のコードを貼り付けてください。';

  @override
  String get connectScannedHint => '相手が自分のQRコードを読み取ると、一覧に追加されます。';

  @override
  String get connectShareOfferHelp => 'オンにすると、追加した相手に現在の条件がすぐ届きます。あとから条件の共有先を変更できます。';

  @override
  String get connectShareOfferTitle => '現在の取引条件も送る';

  @override
  String get connectSkip => 'あとで';

  @override
  String get connectStep1 => '相手が自分のQRを読み取る';

  @override
  String get connectStep2 => '自分が相手のQRを読み取る';

  @override
  String get connectStepDone => '完了';

  @override
  String get connectStepTodo => '未完了';

  @override
  String get connectStepWaiting => '待機中';

  @override
  String get connectTabMine => '自分のQR';

  @override
  String get connectTabScan => '相手のQRを読む';

  @override
  String get connectTitle => 'つながりを追加';

  @override
  String get connectViewLabel => '画面の切り替え';

  @override
  String get connectWaitingPeer => 'あとは相手の確認だけです';

  @override
  String get connectWaitingPeerBody => 'この画面を閉じても、相手が確認すると一覧に追加されます。\n追加されなければ、お互いの新しいQRコードを読み取ってください。';

  @override
  String get contactsActiveTradesTitle => '進行中のチャット';

  @override
  String get contactsAddName => '名前を付けてください';

  @override
  String get contactsAudienceFailed => '取引条件の共有設定を変更できませんでした';

  @override
  String get contactsBadgeReopening => '再接続中';

  @override
  String get contactsBadgeRestored => '復元済み';

  @override
  String get contactsChannelLabel => '接続の状態';

  @override
  String get contactsChannelOpen => '接続済み';

  @override
  String get contactsChannelReopening => '接続を再び開いています。\nメッセージはしばらくしてから送られます。';

  @override
  String get contactsConnect => 'つながりを追加';

  @override
  String contactsCount(int n) {
    return '$n人';
  }

  @override
  String get contactsDelete => 'つながりを削除';

  @override
  String get contactsDeleteAction => 'つながりを削除';

  @override
  String get contactsDeleteBody =>
      '相手には通知されず、今後あなたの条件は届きません。すでに受け取った条件は相手に残る場合があります。\n再度追加するには、直接会ってお互いのQRコードを読み取る必要があります。';

  @override
  String get contactsDeleteConfirm => '削除';

  @override
  String get contactsDeleteFailed => 'つながりを削除できませんでした';

  @override
  String get contactsDeleteSuccess => 'つながりを削除しました';

  @override
  String get contactsDeleteTitle => 'このつながりを削除しますか？';

  @override
  String get contactsDeleted => '削除しました';

  @override
  String get contactsEmptyBody => '直接会ってお互いのQRコードを読み取り、つながりを追加します。';

  @override
  String get contactsEmptyTitle => 'まだつながりがありません';

  @override
  String get contactsIntro => '直接会って追加した相手を確認できます。';

  @override
  String contactsKeyLabel(String key) {
    return '公開鍵 $key';
  }

  @override
  String get contactsNameHelper => 'この名前は自分にだけ表示されます。\nつながりを復元すると名前も戻ります。';

  @override
  String get contactsNameLabel => '名前';

  @override
  String get contactsNamePlaceholder => '例：渋谷ミートアップのケンタ';

  @override
  String get contactsNostrCheck => 'NIP-05を確認';

  @override
  String get contactsNostrInput => 'Nostrの公開鍵';

  @override
  String get contactsNostrInvalid => 'npub、nprofile、または64桁の16進数の公開鍵を入力してください。';

  @override
  String get contactsNostrLink => 'リンク';

  @override
  String get contactsNostrLoad => '読み込む';

  @override
  String get contactsNostrNotConfirmed => 'このドメインでこのアカウントを確認できませんでした';

  @override
  String get contactsNostrNotFound => 'プロフィールを読み込めませんでした。\n公開鍵とインターネット接続を確認して、もう一度試してください。';

  @override
  String get contactsNostrPointsHere => 'このドメインはこのアカウントを指しています';

  @override
  String get contactsNostrPrivacy =>
      '公開されているNostrプロフィールを、この端末にだけ表示します。相手には通知せず、画像も読み込みません。\n取得するときに3か所の公開リレーは、あなたのIPアドレスと調べた公開鍵を見ることができます。NIP-05を確認すると、そのドメインのサーバーもあなたのIPアドレスを見ることができます。';

  @override
  String get contactsNostrStorageFailed => 'この端末に保存できませんでした。\nブラウザの保存容量を確認してください。';

  @override
  String get contactsNostrTitle => 'Nostrプロフィールをリンク';

  @override
  String get contactsNostrUnlink => 'リンクを解除';

  @override
  String get contactsNostrUnnamed => '名前のないNostrプロフィール';

  @override
  String get contactsNostrWarning => 'npubを入力した人が本当にそのアカウントの持ち主かどうかは確認しません。\n直接会った相手に聞いてください。';

  @override
  String get contactsOpenRoom => 'チャットを開く';

  @override
  String get contactsReceivesCurrentExcluded => '今回は除外・次回は受取';

  @override
  String get contactsReceivesLabel => '私の条件を受け取る';

  @override
  String get contactsReceivesNo => '受け取りません';

  @override
  String get contactsReceivesYes => '受け取ります';

  @override
  String get contactsSave => '名前を保存';

  @override
  String get contactsSaveFailed => '名前を保存できませんでした';

  @override
  String get contactsSaved => '名前を保存しました';

  @override
  String get contactsSearchEmpty => '該当する人がいません';

  @override
  String get contactsSearchLabel => '名前で探す';

  @override
  String get contactsSheetTitle => 'つながりの管理';

  @override
  String contactsSince(String date) {
    return '$dateに追加';
  }

  @override
  String get contactsTitle => 'つながり';

  @override
  String get contactsUnnamed => '名前なし';

  @override
  String get contactsUnreadBadge => '新しいメッセージ';

  @override
  String get homeActionConnect => 'つながりを追加';

  @override
  String get homeActionSettings => 'アプリ設定';

  @override
  String get homeTabChats => 'チャット';

  @override
  String get homeTabContacts => 'つながり';

  @override
  String get homeTabOffers => '条件';

  @override
  String get installAndroidBody => 'ホーム画面にインストールすると、アプリのように使えます';

  @override
  String get installAndroidButton => 'インストール';

  @override
  String get installAndroidManual => 'Chrome右上の⋮メニュー →「アプリをインストール」または「ホーム画面に追加」';

  @override
  String get installCopyLink => 'リンクをコピー';

  @override
  String get installCopyUrlFallback => 'リンクをコピーできませんでした。アドレスバーから現在のURLをコピーしてください。';

  @override
  String get installGateBody => 'ilchonはスマートフォンで使うアプリです。\nスマートフォンのカメラでQRを読み取って開いてください。';

  @override
  String get installGateTitle => 'スマートフォンで開いてください';

  @override
  String get installInappBody => 'いまは別のアプリ内のブラウザで開かれています。\nここでは一部の機能が使えなかったり、データが消えたりすることがあります。';

  @override
  String get installInappMenuHint => 'アプリのメニューに「別のブラウザで開く」があれば、それをタップしてもかまいません';

  @override
  String get installInappStep1 => '下のボタンでリンクをコピーします';

  @override
  String get installInappStep2 => 'SafariかChromeを開きます';

  @override
  String get installInappStep3 => 'アドレスバーに貼り付けて移動します';

  @override
  String get installInappTitle => 'SafariかChromeで開いてください';

  @override
  String get installIosContinue => 'インストールせずに続ける';

  @override
  String get installIosStep1 => 'ブラウザの共有ボタンをタップします';

  @override
  String get installIosStep2 => '「ホーム画面に追加」をタップします';

  @override
  String get installIosStep3 => 'ホーム画面に追加されたilchonのアイコンから開きます';

  @override
  String get installIosTitle => 'アプリとしてインストールしてから始めましょう';

  @override
  String get installIosWarn => 'ブラウザとインストールしたアプリは、データを別々に保存します。\nここで作った鍵はインストールしたアプリには入らないので、鍵を作る前に先にインストールしてください。';

  @override
  String get installLinkCopied => 'リンクをコピーしました';

  @override
  String get installLinkCopyFailed => 'リンクをコピーできませんでした。アドレスバーから現在のURLをコピーしてください。';

  @override
  String get installManualStepsPrimary => 'ブラウザのメニューから「ホーム画面に追加」を選んでインストールしてください。';

  @override
  String get lockAppName => 'ilchon';

  @override
  String get lockBack => '戻る';

  @override
  String get lockChooseBody => 'アプリを開くたびに、ロックを解除する必要があります';

  @override
  String get lockChooseNoneDev => 'ロックなし（開発用）';

  @override
  String get lockChoosePasskey => '顔認証か指紋でロック';

  @override
  String get lockChoosePasskeyHelp => 'この端末のパスキーでロックします。\nパスキーを削除した場合は、この端末のイルチョンのデータを削除し、12個の単語で復元してください。';

  @override
  String get lockChoosePin => '6桁のPINでロック';

  @override
  String get lockChoosePinHelp => 'この端末では顔認証や指紋認証でロックを解除できません。\nPINを忘れた場合は、この端末のイルチョンのデータを削除し、12個の単語で復元してください。';

  @override
  String get lockChooseTitle => '鍵をどうロックしますか？';

  @override
  String get lockCurrent => '現在の方法';

  @override
  String get lockCurrentPin => '現在のPIN';

  @override
  String get lockErrBusy => '処理中です。\n少し待ってください。';

  @override
  String get lockErrCancelled => 'キャンセルしました。\nもう一度試してください。';

  @override
  String get lockErrCorrupt => '保存された鍵が破損しています。\nこの端末のイルチョンのデータを削除し、12個の単語で復元してください。';

  @override
  String get lockErrGeneric => '問題が発生しました。\nもう一度試してください。';

  @override
  String get lockErrIdentityExists => '別のタブですでに鍵が作られています。\n再読み込みしてください。';

  @override
  String get lockErrMnemonic => '単語のつづりか順番が正しくありません。\nもう一度確認してください。';

  @override
  String get lockErrNetwork => 'インターネット接続を確認してください';

  @override
  String get lockErrNotAllowed => 'いまは実行できません。\n再読み込みしてください。';

  @override
  String get lockErrPasskeyConfirm => 'パスキーを作成しました。\nもう一度タップして、顔認証か指紋認証で確認してください。';

  @override
  String get lockErrPasskeyMismatch => 'このパスキーでは鍵のロックを解除できません。\n最初にロックしたパスキーでもう一度試してください。';

  @override
  String get lockErrPinMismatch => '2つのPINが一致しません';

  @override
  String lockErrPinWait(String time) {
    return '$time後に、もう一度入力できます';
  }

  @override
  String get lockErrPrf => 'この端末は顔認証や指紋認証のロックに対応していません。\n6桁のPINでロックしてください。';

  @override
  String get lockErrPrfUnlock => 'この端末でパスキーを読み取れませんでした。\n使えない場合は、この端末のイルチョンのデータを削除し、12個の単語で復元してください。';

  @override
  String get lockErrReauth => '確認してから時間が経ちました。\n画面を閉じて、もう一度開いてください。';

  @override
  String get lockErrResetFailed => 'アプリデータの削除が完了しませんでした。\nほかのタブを閉じて、もう一度お試しください。';

  @override
  String get lockErrStorageDamaged => 'このスマートフォンの保存データを読み込めません';

  @override
  String get lockErrStorageUnavailable => 'ストレージを読み込めませんでした。\nアプリを開き直してください。';

  @override
  String get lockErrWeakPin => '同じ数字や連続した数字ではない6桁にしてください';

  @override
  String get lockErrWrongPin => 'PINが違います';

  @override
  String get lockLockAction => 'ロックして始める';

  @override
  String get lockLockSave => 'この方法に変更';

  @override
  String get lockLockScope => 'ロックを解除しないと、このスマートフォンに保存された鍵、つながり、チャット、口座番号は読み取れません。';

  @override
  String get lockNext => '次へ';

  @override
  String get lockPasskeyMissingHint => 'パスキーを削除した場合は、この端末のイルチョンのデータを削除し、12個の単語で復元してください。';

  @override
  String get lockPathNew => '新しく始める';

  @override
  String get lockPathNewHelp => '新しい鍵と12個の単語を作ります';

  @override
  String get lockPathRestore => '12個の単語で復元';

  @override
  String get lockPathRestoreHelp => '鍵とバックアップしたつながりを復元します。\nチャットと出した条件は復元されません。';

  @override
  String get lockPin => '6桁のPIN';

  @override
  String get lockPinConfirm => 'PINをもう一度';

  @override
  String get lockReauthAction => '本人確認';

  @override
  String get lockReauthPasskeyBody => '鍵を守るため、もう一度本人確認をします。\n顔認証か指紋認証で確認してください。';

  @override
  String get lockReauthPinBody => '続けるにはPINを入力してください';

  @override
  String get lockResetBody =>
      'この端末のイルチョンから鍵、つながり、チャット、出した条件を削除します。\n12個の単語を用意してください。鍵とバックアップ済みのつながりは復元できますが、チャットと出した条件は復元できません。';

  @override
  String get lockResetConfirm => 'アプリデータを削除';

  @override
  String get lockResetFailed => 'アプリデータを削除できませんでした';

  @override
  String get lockResetLink => 'この端末のイルチョンのデータを削除';

  @override
  String get lockResetTitle => 'この端末のイルチョンのデータを削除しますか？';

  @override
  String get lockRestoreContinue => 'このまま続ける';

  @override
  String lockRestoreCount(int n) {
    return 'いまは$n個です。\n12個の単語をすべて入力してください。';
  }

  @override
  String get lockRestoreField => '12個の単語';

  @override
  String get lockRestoreHelp => 'スペースで区切って、順番どおりに入力してください';

  @override
  String get lockRestoreNotFound => 'この12個の単語で保存されたつながりの一覧が見つかりませんでした。\n12個の単語をもう一度確認してください。';

  @override
  String lockRestoreNotInList(String list) {
    return '$list番目の単語は単語リストにありません';
  }

  @override
  String lockRestoreNotInListMany(String list) {
    return '$list番目の単語は単語リストにありません';
  }

  @override
  String get lockRestoreRetype => '入力し直す';

  @override
  String get lockRestoreTitle => '12個の単語で復元';

  @override
  String lockRestoreUnknown(String list) {
    return '$list番目の単語を確認してください';
  }

  @override
  String lockRestoreUnknownMany(String list) {
    return '$list番目の単語を確認してください';
  }

  @override
  String get lockSetupIntro => '会った人とだけビットコインを取引します。\nまず、この端末で自分の鍵を作ります。';

  @override
  String get lockStartNoLockDev => 'ロックせずに始める';

  @override
  String get lockUnlock => 'ロック解除';

  @override
  String get lockUnlockPasskeyBody => '顔認証か指紋認証でロックを解除します';

  @override
  String get lockUnlockPinBody => '6桁のPINを入力してロックを解除します';

  @override
  String get lockUnlockTitle => 'ロックされています';

  @override
  String get lockWordsBody =>
      'スマートフォンをなくしても、この英単語12個（リカバリーフレーズ）で鍵とつながりの一覧を復元できます。\n12個の単語を見た人は誰でもあなたになりすませるので、紙に書いて、自分だけが知っている場所に保管してください。';

  @override
  String get lockWordsCheckRequired => '書き留めたらチェックを入れてください';

  @override
  String get lockWordsCopied => '12個の単語をコピーしました';

  @override
  String get lockWordsCopy => '12個の単語をコピー';

  @override
  String get lockWordsCopyFailed => 'コピーできませんでした。手で書き留めてください。';

  @override
  String get lockWordsPhishing => '12個の単語を尋ねる人やリンクは詐欺です。\nilchonアプリの外では、12個の単語を入力しないでください。';

  @override
  String get lockWordsSaved => '12個の単語を順番どおりに書き留めました';

  @override
  String get lockWordsTitle => '12個の単語を書き留めてください';

  @override
  String get pinForgotLink => 'PINをお忘れですか？';

  @override
  String get pinKeypadClear => 'クリア';

  @override
  String get pinKeypadDelete => '削除';

  @override
  String get pinKeypadShuffle => 'キーを並べ替え';

  @override
  String get pinSetupSaving => '安全に保存しています…';

  @override
  String get pinSetupStep1Title => '6桁のPINを入力してください';

  @override
  String get pinSetupStep2Title => 'もう一度入力してください';

  @override
  String pinStepProgress(int step) {
    return '$step / 2';
  }

  @override
  String get pinUnlockChecking => '確認しています…';

  @override
  String get pinUnlockPrompt => '6桁のPINを入力してください';

  @override
  String get roomActivePlaceJump => 'チャットで見る';

  @override
  String get roomActivePlacePinned => 'いまの取引の受取先';

  @override
  String get roomAddressShared => '受取アドレスのメッセージを送りました。\n届いたかどうかはウォレットで確認してください。';

  @override
  String get roomAddressWait => '相手に受取アドレスを依頼してください。\n届いたら、カードのアドレスと金額を確認して、ウォレットから送ってください。';

  @override
  String get roomAddressWaitDeposit => '受取アドレスが届いていても、入金を確認するまでは送らないでください';

  @override
  String get roomAgreeAgain => '以前の条件ではなく、金額と価格を改めて確認してください';

  @override
  String get roomAgreeStep => '金額と価格を合わせる';

  @override
  String get roomAllDone => '残りの金額がないため、条件を取り下げました。\nチャットは続けられます。';

  @override
  String get roomAskAccount => 'チャットで売り手の振込先を聞きます';

  @override
  String get roomBuy => '購入';

  @override
  String get roomBuyDone => 'ビットコインが届いたら「取引完了」をタップ';

  @override
  String get roomBuyDoneOnchain => 'ウォレットに届いたのが確認できたら、完了にしてください。\nオンチェーンは、ブロックに取り込まれるまで10分以上かかることがあります。';

  @override
  String get roomBuyInvoice => 'ビットコインの受取先を送る';

  @override
  String get roomBuyInvoiceWallet => 'ビットコインを受け取るには、ウォレットが必要です';

  @override
  String roomBuyRole(String currency) {
    return '自分は$currencyを送り、satsを受け取ります';
  }

  @override
  String roomBuyTransfer(String currency) {
    return '売り手の口座に$currencyを振り込む';
  }

  @override
  String get roomChipAskAccount => '振込先を聞く';

  @override
  String get roomChipAskInvoice => '受取先を聞く';

  @override
  String get roomChipSendAccount => '振込先を送る';

  @override
  String get roomCopied => 'コピーしました';

  @override
  String get roomCopy => 'コピー';

  @override
  String get roomCopyAddress => 'アドレスをコピー';

  @override
  String get roomCopyAddressOnly => 'アドレスだけコピー';

  @override
  String get roomCopyFailed => 'コピーできませんでした';

  @override
  String get roomCopyLink => 'リンクをコピー';

  @override
  String get roomDoneAmountLabel => '取引した金額';

  @override
  String roomDoneApply(String amount) {
    return '自分も$amountを完了にする';
  }

  @override
  String roomDoneAsk(String amount) {
    return '$amountを取引完了にすると、元に戻せません。\n本当に完了にしますか？';
  }

  @override
  String get roomDoneCheckBuyer => '銀行振込の履歴と、ウォレットでビットコインを受け取った履歴を確認してください。';

  @override
  String get roomDoneCheckSeller => '振込の入金額と振込人名義、ビットコインの送金が完了したかを確認してください。';

  @override
  String get roomDoneCompleted => '二人とも完了にしました。\n取引は終わりました。';

  @override
  String get roomDoneConfirm => '完了にする';

  @override
  String get roomDoneConfirmShort => '完了として記録';

  @override
  String get roomDoneConsequence => '自分の残額から差引';

  @override
  String get roomDoneDeductMine => '確認すると、自分の取引条件の残額から差し引かれます。';

  @override
  String get roomDoneErrPositive => '0より大きい金額を入力してください';

  @override
  String roomDoneErrTooMuch(String amount) {
    return '自分の残りの金額$amountを超えることはできません';
  }

  @override
  String get roomDoneFailed => '完了にできませんでした。\nもう一度お試しください。';

  @override
  String roomDoneHelper(String amount) {
    return '一部だけ取引した場合は、実際に取引した金額だけを入力してください。\n自分の残りの金額$amountから差し引かれ、全額が差し引かれると条件を取り下げます。';
  }

  @override
  String roomDoneMismatchStatus(String mine, String peer) {
    return '金額が一致していません（自分：$mine／相手：$peer）。チャットで金額を確認してください。';
  }

  @override
  String get roomDoneMyConfirmedLabel => '自分が確認する取引金額';

  @override
  String get roomDoneNotice1 => 'このアプリでは送金しません。\n法定通貨は銀行振込で、ビットコインは各自のウォレットでやり取りします。';

  @override
  String get roomDoneNotice1Onchain => 'このアプリでは送金しません。\n法定通貨は銀行振込で、ビットコインは各自のウォレットでやり取りします。';

  @override
  String roomDoneNotice2(String name) {
    return '銀行振込の明細の振込名義が、$nameさんの実際の名前と一致しているか必ず確認してください。';
  }

  @override
  String get roomDoneOk => '取引完了にしました';

  @override
  String roomDonePeerMarkedLabel(String amount) {
    return '相手が記録した金額：$amount';
  }

  @override
  String get roomDoneSellerFirst => 'ビットコインを送ってからタップしてください。\nタップすると、いまの受取先は無効になります。';

  @override
  String get roomDoneTitle => '取引完了にする';

  @override
  String get roomDoneWaiting => '自分は完了にしました。\n相手も完了にすると取引が終わります。';

  @override
  String roomDoneWaitingStatus(String amount) {
    return '$amountを完了として記録しました。相手の確認を待っています。';
  }

  @override
  String get roomDraftHint => '最初のメッセージの下書きです。そのまま送信することも、編集してから送信することもできます。';

  @override
  String get roomEmptyBody => 'チャットを始めましょう。\n取引金額と支払い方法を決めてください。';

  @override
  String get roomEmptyEither => 'チャットを始めましょう。\n取引条件に合ったライトニングインボイスやオンチェーンアドレスをやり取りできます。';

  @override
  String get roomEmptyOnchain => 'チャットを始めましょう。\n相手のオンチェーンアドレスを受け取ったり、自分のアドレスを送ったりできます。';

  @override
  String get roomEmptyTitle => 'まだメッセージがありません';

  @override
  String roomFee(String fee) {
    return 'プレミアム $fee';
  }

  @override
  String get roomInputPlaceholder => 'メッセージを入力';

  @override
  String get roomInvAnyAmount => '金額なし';

  @override
  String get roomInvConfirmDeposit => 'Confirm the deposit before opening the wallet.';

  @override
  String get roomInvExpired => '期限切れ';

  @override
  String roomInvExpiresAt(String time) {
    return '$timeに期限切れ';
  }

  @override
  String roomInvFiat(String amount) {
    return '自分の価格で約$amount';
  }

  @override
  String get roomInvHideQr => 'QRを閉じる';

  @override
  String get roomInvInactive => 'いまの取引の受取先ではありません。\nビットコインを送らないでください。';

  @override
  String get roomInvIssueDifferentAmount => '取引金額と異なります。';

  @override
  String get roomInvIssueExpired => '有効期限が切れたインボイスです。\n支払わずに、新しいインボイスを受け取ってください。';

  @override
  String roomInvIssueNetwork(String network) {
    return 'ビットコインのメインネットのインボイスではありません（$network）。\n支払わないでください。';
  }

  @override
  String get roomInvIssueNoAmount => '金額が入っていないインボイスです。\n合意した金額をウォレットで自分で入力する必要があります。';

  @override
  String get roomInvIssueNoAmountOnchain => '金額が入っていないアドレスです。\n合意した金額をウォレットで自分で入力する必要があります。';

  @override
  String get roomInvIssueOver => '取引金額より多く請求されています。\n支払う前に金額をもう一度確認してください。';

  @override
  String get roomInvIssueOverOnchain => '取引金額より多い金額が入っているアドレスです。\n送る前に金額をもう一度確認してください。';

  @override
  String get roomInvIssueSoon => 'まもなく有効期限が切れます。\n間に合わなければ、新しいインボイスを受け取ってください。';

  @override
  String get roomInvLabel => 'ライトニングインボイス';

  @override
  String roomInvLeftDays(int n) {
    return '残り$n日';
  }

  @override
  String roomInvLeftHours(int n) {
    return '残り$n時間';
  }

  @override
  String roomInvLeftMinutes(int n) {
    return '残り$n分';
  }

  @override
  String roomInvLeftSeconds(int n) {
    return '残り$n秒';
  }

  @override
  String get roomInvMemo => '送信者のメモ';

  @override
  String roomInvMemoQuote(String memo) {
    return '「$memo」';
  }

  @override
  String get roomInvNotPayer => '買い手はインボイスを支払わず、ビットコインは売り手が送ります。\n支払うよう求められたら、不審な依頼です。';

  @override
  String get roomInvNotPayerOnchain => '買い手はこのアドレスに送らず、ビットコインは売り手が送ります。\n送るよう求められたら、不審な依頼です。';

  @override
  String get roomInvOpenHint => '入金を確認してからタップしてください。\nウォレットが開かない場合は「コピー」をタップして、ウォレットの送金画面に貼り付けてください。';

  @override
  String get roomInvOpenHintOnchain =>
      '入金を確認してからタップしてください。ウォレットが開かない場合は「リンクをコピー」をタップして、ウォレットの送金画面に貼り付けてください。\nリンクを受け付けないウォレットは「アドレスだけコピー」でアドレスを貼り付け、カードと同じ金額を入力してください。';

  @override
  String get roomInvOpenHintOnchainNoAmount =>
      '入金を確認してからタップしてください。\nウォレットが開かない場合は「アドレスをコピー」をタップしてウォレットの送金画面に貼り付け、合意した金額を自分で入力してください。';

  @override
  String get roomInvOpenWallet => 'ウォレットで開く';

  @override
  String get roomInvShowQr => 'QRを表示';

  @override
  String get roomInvWalletNotFound => 'ウォレットアプリが開いたか確認できませんでした。\n再試行する前に、ウォレットで送金履歴を確認してください。';

  @override
  String get roomInvoiceExpiredBuy => '送ったインボイスの有効期限が切れました。\nまだ支払われていなければ、ウォレットで新しく作って送ってください。';

  @override
  String get roomInvoiceExpiredSell => '相手のインボイスの有効期限が切れました。\nまだ支払っていなければ、新しいインボイスを依頼してください。';

  @override
  String get roomInvoiceReceived => '入金を確認したら、チャットのインボイスカードで金額と有効期限を確認し、「ウォレットで開く」をタップしてください。';

  @override
  String get roomInvoiceShared => 'ウォレットで作成したライトニングインボイス、または受け取り用のオンチェーンアドレスを貼り付けてください。';

  @override
  String get roomInvoiceWait => '相手にインボイスを依頼してください。\n届いたらコピーして、ウォレットに貼り付けてください。';

  @override
  String get roomInvoiceWaitDeposit => 'インボイスが届いていても、入金を確認するまでは支払わないでください';

  @override
  String get roomJPY => '日本円';

  @override
  String get roomKRW => '韓国ウォン';

  @override
  String get roomManualChecks => 'アプリはお金を動かさず、入金や支払いも確認しません。\n銀行と自分のウォレットで直接確認してください。';

  @override
  String get roomMarkDone => '取引完了';

  @override
  String get roomMe => '自分';

  @override
  String get roomMsgAskAccount => '振込先の口座を教えてください。';

  @override
  String get roomMsgAskInvoice => 'ビットコインの受取先（ライトニングインボイスまたはオンチェーンアドレス）を送ってください。';

  @override
  String get roomMsgAskInvoiceLightning => 'ビットコインを受け取るライトニングインボイスを送ってください。';

  @override
  String get roomMsgAskInvoiceOnchain => 'ビットコインを受け取るオンチェーンアドレスを送ってください。';

  @override
  String get roomMsgSendAccount => '振込先：';

  @override
  String get roomNeutralHint => '自分の取引条件がありません。\nチャットで、誰が買い手で誰が売り手か、金額と価格をまず確認してください。';

  @override
  String get roomNeutralRole => 'まず売買の方向を確認しましょう';

  @override
  String get roomNextSteps => '次にすること';

  @override
  String get roomNoBasisHint => '先に取引条件を選ぶか、チャットで金額と支払い方法を決めてください。';

  @override
  String get roomNoRate => '相場がありません。\n取引するsatsと価格をチャットで直接決めてください。';

  @override
  String get roomNotMatched => 'いまはこの相手と条件が合っていません。\nチャットは続けられます。';

  @override
  String get roomOnchainLabel => 'オンチェーンアドレス';

  @override
  String get roomOpeningLoading => 'チャットを開いています';

  @override
  String get roomPartialDone => '完了した金額を差し引きました。\n残りの金額は、改めて条件を合わせて取引してください。';

  @override
  String get roomPasteCheck => '貼り付けました。\n金額を確認してから送ってください。';

  @override
  String get roomPasteDenied => 'クリップボードを読み取れませんでした。\n入力欄に直接貼り付けてください。';

  @override
  String get roomPasteEmpty => 'クリップボードが空です';

  @override
  String get roomPasteExpired => 'すでに有効期限が切れたインボイスです。\nウォレットで新しく作ってください。';

  @override
  String get roomPasteInvalid => 'インボイスの形式が正しくありません。\nウォレットからもう一度コピーしてください。';

  @override
  String get roomPasteNetwork => 'ビットコインのメインネットのインボイスではありません。\nメインネットのウォレットで作ってください。';

  @override
  String get roomPasteNotInvoice => 'ライトニングインボイスではありません。\nlnbcで始まるインボイスをコピーしてください。';

  @override
  String roomPeerBuyer(String name) {
    return '$nameさんは買い手';
  }

  @override
  String roomPeerSeller(String name) {
    return '$nameさんは売り手';
  }

  @override
  String get roomRateWarningStale => '古い相場に基づく計算です。送金前に最新レートを確認してください。';

  @override
  String get roomRateWarningUnavailable => '相場を取得できず換算を表示できません。チャットで合意してください。';

  @override
  String get roomReceiveEmbeddedAmount => '貼り付けた支払いリクエストに含まれる金額で、リクエストを送ります。';

  @override
  String get roomReceiveMethodMismatchLightning => 'この取引条件ではライトニングのみ利用できます。ライトニングインボイスを貼り付けてください。';

  @override
  String get roomReceiveMethodMismatchOnchain => 'この取引条件ではオンチェーンのみ利用できます。オンチェーンアドレスを貼り付けてください。';

  @override
  String get roomReceivePromptBoth => 'ウォレットで作成したライトニングインボイス、または受け取り用のオンチェーンアドレスを貼り付けてください。';

  @override
  String get roomReceivePromptLightning => 'ウォレットで作成したライトニングインボイスを貼り付けてください。';

  @override
  String get roomReceivePromptOnchain => 'ウォレットで作成した受け取り用のオンチェーンアドレスを貼り付けてください。';

  @override
  String get roomRefLabel => '参考レート換算';

  @override
  String roomReopenAt(String time) {
    return '接続を開き直しています。\n$timeごろ再びつながります。';
  }

  @override
  String get roomReopenScan => '接続はまだ開き直されていません。\n会ってお互いのQRを読み取ると、すぐにつながります。';

  @override
  String get roomReopenSoon => '接続を開き直しています。\nまもなく再びつながります。';

  @override
  String get roomReqAddressHint => 'ライトニングインボイスまたはオンチェーンアドレス';

  @override
  String get roomReqAddressLabel => 'ビットコインの受取先';

  @override
  String get roomReqAmountLabel => '受け取る金額';

  @override
  String get roomReqChanged => 'その間に条件が変わったため、送りませんでした。\n金額をもう一度確認してください。';

  @override
  String get roomReqCustom => '金額を入力';

  @override
  String get roomReqErrAddrLightning => 'ライトニングインボイスです。\nここにはオンチェーンのアドレスを入力してください。';

  @override
  String get roomReqErrAddrTestnet => 'テストネットのアドレスです。\nメインネットのアドレスを入力してください。';

  @override
  String get roomReqErrAddrTypo => 'アドレスが1文字でも違うと使えません。\nウォレットからもう一度コピーしてください。';

  @override
  String get roomReqErrAddrUnsupported => 'この種類のアドレスはまだ使えません。\nウォレットで別のアドレスを受け取ってください。';

  @override
  String get roomReqErrBadAddress => 'ビットコインのメインネット用オンチェーンアドレスか確認してください。';

  @override
  String get roomReqErrBadLnAddress => 'ライトニングアドレスの形式ではありません';

  @override
  String get roomReqErrMismatch => '取得したインボイスが依頼と違うため、送りませんでした';

  @override
  String roomReqErrRange(int min, int max) {
    return 'このウォレットは$min〜$max satsのみ受け取れます';
  }

  @override
  String get roomReqErrRefused => 'ウォレットサービスがインボイスを作成しませんでした';

  @override
  String get roomReqErrReused => 'このチャットですでに送ったアドレスです。\nウォレットで新しいアドレスを用意してください。';

  @override
  String get roomReqErrRoom => '現在、このチャットには送信できません。\nしばらくしてからもう一度お試しください。';

  @override
  String get roomReqErrUnreachable => 'ウォレットサービスに接続できませんでした';

  @override
  String get roomReqFetching => 'ウォレットサービスからインボイスを取得しています';

  @override
  String get roomReqNoAddress => '設定にライトニングアドレスを入れておくと、アプリがインボイスを取得します';

  @override
  String get roomReqNoRate => '相場を取得できないため、金額を計算できません';

  @override
  String get roomReqOnchainManual => 'アドレスをチャットで直接送ってもかまいません';

  @override
  String get roomReqPaste => '貼り付け';

  @override
  String get roomReqPasteInvoice => 'インボイスを直接貼り付け';

  @override
  String roomReqPreset(String amount) {
    return '決めた金額で・$amount';
  }

  @override
  String roomReqSats(String sats) {
    return '約$sats sats';
  }

  @override
  String get roomReqSend => '送る';

  @override
  String roomReqTooMuch(String max) {
    return '取引可能金額（$max）まで送れます';
  }

  @override
  String get roomRoleBuyer => '自分は買い手';

  @override
  String get roomRoleSeller => '自分は売り手';

  @override
  String roomSatsAtBoth(String fee) {
    return 'プレミアム $feeの場合';
  }

  @override
  String roomSatsAtMine(String fee) {
    return '自分のプレミアム $feeの場合';
  }

  @override
  String roomSatsAtTheirs(String fee) {
    return '相手のプレミアム $feeの場合';
  }

  @override
  String get roomSatsHint => '2つの値の間で価格を決めてみてください';

  @override
  String get roomSatsUnit => 'sats';

  @override
  String get roomSelectOfferMine => '自分の条件で進める';

  @override
  String get roomSelectOfferTheirs => '相手の条件で進める';

  @override
  String get roomSell => '売却';

  @override
  String get roomSellAccount => 'チャットで自分の振込先口座を伝える';

  @override
  String get roomSellDone => 'ビットコインの送金を確認してから「取引完了」をタップ';

  @override
  String get roomSellPay => '相手のライトニングインボイスを自分のライトニングウォレットで支払う';

  @override
  String get roomSellPayOnchain => 'アプリはブロックチェーンを確認しません。\nウォレットで送金を終えたら、完了にしてください。';

  @override
  String get roomSellPayOnchainFee => 'オンチェーンの手数料は、送る側の自分のウォレットが上乗せします';

  @override
  String get roomSellPayOnchainTitle => '相手が送ったアドレスに、自分のビットコインウォレットから送る';

  @override
  String roomSellPayTo(String name) {
    return '送る相手：$nameさん\n振込名義がこの人と同じか確認してから送ってください。';
  }

  @override
  String roomSellRole(String currency) {
    return '自分は$currencyを受け取り、satsを送ります';
  }

  @override
  String get roomSellVerify => '自分の銀行で入金を確認する';

  @override
  String get roomSend => '送信';

  @override
  String get roomSendFailed => 'メッセージを送信できませんでした。\nもう一度試してください。';

  @override
  String get roomSendLightning => 'ライトニングインボイスを送る';

  @override
  String get roomSendOnchain => 'オンチェーンアドレスを送る';

  @override
  String get roomSep => '・';

  @override
  String get roomShowEarlier => '以前のメッセージを表示';

  @override
  String get roomStatusFailed => '送信失敗・再送信';

  @override
  String get roomStatusSending => '送信中...';

  @override
  String roomStepGo(int n, String title) {
    return '$n、$title';
  }

  @override
  String roomStepGoChecked(int n, String title) {
    return '$n、$title、インボイス送信済み';
  }

  @override
  String roomStepGoCheckedOnchain(int n, String title) {
    return '$n、$title、アドレス送信済み';
  }

  @override
  String get roomStepNext => '次へ';

  @override
  String get roomStepPrev => '前へ';

  @override
  String roomStepSummary(int n, int total, String title) {
    return 'ステップ$n/$total・$title';
  }

  @override
  String get roomStepsLabel => '取引の手順';

  @override
  String get roomSummaryTitle => '取引条件';

  @override
  String get roomSummaryToggle => '取引条件を折りたたむ/開く';

  @override
  String roomSysChangedAmount(String from, String to) {
    return '相手が条件を変更しました：金額 $from → $to';
  }

  @override
  String roomSysChangedBoth(String amountFrom, String amountTo, String feeFrom, String feeTo) {
    return '相手が条件を変更しました：金額 $amountFrom → $amountTo、プレミアム $feeFrom → $feeTo';
  }

  @override
  String roomSysChangedFee(String from, String to) {
    return '相手が条件を変更しました：プレミアム $from → $to';
  }

  @override
  String roomSysDoneMine(String amount) {
    return '$amountの取引を完了にしました';
  }

  @override
  String roomSysDoneTheirs(String amount) {
    return '相手が$amountの取引を完了にしました';
  }

  @override
  String get roomSysMatched => 'お互いの条件が合いました。\nここで取引について話し合えます。';

  @override
  String roomSysMoneyJPY(String amount) {
    return '$amount円';
  }

  @override
  String roomSysMoneyKRW(String amount) {
    return '$amountウォン';
  }

  @override
  String roomSysMoneyUSD(String amount) {
    return '\$$amount';
  }

  @override
  String get roomSysReopened => '相手との接続が再び開きました。\n口座やアドレスを受け取ったら、自分で直接確認してください。';

  @override
  String roomTooLong(int max) {
    return 'メッセージが長すぎます。\n$max文字まで送信できます。';
  }

  @override
  String get roomTradable => '取引可能な金額';

  @override
  String roomTradableShort(String amount) {
    return '$amount取引可能';
  }

  @override
  String get roomUSD => '米ドル';

  @override
  String get roomUnavailableBody => 'この相手とのチャットを開けませんでした。つながりの一覧に戻って、もう一度確認してください。';

  @override
  String get roomUnnamed => '名前のないつながり';

  @override
  String get roomVerifyName => '振込名義が相手本人の名前か、必ず確認してください';

  @override
  String get roomWalletOpenUncertain => 'ウォレットアプリが開いたか確認できませんでした。\n先にウォレットで送金履歴を確認してから、もう一度開くか、アドレスをコピーしてください。';

  @override
  String get roomWalletRetryOpen => 'もう一度開く';

  @override
  String get roomWriteAccount => '振込先のメッセージを書く';

  @override
  String get settingsAppTitle => 'アプリ設定';

  @override
  String get settingsBackupCheckingBody => 'リレーサーバー上の暗号化コピーを直接読み取って確認しています。';

  @override
  String get settingsBackupCheckingTitle => 'バックアップ状態を確認しています';

  @override
  String get settingsBackupEmptyBody => 'つながりを追加すると、リレーサーバーに暗号化して自動バックアップされます。';

  @override
  String get settingsBackupEmptyTitle => 'バックアップするつながりがまだありません';

  @override
  String get settingsBackupExportFailed => 'バックアップファイルを保存できませんでした。';

  @override
  String get settingsBackupExportFile => 'バックアップファイルを保存';

  @override
  String get settingsBackupExported => '暗号化バックアップファイルを保存しました。';

  @override
  String get settingsBackupIdleBody => '今すぐ確認を押すと、リレーサーバーのコピーを直接読み取って検証します。';

  @override
  String get settingsBackupIdleTitle => 'バックアップ状態はまだ確認されていません';

  @override
  String get settingsBackupImportFile => 'バックアップファイルを読み込む';

  @override
  String get settingsBackupImportInvalid => '破損しているか、別の鍵のバックアップファイルのため開けません。';

  @override
  String settingsBackupImported(int count) {
    return 'バックアップファイルから$count件のつながりを読み込みました。';
  }

  @override
  String get settingsBackupImportedNone => 'バックアップファイルを確認しました。新しく追加するつながりはありません。';

  @override
  String settingsBackupLastChecked(String date) {
    return '最終確認 $date';
  }

  @override
  String get settingsBackupNewerBody => '最新バージョンへ更新してからもう一度確認してください。';

  @override
  String get settingsBackupNewerTitle => 'より新しいバージョンのバックアップがあります';

  @override
  String get settingsBackupPartialTitle => '一部のサーバーにのみバックアップされています';

  @override
  String settingsBackupRelayCount(int total, int verified) {
    return '$total件中$verified件のリレーサーバーに保存されています。';
  }

  @override
  String get settingsBackupTitle => 'つながり一覧のバックアップ';

  @override
  String get settingsBackupUnavailableBody => '接続を確認して再試行するか、暗号化バックアップファイルを保存してください。';

  @override
  String get settingsBackupUnavailableTitle => 'リレーサーバーのバックアップを確認できませんでした';

  @override
  String get settingsBackupVerifiedTitle => 'つながり一覧はバックアップ済みです';

  @override
  String get settingsBackupVerifyNow => '今すぐ確認';

  @override
  String get settingsClose => '閉じる';

  @override
  String get settingsCopied => 'コピーしました';

  @override
  String get settingsCopy => 'コピー';

  @override
  String get settingsCopyFailed => 'コピーできませんでした';

  @override
  String get settingsHideKey => '公開鍵を隠す';

  @override
  String get settingsLanguage => '言語';

  @override
  String get settingsLegalDraftNote => '初期公開用の案内案です。正式な法的確認と規約は今後反映します。';

  @override
  String get settingsLegalPrivacyBody =>
      '電話番号、口座番号、チャットや取引履歴は中央サーバーに収集・保存せず、この端末に暗号化して保存します。\nただし、メッセージや暗号化イルチョンバックアップの配信、相場取得のためにNostrリレー（中継サーバー）や相場APIへ接続する際、端末のIPアドレスが接続先に伝わる場合があり、暗号化イベントのルームID・サイズ・時刻はリレーから見えることがあります。\n初期化や削除の前に、必ず12個の単語を安全な場所に控えて保管してください。';

  @override
  String get settingsLegalPrivacyHeading => 'プライバシー案内';

  @override
  String get settingsLegalRow => '利用案内とプライバシー';

  @override
  String get settingsLegalTermsBody =>
      'ilchonは、中央サーバー・仲介・エスクロー・資産保管なしでイルチョンと直接取引するためのツールです。\nビットコイン送金、銀行振込の確認、相手方の判断はすべてご自身の責任で行ってください。';

  @override
  String get settingsLegalTermsHeading => '取引と責任について';

  @override
  String get settingsLegalTitle => '利用案内とプライバシー';

  @override
  String get settingsLimit1 => 'エスクローはありません。\n相手を信頼して取引する必要があります。';

  @override
  String get settingsLimit2 => '銀行振込は銀行から見えます';

  @override
  String get settingsLimit3 => 'その気になったつながりは、方向を変えながら、あなたの売買の方向を探ることができます';

  @override
  String get settingsLimit4 => 'チャットと条件はこの端末にしかありません。\n12個の単語で復元しても、過去のチャットは戻りません。';

  @override
  String get settingsLimit5 => 'まだ初期開発段階のソフトウェアをもとに作られています';

  @override
  String get settingsLimitsTitle => '限界';

  @override
  String get settingsLnChecking => 'アドレスを確認しています';

  @override
  String get settingsLnConfirmBody =>
      'アプリはこのウォレットサービスに直接問い合わせてアドレスを確認し、チャットでインボイスを受け取るときにも利用します。サービスにはIPアドレス、リクエスト時刻、金額が伝わります。\nライトニングアドレスは相手に送信されません。';

  @override
  String get settingsLnConfirmOk => '確認して保存';

  @override
  String get settingsLnConfirmTitle => 'このウォレットサービスに確認しますか？';

  @override
  String get settingsLnErrBadAddress => 'ライトニングアドレスの形式ではありません';

  @override
  String get settingsLnErrRefused => 'ウォレットサービスがインボイスを作成しませんでした';

  @override
  String get settingsLnErrSave => '保存できませんでした。\nもう一度試してください。';

  @override
  String get settingsLnErrUnreachable => 'ウォレットサービスに接続できませんでした';

  @override
  String get settingsLnHelper => 'ウォレットアプリの「名前@ドメイン」形式のアドレスです。\n設定すると、チャットでアプリがインボイスを取得できます。';

  @override
  String get settingsLnNone => '未設定';

  @override
  String get settingsLnRemove => '削除';

  @override
  String get settingsLnRemoved => 'ライトニングアドレスを削除しました';

  @override
  String get settingsLnSave => '保存';

  @override
  String get settingsLnSaved => 'ライトニングアドレスを保存しました';

  @override
  String get settingsLnTitle => 'ライトニングアドレス';

  @override
  String get settingsLockChange => 'ロック方法を変更';

  @override
  String get settingsLockChanged => 'ロック方法を変更しました';

  @override
  String get settingsLockMethod => 'ロック方法';

  @override
  String get settingsLockNone => 'ロックなし（開発用）';

  @override
  String get settingsLockNoneBadge => '未暗号化';

  @override
  String get settingsLockNow => '今すぐロック';

  @override
  String get settingsLockPasskey => '顔認証・指紋認証';

  @override
  String get settingsLockPin => 'PIN';

  @override
  String get settingsLockSave => 'この方法に変更';

  @override
  String get settingsLockUnknown => '不明';

  @override
  String get settingsNpub => '自分の公開鍵（npub）';

  @override
  String get settingsRelayAdd => '追加';

  @override
  String get settingsRelayAddAnyway => 'それでも追加';

  @override
  String get settingsRelayAddHelp => '標準のリレーは実際のテストに合格したものです。\nほかのリレーを追加すると、アプリがまず制限を確認します。';

  @override
  String get settingsRelayAddLabel => 'ほかのリレーを追加';

  @override
  String get settingsRelayApply => '保存して再起動';

  @override
  String get settingsRelayApplyBody => 'アプリが再起動します。新しい設定は、自分の連絡用の情報と、これから作るチャットに使われます。\nすでにあるチャットは、作ったときのリレーを使い続けます。';

  @override
  String get settingsRelayApplyNote => '変更した設定は、保存して再起動すると反映されます';

  @override
  String get settingsRelayApplyTitle => 'リレーの一覧を変更しますか？';

  @override
  String get settingsRelayCheck => '確認';

  @override
  String get settingsRelayCheckLimit => 'この確認では、リレーが公開している情報だけを見ます。\n実際にメッセージを受け付けるかどうかは、使ってみないとわかりません。';

  @override
  String get settingsRelayCheckOk => '既知の問題はありません';

  @override
  String get settingsRelayCount => '接続中のリレー';

  @override
  String get settingsRelayDefaults => '標準のリレーに戻す';

  @override
  String get settingsRelayDefaultsBody =>
      'アプリが再起動します。自分で選んだリレーの一覧は削除され、自分の連絡用の情報と、これから作るチャットには標準のリレーが使われます。\nすでにあるチャットは、作ったときのリレーを使い続けます。';

  @override
  String get settingsRelayDefaultsConfirm => '戻して再起動';

  @override
  String get settingsRelayDefaultsTitle => '標準のリレーに戻しますか？';

  @override
  String get settingsRelayErrDup => 'すでに一覧にあるリレーです';

  @override
  String get settingsRelayErrHost => '公開されているリレーのアドレスだけ使えます。\nIPアドレス、localhost、内部ネットワークのアドレスは使えません。';

  @override
  String settingsRelayErrMax(int n) {
    return 'リレーは最大$nか所まで使えます';
  }

  @override
  String settingsRelayErrMin(int n) {
    return 'リレーは最低$nか所必要です';
  }

  @override
  String get settingsRelayErrSave => '一覧を保存できませんでした。\nブラウザの保存容量を確認してください。';

  @override
  String get settingsRelayErrUrl => 'wss://で始まるリレーのアドレスを入力してください';

  @override
  String get settingsRelayFallbackNow => '選んだリレーが応答しないため、いまは標準のリレーを使っています';

  @override
  String settingsRelayMinNote(int n) {
    return 'リレーは最低$nか所必要です。\n1か所が止まっても動くようにするためです。';
  }

  @override
  String get settingsRelayName => '名前';

  @override
  String get settingsRelayNew => '追加予定';

  @override
  String get settingsRelayNoDefault =>
      '標準のリレーがないと、標準のリレーを使うつながりへの招待やメッセージが遅れたり、届かなかったりすることがあります。\n標準のリレーを1つ以上残しておくことをおすすめします。';

  @override
  String get settingsRelayOff => '切断';

  @override
  String get settingsRelayOn => '接続済み';

  @override
  String settingsRelayRemove(String host) {
    return '$hostを外す';
  }

  @override
  String get settingsRelayRow => 'リレー';

  @override
  String get settingsRelaySize => 'メッセージサイズの上限';

  @override
  String get settingsRelaySoftware => 'ソフトウェア';

  @override
  String get settingsRelayStatusConnected => '接続済み';

  @override
  String get settingsRelayStatusConnecting => '接続中';

  @override
  String get settingsRelayStatusOffline => 'オフライン';

  @override
  String get settingsRelayStrict => '自動で切り替えない';

  @override
  String get settingsRelayStrictHelp => '選んだリレーがすべて応答しなくても標準のリレーに切り替えず、接続画面で待ちます。';

  @override
  String get settingsRelaySubs => '購読の上限';

  @override
  String get settingsRelayUnknown => '不明';

  @override
  String get settingsRelayWarnAuthRequired => '認証が必要なリレーです。\nいまのアプリは、このようなリレーでは招待を受け取れません。';

  @override
  String get settingsRelayWarnFewSubscriptions => '購読の上限が低いです。\nつながりが増えると、一部のチャットで何の表示もなくメッセージを受け取れなくなることがあります。';

  @override
  String get settingsRelayWarnNoInfo => 'リレーの情報を取得できませんでした。\n停止しているか、情報を公開していないリレーかもしれません。';

  @override
  String get settingsRelayWarnPaymentRequired => '有料のリレーです。\nメッセージごとに使い捨ての鍵を使う仕組みのため、メッセージが拒否されます。';

  @override
  String get settingsRelayWarnRestrictedWrites => '許可された人だけが書き込めるリレーです。\n使い捨ての鍵で送ったメッセージが拒否されることがあります。';

  @override
  String get settingsRelayWarnSmallMessages => 'メッセージサイズの上限が小さいです。\n参加者の多いルームへの招待が拒否されることがあります。';

  @override
  String get settingsRelaysEmpty => 'リレーの情報はまだありません';

  @override
  String get settingsRelockHelp => 'アプリを離れて設定した時間が経つと、再びロックされます。\nロックを解除すると、直前の操作に戻れます。';

  @override
  String settingsRelockMin(int n) {
    return '$n分';
  }

  @override
  String get settingsRelockSaveFailed => '自動ロックの時間を保存できませんでした';

  @override
  String get settingsRelockTitle => '自動ロック';

  @override
  String get settingsReset => 'この端末のイルチョンのデータを削除';

  @override
  String get settingsResetBody =>
      'この端末のイルチョンから鍵、つながり、チャット、出した条件を削除します。\n12個の単語を用意してください。鍵とバックアップ済みのつながりは復元できますが、チャットと出した条件は復元できません。';

  @override
  String get settingsResetConfirm => 'アプリデータを削除';

  @override
  String get settingsResetFailed => 'アプリデータを削除できませんでした';

  @override
  String get settingsResetFailedTabs => 'アプリデータの削除が完了しませんでした。\nほかのタブを閉じて、もう一度お試しください。';

  @override
  String get settingsResetHelp => 'この端末のイルチョンから鍵、つながり、チャット、出した条件を削除します。';

  @override
  String get settingsResetTitle => 'この端末のイルチョンのデータを削除しますか？';

  @override
  String get settingsRevealKey => '公開鍵を表示';

  @override
  String get settingsSecAbout => 'アプリ情報';

  @override
  String get settingsSecAdvanced => '詳細設定';

  @override
  String get settingsSecDanger => 'アプリデータの削除';

  @override
  String get settingsSecDisplay => '表示';

  @override
  String get settingsSecGeneral => '一般';

  @override
  String get settingsSecKey => '自分の鍵';

  @override
  String get settingsSecProtect => '鍵の保護';

  @override
  String get settingsSecReceive => '受け取り';

  @override
  String get settingsSecSupport => 'お問い合わせ';

  @override
  String get settingsSecretWords => '12個の単語を表示';

  @override
  String get settingsSee1 => 'リレーに見えるのは暗号文だけです。\n誰が何をいくらで取引したいのかはわかりません。';

  @override
  String get settingsSee2 => '選んだつながりだけが自分の条件を見られます。\n外した相手や削除した相手には、その後の条件を送りません。';

  @override
  String get settingsSee3 => '方向が反対で通貨が同じつながりだけが、金額とプレミアムを見られます';

  @override
  String get settingsSeeTitle => '誰に何が見えるか';

  @override
  String get settingsSupportBody =>
      '問題が起きた場合は、ログをコピーして共有してください。\nアプリが自動送信することはありません。ログにはアプリや接続の状態などの技術情報だけが入り、取引やつながりの情報は含まれません。';

  @override
  String get settingsSupportCopy => 'サポート用の記録をコピー';

  @override
  String settingsSupportVersion(String v) {
    return 'バージョン $v';
  }

  @override
  String get settingsTheme => 'テーマ';

  @override
  String get settingsThemeDark => 'ダーク';

  @override
  String get settingsThemeLight => 'ライト';

  @override
  String get settingsThemeTitle => 'テーマ';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsWordsPinWait => 'PINを何度も間違えました。\nしばらくしてからもう一度入力してください。';

  @override
  String get settingsWordsSheetTitle => '自分の12個の単語';

  @override
  String get settingsWordsSheetWarn => 'この12個の単語を見た人は誰でも、あなたになりすますことができます。\n写真を撮ったり、メッセンジャーに貼り付けたりしないでください。';

  @override
  String get setupLeaveDiscardRestoreBody => '最初に戻ると、復元に必要な情報をもう一度入力する必要があります。';

  @override
  String get setupLeaveDiscardTitle => '戻ると入力内容が消えます';

  @override
  String get setupLeaveDiscardWordsBody => '最初に戻ると、先ほど確認した12個の単語はこの設定では使えなくなります。';

  @override
  String get setupRestoreContinue => 'このまま進む';

  @override
  String get setupRestoreContinueUnchecked => '確認せずに進む';

  @override
  String get setupRestoreDamagedBody => 'リレーに保存されたバックアップが破損しています。もう一度お試しください。';

  @override
  String get setupRestoreDamagedTitle => 'バックアップを読み込めませんでした';

  @override
  String get setupRestoreFoundBody => 'PINを設定すると、バックアップ済みのつながりが戻ります。\n復元した相手への条件の共有はオフで始まります。';

  @override
  String get setupRestoreFoundTitle => 'バックアップが見つかりました';

  @override
  String get setupRestoreFromFile => 'バックアップファイルから復元';

  @override
  String get setupRestoreNetworkBody => 'バックアップを確認できませんでした。インターネット接続を確認して、もう一度お試しください。\n確認せずに続けると、つながりは復元されません。';

  @override
  String get setupRestoreNetworkTitle => 'バックアップを確認できませんでした';

  @override
  String get setupRestoreNewerBody => 'アプリを更新してから、もう一度復元してください。';

  @override
  String get setupRestoreNewerTitle => 'バックアップが新しいバージョンです';

  @override
  String get setupRestoreNothingBody =>
      'この12個の単語に対応するバックアップが見つかりませんでした。\n続けると同じ鍵で始められます。直接会ったときに「つながりを追加」を開き、お互いのQRコードをもう一度読み取ってください。';

  @override
  String get setupRestoreNothingTitle => 'バックアップが見つかりません';

  @override
  String get setupRestoreRetry => 'もう一度確認';

  @override
  String get setupRestoreSearching => 'バックアップを探しています';

  @override
  String get setupRestoreSearchingBody => 'この12語で作ったバックアップがあるか、リレーサーバーで確認しています。\n画面を閉じずにお待ちください。';

  @override
  String get setupWalletSeparateNote => 'イルチョンで安全にチャットするための鍵を作ります。ビットコインの送金や保管には別のウォレットアプリが必要です。';

  @override
  String get shellBanner => 'ベータ版・取引は自己責任で';

  @override
  String get shellBootErrorBody => '起動できませんでした。\nもう一度お試しください。';

  @override
  String get shellBootErrorTab => 'すでに別のタブで開かれています。\nそのタブを閉じて、もう一度お試しください。';

  @override
  String get shellBootErrorTitle => '起動できませんでした';

  @override
  String get shellBootLine => '開いています';

  @override
  String get shellBootSlow => '少し時間がかかっています';

  @override
  String get shellBootTitle => 'ilchon';

  @override
  String get shellConnBody => '接続されると自動で続きます';

  @override
  String get shellConnRelaySettings => 'リレーの設定';

  @override
  String get shellConnStrict => '自分で選んだリレーだけを使う設定になっています';

  @override
  String get shellConnTitle => 'インターネット接続を確認してください';

  @override
  String get shellCrashBody => '画面を表示できませんでした。\n再読み込みしてください。';

  @override
  String get shellCrashReload => '再読み込み';

  @override
  String get shellCrashTitle => '問題が発生しました';

  @override
  String get shellInstallAndroidTitle => 'アプリとしてインストールして始めましょう';

  @override
  String get shellIntro1 => '直接会ってお互いのQRを読み取った相手（つながり）とだけ取引します';

  @override
  String get shellIntro2 => '登録した条件は選んだつながりにだけ届きます';

  @override
  String get shellIntro3 => 'ilchon専用のサーバーも、アカウントもありません。\nメッセージは暗号化され、リレー（中継サーバー）を通ってやり取りされます。';

  @override
  String get shellIntroDismiss => '案内を閉じる';

  @override
  String get shellIntroTitle => 'つながり同士だけで取引します';

  @override
  String get shellOfflineBanner => 'オフラインです。接続が戻ったら、送信できなかったメッセージをもう一度送ってください。';

  @override
  String get shellReload => '再読み込み';

  @override
  String get shellReplacedBody => 'この端末で使い続けるには、イルチョンのデータを削除し、12個の単語で復元してください。\n自分で復元していない場合は、12個の単語が漏れた可能性があります。';

  @override
  String get shellReplacedRestore => '12個の単語で再復元';

  @override
  String get shellReplacedTitle => '別の端末で復元されたため、この端末はもう使えません';

  @override
  String get shellResetFailedAgain => 'アプリデータの削除が完了しませんでした。\nほかのタブをすべて閉じたか確認してください。';

  @override
  String get shellResetFailedBody => 'この端末にイルチョンのデータが一部残っています。\nほかのタブを閉じて、もう一度削除してください。';

  @override
  String get shellResetFailedTitle => 'アプリデータの削除が完了しませんでした';

  @override
  String get shellResetRetry => '削除を再試行';

  @override
  String get shellRetry => 'もう一度試す';

  @override
  String get shellSplashLoading => '読み込んでいます';

  @override
  String get shellSplashSlow => '時間がかかっています。\nタップして再読み込みしてください。';

  @override
  String get shellStorageDamagedBody => 'この端末に保存されたイルチョンのデータが破損しています。\nアプリデータを削除し、12個の単語で復元してください。';

  @override
  String get shellStorageDamagedTitle => '保存データを読み込めません';

  @override
  String get shellStorageQuotaBody => 'スマートフォンの空き容量を増やしてから、アプリを開き直してください。';

  @override
  String get shellStorageQuotaTitle => 'ストレージの空き容量が足りません';

  @override
  String get shellStorageReset => 'アプリデータを削除';

  @override
  String get shellStorageResetFailed => 'アプリデータを削除できませんでした。\nもう一度お試しください。';

  @override
  String get shellStorageUnavailableBody => 'アプリを開き直してください。\n続く場合は、SafariかChromeで開いてください。';

  @override
  String get shellStorageUnavailableTitle => 'ストレージを読み込めませんでした';

  @override
  String get shellStoreNewerBody => 'このアプリより新しいバージョンで保存されたデータのため、今は開けません。\n再読み込みして最新バージョンで開いてください。';

  @override
  String get shellStoreNewerTitle => 'この端末の保存データはより新しいバージョンのものです';

  @override
  String get shellTabBoard => '取引条件の一覧';

  @override
  String get shellTabContacts => 'つながり';

  @override
  String get shellTabSettings => '設定';

  @override
  String get uiBack => '戻る';

  @override
  String get uiCancel => 'キャンセル';

  @override
  String get uiClose => '閉じる';

  @override
  String get uiConfirm => '確認';

  @override
  String get uiCopyLogCopied => 'コピーしました';

  @override
  String get uiCopyLogCopy => 'ログをコピー';

  @override
  String get uiCopyLogFailed => 'コピーできませんでした';

  @override
  String get uiLoading => '読み込み中';

  @override
  String get uiQrCode => 'QRコード';
}
