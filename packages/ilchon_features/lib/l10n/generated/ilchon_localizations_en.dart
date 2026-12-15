// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'ilchon_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class IlchonLocalizationsEn extends IlchonLocalizations {
  IlchonLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get audienceExcludedCurrentNote => 'Not sent on current offer.\nFuture offers share by default.';

  @override
  String get audienceFailed => 'Couldn\'t change it.\nTry again in a moment.';

  @override
  String get audienceImmediateNote => 'Changes apply immediately to your current offer and the next one.';

  @override
  String get audienceIntro => 'Only contacts you turn on get news of your offer';

  @override
  String get audienceRestoredNote => 'Restored from backup, so it starts off.\nTurn it on to send your offer.';

  @override
  String get audienceTitle => 'Who gets my offer';

  @override
  String get boardActionBuy => 'Buy';

  @override
  String get boardActionSell => 'Sell';

  @override
  String get boardAddJPY0 => '+10K';

  @override
  String get boardAddJPY1 => '+50K';

  @override
  String get boardAddJPY2 => '+100K';

  @override
  String get boardAddJPY3 => '+500K';

  @override
  String get boardAddKRW0 => '+10K';

  @override
  String get boardAddKRW1 => '+50K';

  @override
  String get boardAddKRW2 => '+100K';

  @override
  String get boardAddKRW3 => '+1M';

  @override
  String get boardAddSats0 => '+10k sats';

  @override
  String get boardAddSats1 => '+50k sats';

  @override
  String get boardAddSats2 => '+100k sats';

  @override
  String get boardAddSats3 => '+1M sats';

  @override
  String get boardAddUSD0 => '+10';

  @override
  String get boardAddUSD1 => '+50';

  @override
  String get boardAddUSD2 => '+100';

  @override
  String get boardAddUSD3 => '+500';

  @override
  String get boardAmountHelper => 'How much bitcoin you want to trade, in fiat';

  @override
  String get boardAmountHelperSats => 'Enter the bitcoin amount in satoshis (sats)';

  @override
  String get boardAmountLabel => 'Amount';

  @override
  String get boardAudience => 'Who sees it';

  @override
  String get boardBuyerHint =>
      'Tap a matching seller to open a room.\nThen send a Lightning invoice to receive bitcoin.';

  @override
  String get boardBuyerHintAny =>
      'Tap a matching seller to open a room.\nThen send where to receive bitcoin (a Lightning invoice or an on-chain address).';

  @override
  String get boardBuyerHintOnchain =>
      'Tap a matching seller to open a room.\nThen send an on-chain address to receive bitcoin.';

  @override
  String get boardChangeWarn =>
      'Changing the side, currency or method sends the updated offer to your selected contacts.';

  @override
  String get boardCheckingBody => 'Matching contacts will appear here as we find them';

  @override
  String get boardCheckingTitle => 'Checking your contacts';

  @override
  String get boardChooseViewers => 'Choose contacts to receive your offer';

  @override
  String get boardColBuy => 'Buy';

  @override
  String get boardColSell => 'Sell';

  @override
  String get boardConnect => 'Add contact';

  @override
  String get boardConnectFirst => 'Add contact';

  @override
  String get boardCurJPY => 'JPY';

  @override
  String get boardCurKRW => 'KRW';

  @override
  String get boardCurSats => 'sats';

  @override
  String get boardCurUSD => 'USD';

  @override
  String get boardCurrencyLabel => 'Currency';

  @override
  String get boardEdit => 'Edit';

  @override
  String get boardEmptyBody => 'Sent encrypted only to the contacts you choose.\nYou can leave anyone out.';

  @override
  String get boardEmptyNoContacts =>
      'Meet in person and scan each other\'s QR codes to add a contact.\nWhen you post an offer, it goes to the contacts you choose.';

  @override
  String get boardEmptyTitle => 'Nothing shows until you post';

  @override
  String get boardErrAmount => 'Enter an amount above 0';

  @override
  String get boardErrFee => 'Keep the premium between −50% and +50%';

  @override
  String get boardErrRange =>
      'The amount or the premium is out of range.\nLower the amount and keep the premium between −50% and +50%.';

  @override
  String boardExpiresDays(int days) {
    return 'Expires in ${days}d';
  }

  @override
  String boardExpiresHours(int hours) {
    return 'Expires in ${hours}h';
  }

  @override
  String get boardExpiresSoon => 'Expiring soon';

  @override
  String get boardFeeHelper => 'Plus is above the market price, minus is below';

  @override
  String get boardFeeLabel => 'Premium (% over market)';

  @override
  String get boardFlipSign => 'Flip sign';

  @override
  String get boardFootnote => 'Your offer goes only to contacts you choose; non-contacts never see it';

  @override
  String get boardMarket => 'Market';

  @override
  String get boardMatchesKept => 'Changing only the amount or premium updates your offer for your selected contacts';

  @override
  String get boardMethodHint => 'Keep at least one';

  @override
  String get boardMethodLabel => 'Method';

  @override
  String get boardMine => 'My offer';

  @override
  String get boardMyEmpty => 'You have no offer posted';

  @override
  String get boardNoContacts => 'You have no contacts yet.\nYou can send offers to contacts you add in person.';

  @override
  String get boardNoContactsTitle => 'No contacts yet';

  @override
  String get boardOfferEditNotice => 'The updated offer is sent to the contacts you chose.';

  @override
  String boardOfferMeta(String side, String currency) {
    return '$side · $currency';
  }

  @override
  String boardOfferMetaMethod(String side, String currency, String method) {
    return '$side · $currency · $method';
  }

  @override
  String get boardOnlyLightning => 'Lightning only';

  @override
  String get boardOnlyOnchain => 'On-chain only';

  @override
  String get boardOpenRoomHint => 'Tap to open the chat';

  @override
  String boardOpeningBuy(String amount) {
    return 'Hi, I want to buy $amount worth. Does that work for you?';
  }

  @override
  String boardOpeningSell(String amount) {
    return 'Hi, I want to sell $amount worth. Does that work for you?';
  }

  @override
  String get boardOptJPY => 'JPY ¥';

  @override
  String get boardOptKRW => 'KRW ₩';

  @override
  String get boardOptLightning => 'Lightning';

  @override
  String get boardOptOnchain => 'On-chain';

  @override
  String get boardOptSats => 'Satoshis (sats)';

  @override
  String get boardOptUSD => 'USD \$';

  @override
  String get boardPost => 'Post an offer';

  @override
  String get boardPostFailed => 'Couldn\'t post.\nTry again in a moment.';

  @override
  String get boardPosted => 'Offer posted';

  @override
  String boardPostedDaysAgo(int days) {
    return 'Posted ${days}d ago';
  }

  @override
  String boardPostedHoursAgo(int hours) {
    return 'Posted ${hours}h ago';
  }

  @override
  String get boardPostedJustNow => 'Posted just now';

  @override
  String boardPreviewBuy(String amount, String fee) {
    return 'Buying $amount worth of bitcoin at the market price $fee';
  }

  @override
  String boardPreviewBuyFlat(String amount) {
    return 'Buying $amount worth of bitcoin at the market price';
  }

  @override
  String get boardPreviewEmpty => 'Enter an amount to see a preview';

  @override
  String boardPreviewSats(String sats) {
    return 'About $sats sats at the current rate';
  }

  @override
  String boardPreviewSell(String amount, String fee) {
    return 'Selling $amount worth of bitcoin at the market price $fee';
  }

  @override
  String boardPreviewSellFlat(String amount) {
    return 'Selling $amount worth of bitcoin at the market price';
  }

  @override
  String boardProgress(int asked, int answered) {
    return 'Checked $answered of $asked contacts';
  }

  @override
  String boardProgressAll(int asked) {
    return 'Checked all $asked contacts';
  }

  @override
  String get boardProgressAllOne => 'Checked your only contact';

  @override
  String boardProgressOne(int asked, int answered) {
    return 'Checked $answered of $asked contact';
  }

  @override
  String get boardProgressStarting => 'Quietly asking your contacts';

  @override
  String boardRateLabel(String amount) {
    return 'Reference · 1 BTC ≈ $amount';
  }

  @override
  String get boardRateRetry => 'Retry rate';

  @override
  String boardRates(String list) {
    return '1 BTC ≈ $list';
  }

  @override
  String get boardRatesUnavailable => 'Rates are unavailable, so estimated sats are hidden';

  @override
  String get boardReceivedTitle => 'Offers from your contacts';

  @override
  String boardRefKrw(String amount) {
    return 'About $amount at current rate';
  }

  @override
  String get boardRefLoading => 'Fetching live rate...';

  @override
  String boardRefSats(String sats) {
    return 'About $sats sats at current rate';
  }

  @override
  String get boardRefStale => 'Based on an older rate. Check the latest rate before trading.';

  @override
  String get boardRefUnavailable => 'Live rate unavailable. Only your entered amount is shown.';

  @override
  String boardSats(String sats) {
    return '≈ $sats sats';
  }

  @override
  String boardSatsUnit(String sats) {
    return '$sats sats';
  }

  @override
  String get boardSellerHint =>
      'Tap a matching buyer to open a room.\nAfter confirming fiat payment, send bitcoin to their invoice.';

  @override
  String get boardSellerHintAny =>
      'Tap a matching buyer to open a room.\nAfter confirming fiat payment, send bitcoin to where they asked.';

  @override
  String get boardSellerHintOnchain =>
      'Tap a matching buyer to open a room.\nAfter confirming fiat payment, send bitcoin to their address.';

  @override
  String boardSendSending(int count) {
    return 'Sending to $count contacts';
  }

  @override
  String get boardSendSent => 'Sent to everyone you chose';

  @override
  String get boardSheetEdit => 'Edit your offer';

  @override
  String get boardSheetNew => 'Post an offer';

  @override
  String get boardSheetPrivacy => 'Your offer is sent encrypted only to the contacts you choose';

  @override
  String get boardSheetWallet => 'You need a bitcoin wallet to send or receive the bitcoin';

  @override
  String boardSideBuy(String currency) {
    return 'Pay $currency, receive bitcoin';
  }

  @override
  String get boardSideBuySats => 'Receive bitcoin and send fiat';

  @override
  String get boardSideLabel => 'Side';

  @override
  String boardSideSell(String currency) {
    return 'Send bitcoin, receive $currency';
  }

  @override
  String get boardSideSellSats => 'Send bitcoin and receive fiat';

  @override
  String get boardSortAmount => 'Closest amount';

  @override
  String get boardSortFee => 'Best premium';

  @override
  String get boardSortLabel => 'Sort';

  @override
  String boardStatusChecking(int answered, int asked) {
    return 'Posted · Sending to contacts $answered/$asked';
  }

  @override
  String boardStatusMatchOne(int count) {
    return 'Posted · $count match';
  }

  @override
  String boardStatusMatches(int count) {
    return 'Posted · $count matches';
  }

  @override
  String get boardStatusNoContacts => 'Posted · Add a contact to share';

  @override
  String get boardStatusNoMatch => 'Posted · No matches';

  @override
  String get boardSubmitEdit => 'Save changes';

  @override
  String get boardSubmitNew => 'Post offer';

  @override
  String get boardTitle => 'Offers';

  @override
  String get boardTradable => 'Tradable';

  @override
  String get boardUnitLabel => 'Unit';

  @override
  String get boardUpdated => 'Offer updated';

  @override
  String get boardViewersAdd => 'Add a contact to share your offer.';

  @override
  String get boardViewersChoose => 'Choose contacts to receive your offer';

  @override
  String boardViewersCount(int count) {
    return 'Contacts receiving your offer: $count';
  }

  @override
  String get boardWaitBody => 'Offers from your contacts will show up here';

  @override
  String get boardWaitTitle => 'No offers yet';

  @override
  String get boardWithdraw => 'Withdraw';

  @override
  String get boardWithdrawBody => 'Your offer also disappears from the offer lists of contacts who received it.';

  @override
  String get boardWithdrawFailed => 'Couldn\'t withdraw.\nTry again in a moment.';

  @override
  String get boardWithdrawTitle => 'Withdraw your offer?';

  @override
  String get boardWithdrawn => 'Offer withdrawn';

  @override
  String get boardZeroContactsBody =>
      'Meet in person and scan each other\'s QR codes to add a contact. Then you can exchange offers and trade.';

  @override
  String get boardZeroContactsTitle => 'No contacts added yet';

  @override
  String chatsDonePreview(String amount) {
    return 'Marked $amount done';
  }

  @override
  String get chatsEmptyBody => 'Start a chat from Offers or Contacts.';

  @override
  String get chatsEmptyPreview => 'No messages yet';

  @override
  String get chatsEmptyTitle => 'No chats yet';

  @override
  String get connectAlreadyBody => 'Show your QR code if your contact has not scanned it yet.';

  @override
  String get connectAlreadyTitle => 'Already a contact';

  @override
  String get connectCamBusy => 'Another app is using the camera.\nPaste the code below instead.';

  @override
  String get connectCamDenied => 'Camera permission is off.\nAllow it, or paste the code below.';

  @override
  String get connectCamDismissed => 'Allow the camera or paste their code below.';

  @override
  String get connectCamFailed => 'Couldn\'t use the camera.\nTry again, or paste the code below.';

  @override
  String get connectCamHttps => 'Paste their code or open this page over HTTPS.';

  @override
  String get connectCamNone => 'No camera found.\nPaste the code below instead.';

  @override
  String get connectCamUnavailable => 'The camera is unavailable. Paste their code below.';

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
  String get connectClose => 'Close';

  @override
  String get connectCopied => 'Code copied';

  @override
  String get connectCopy => 'Copy code';

  @override
  String get connectCopyFailed => 'Couldn\'t copy';

  @override
  String get connectDoneBody => 'You can now exchange offers and trade in the chat.';

  @override
  String get connectDoneTitle => 'Contact added';

  @override
  String get connectErrExpired => 'That code has expired.\nScan their new QR.';

  @override
  String get connectErrInvalid =>
      'This QR code cannot add a contact.\nScan the code on the other person\'s Add contact screen.';

  @override
  String get connectErrNetwork => 'Check your internet connection and try again.';

  @override
  String get connectErrPeerNewer => 'The other app is newer.\nRefresh this app and try again.';

  @override
  String get connectErrSelf => 'That\'s your own QR.\nScan the other person\'s.';

  @override
  String get connectErrTimeout => 'The request timed out.\nScan each other\'s new QR codes.';

  @override
  String get connectErrUnknown => 'Something went wrong.\nTry again.';

  @override
  String get connectFailedTitle => 'Could not add contact';

  @override
  String get connectGoMine => 'Show my QR';

  @override
  String get connectJumpPaste => 'Enter code manually';

  @override
  String get connectLead => 'Meet in person and scan each other\'s QR codes.';

  @override
  String get connectLinking => 'Adding contact';

  @override
  String get connectLinkingBody =>
      'Show your QR code if the other person has not scanned it yet.\nWait for the contact to be added.';

  @override
  String get connectMineHint => 'Show this screen to the other person';

  @override
  String get connectMyQrImageLabel => 'My QR code for adding contacts';

  @override
  String get connectNameHelper => 'Only you see this name.\nRestoring your contacts brings the name back too.';

  @override
  String get connectNameLabel => 'What do you call this person?';

  @override
  String get connectNamePlaceholder => 'e.g. Minsu from the meetup';

  @override
  String get connectNameSaveFailed =>
      'The contact was added, but the name could not be saved.\nEnter it again in the contact details.';

  @override
  String get connectNoCamera => 'If your camera doesn\'t work';

  @override
  String get connectPaste => 'Enter code manually';

  @override
  String get connectPasteEmpty => 'Nothing to paste';

  @override
  String get connectPasteHelper => 'Paste the code the other person copied.';

  @override
  String get connectPasteLabel => 'Other person\'s code';

  @override
  String get connectPastePlaceholder => 'ilchon:…';

  @override
  String get connectPasteSubmit => 'Add contact';

  @override
  String get connectPreparing => 'Getting ready';

  @override
  String get connectRetry => 'Try again';

  @override
  String connectRotatesIn(int s) {
    return 'New code in ${s}s';
  }

  @override
  String get connectSaveAndClose => 'Save and close';

  @override
  String get connectSaveFailed => 'Couldn\'t save the name';

  @override
  String get connectScanDone => 'Their QR code is confirmed.\nNow show your QR code.';

  @override
  String get connectScanHint => 'Fit the QR on their screen inside the frame';

  @override
  String get connectScanPlaceholder => 'On a phone the camera opens here.\nOn this screen, paste their code below.';

  @override
  String get connectScannedHint => 'They will be added to your contacts after they scan your QR code.';

  @override
  String get connectShareOfferHelp =>
      'Turn this on to send your current offer as soon as the contact is added. You can change who receives your offer later.';

  @override
  String get connectShareOfferTitle => 'Share my current offer too';

  @override
  String get connectSkip => 'Later';

  @override
  String get connectStep1 => 'They scan my QR';

  @override
  String get connectStep2 => 'I scan their QR';

  @override
  String get connectStepDone => 'Done';

  @override
  String get connectStepTodo => 'Not yet';

  @override
  String get connectStepWaiting => 'Waiting';

  @override
  String get connectTabMine => 'My QR';

  @override
  String get connectTabScan => 'Scan theirs';

  @override
  String get connectTitle => 'Add contact';

  @override
  String get connectViewLabel => 'View';

  @override
  String get connectWaitingPeer => 'Only their confirmation is left';

  @override
  String get connectWaitingPeerBody =>
      'You can close this screen. The other person will appear in your contacts after they confirm.\nIf they are not added, scan each other\'s new QR codes.';

  @override
  String get contactsActiveTradesTitle => 'Active chats';

  @override
  String get contactsAddName => 'Give this contact a name';

  @override
  String get contactsAudienceFailed => 'Could not change offer sharing';

  @override
  String get contactsBadgeReopening => 'Reconnecting';

  @override
  String get contactsBadgeRestored => 'Restored';

  @override
  String get contactsChannelLabel => 'Connection';

  @override
  String get contactsChannelOpen => 'Connected';

  @override
  String get contactsChannelReopening => 'Reopening the connection.\nMessages wait and go out shortly.';

  @override
  String get contactsConnect => 'Add contact';

  @override
  String contactsCount(int n) {
    return '$n';
  }

  @override
  String get contactsDelete => 'Delete contact';

  @override
  String get contactsDeleteAction => 'Delete contact';

  @override
  String get contactsDeleteBody =>
      'They will not be notified or receive future offers from you. Offers they already received may still appear for them.\nTo add them again, meet in person and scan each other\'s QR codes.';

  @override
  String get contactsDeleteConfirm => 'Delete';

  @override
  String get contactsDeleteFailed => 'Could not delete contact';

  @override
  String get contactsDeleteSuccess => 'Contact deleted';

  @override
  String get contactsDeleteTitle => 'Delete contact';

  @override
  String get contactsDeleted => 'Contact deleted';

  @override
  String get contactsEmptyBody => 'Meet in person and scan each other\'s QR codes to add a contact.';

  @override
  String get contactsEmptyTitle => 'No contacts yet';

  @override
  String get contactsIntro => 'See the contacts you added in person.';

  @override
  String contactsKeyLabel(String key) {
    return 'Key $key';
  }

  @override
  String get contactsNameHelper => 'Only you see this name.\nRestoring your contacts brings the name back too.';

  @override
  String get contactsNameLabel => 'Name';

  @override
  String get contactsNamePlaceholder => 'e.g. Minsu from the meetup';

  @override
  String get contactsNostrCheck => 'Check NIP-05';

  @override
  String get contactsNostrInput => 'Nostr public key';

  @override
  String get contactsNostrInvalid => 'Enter an npub, nprofile, or 64-character hexadecimal public key.';

  @override
  String get contactsNostrLink => 'Link';

  @override
  String get contactsNostrLoad => 'Load profile';

  @override
  String get contactsNostrNotConfirmed => 'Couldn\'t confirm this account on this domain';

  @override
  String get contactsNostrNotFound =>
      'Couldn\'t load the profile.\nCheck the public key and your connection, then try again.';

  @override
  String get contactsNostrPointsHere => 'This domain points to this account';

  @override
  String get contactsNostrPrivacy =>
      'Show a public Nostr profile on this device only. Your contact won\'t be notified, and no picture is loaded.\nThe three public relays you ask can see your IP and the key you looked up, and if you check NIP-05, that domain\'s server can see your IP too.';

  @override
  String get contactsNostrStorageFailed => 'Couldn\'t save on this device.\nCheck your browser storage.';

  @override
  String get contactsNostrTitle => 'Link a Nostr profile';

  @override
  String get contactsNostrUnlink => 'Unlink';

  @override
  String get contactsNostrUnnamed => 'Unnamed Nostr profile';

  @override
  String get contactsNostrWarning =>
      'Entering an npub does not confirm who owns that account.\nAsk the person you met in person.';

  @override
  String get contactsOpenRoom => 'Open chat';

  @override
  String get contactsReceivesCurrentExcluded => 'Off for current · On for next';

  @override
  String get contactsReceivesLabel => 'Receives my offers';

  @override
  String get contactsReceivesNo => 'No';

  @override
  String get contactsReceivesYes => 'Yes';

  @override
  String get contactsSave => 'Save name';

  @override
  String get contactsSaveFailed => 'Couldn\'t save the name';

  @override
  String get contactsSaved => 'Name saved';

  @override
  String get contactsSearchEmpty => 'No contact found';

  @override
  String get contactsSearchLabel => 'Search by name';

  @override
  String get contactsSheetTitle => 'Manage contact';

  @override
  String contactsSince(String date) {
    return 'Added on $date';
  }

  @override
  String get contactsTitle => 'Contacts';

  @override
  String get contactsUnnamed => 'No name';

  @override
  String get contactsUnreadBadge => 'New message';

  @override
  String get homeActionConnect => 'Add contact';

  @override
  String get homeActionSettings => 'App Settings';

  @override
  String get homeTabChats => 'Chats';

  @override
  String get homeTabContacts => 'Contacts';

  @override
  String get homeTabOffers => 'Offers';

  @override
  String get installAndroidBody => 'Install to your home screen to use it like an app';

  @override
  String get installAndroidButton => 'Install';

  @override
  String get installAndroidManual => 'Chrome ⋮ menu (top right) → [Install app] or [Add to Home screen]';

  @override
  String get installCopyLink => 'Copy link';

  @override
  String get installCopyUrlFallback => 'Could not copy the link. Copy the current URL from the address bar.';

  @override
  String get installGateBody => 'ilchon is made for phones.\nScan the QR with your phone\'s camera to open it.';

  @override
  String get installGateTitle => 'Please open this on your phone';

  @override
  String get installInappBody =>
      'This page is open in a browser inside another app.\nHere, some features may be blocked or your data may disappear.';

  @override
  String get installInappMenuHint => 'If the app\'s menu has [Open in another browser], you can use that instead';

  @override
  String get installInappStep1 => 'Copy the link with the button below';

  @override
  String get installInappStep2 => 'Open Safari or Chrome';

  @override
  String get installInappStep3 => 'Paste it into the address bar and go';

  @override
  String get installInappTitle => 'Please open this in Safari or Chrome';

  @override
  String get installIosContinue => 'Continue without installing';

  @override
  String get installIosStep1 => 'Tap the Share button in your browser';

  @override
  String get installIosStep2 => 'Tap [Add to Home Screen]';

  @override
  String get installIosStep3 => 'Open ilchon from the new icon on your Home Screen';

  @override
  String get installIosTitle => 'Install the app before you start';

  @override
  String get installIosWarn =>
      'Your browser and the installed app keep separate data, so a key made here will not be in the app.\nInstall before you create your key.';

  @override
  String get installLinkCopied => 'Link copied';

  @override
  String get installLinkCopyFailed => 'Could not copy the link. Copy the current URL from the address bar.';

  @override
  String get installManualStepsPrimary => 'Open your browser menu and choose Add to Home Screen to install.';

  @override
  String get lockAppName => 'ilchon';

  @override
  String get lockBack => 'Back';

  @override
  String get lockChooseBody => 'You unlock it each time you open the app';

  @override
  String get lockChooseNoneDev => 'No lock (development only)';

  @override
  String get lockChoosePasskey => 'Lock with face or fingerprint';

  @override
  String get lockChoosePasskeyHelp =>
      'Lock with this device\'s passkey.\nIf you remove the passkey, delete the Ilchon app data on this device and restore with your 12 words.';

  @override
  String get lockChoosePin => 'Lock with a 6-digit PIN';

  @override
  String get lockChoosePinHelp =>
      'Face and fingerprint unlock are unavailable on this device.\nIf you forget your PIN, delete the Ilchon app data on this device and restore with your 12 words.';

  @override
  String get lockChooseTitle => 'How should we lock your key?';

  @override
  String get lockCurrent => 'Current';

  @override
  String get lockCurrentPin => 'Current PIN';

  @override
  String get lockErrBusy => 'Working on it.\nPlease wait a moment.';

  @override
  String get lockErrCancelled => 'Cancelled.\nPlease try again.';

  @override
  String get lockErrCorrupt =>
      'The stored key is damaged.\nDelete the Ilchon app data on this device and restore with your 12 words.';

  @override
  String get lockErrGeneric => 'Something went wrong.\nPlease try again.';

  @override
  String get lockErrIdentityExists => 'Another tab already created a key.\nPlease reload.';

  @override
  String get lockErrMnemonic => 'The spelling or order of the words is not right.\nPlease check again.';

  @override
  String get lockErrNetwork => 'Check your internet connection';

  @override
  String get lockErrNotAllowed => 'Can\'t do that right now.\nPlease reload.';

  @override
  String get lockErrPasskeyConfirm => 'Passkey created.\nTap once more to confirm with your face or fingerprint.';

  @override
  String get lockErrPasskeyMismatch => 'This passkey can\'t unlock the key.\nTry the passkey you locked it with.';

  @override
  String get lockErrPinMismatch => 'The PINs don\'t match';

  @override
  String lockErrPinWait(String time) {
    return 'You can try again in $time';
  }

  @override
  String get lockErrPrf => 'This device doesn\'t support face or fingerprint unlock.\nPlease use a 6-digit PIN.';

  @override
  String get lockErrPrfUnlock =>
      'This device could not read the passkey.\nIf you cannot use it, delete the Ilchon app data on this device and restore with your 12 words.';

  @override
  String get lockErrReauth => 'That check expired.\nClose this and open it again.';

  @override
  String get lockErrResetFailed => 'Could not finish deleting the app data.\nClose other tabs and try again.';

  @override
  String get lockErrStorageDamaged => 'This phone\'s stored data can\'t be read';

  @override
  String get lockErrStorageUnavailable => 'Couldn\'t read storage.\nPlease reopen the app.';

  @override
  String get lockErrWeakPin => 'Use 6 digits that aren\'t all the same or in a row';

  @override
  String get lockErrWrongPin => 'Wrong PIN';

  @override
  String get lockLockAction => 'Lock and start';

  @override
  String get lockLockSave => 'Switch to this';

  @override
  String get lockLockScope =>
      'Your key, contacts, chats and account numbers on this phone can only be read after unlocking.';

  @override
  String get lockNext => 'Next';

  @override
  String get lockPasskeyMissingHint =>
      'If you removed your passkey, delete the Ilchon app data on this device and restore with your 12 words.';

  @override
  String get lockPathNew => 'Start fresh';

  @override
  String get lockPathNewHelp => 'Creates a new key and 12 words';

  @override
  String get lockPathRestore => 'Restore with 12 words';

  @override
  String get lockPathRestoreHelp => 'Restore your key and backed-up contacts.\nChats and offers are not restored.';

  @override
  String get lockPin => '6-digit PIN';

  @override
  String get lockPinConfirm => 'PIN again';

  @override
  String get lockReauthAction => 'Confirm';

  @override
  String get lockReauthPasskeyBody =>
      'To protect your key, we check once more.\nConfirm with your face or fingerprint.';

  @override
  String get lockReauthPinBody => 'Enter your PIN to continue';

  @override
  String get lockResetBody =>
      'This deletes your key, contacts, chats, and posted offers from Ilchon on this device.\nHave your 12 words ready. You can restore your key and backed-up contacts. Chats and posted offers cannot be restored.';

  @override
  String get lockResetConfirm => 'Delete app data';

  @override
  String get lockResetFailed => 'Could not delete app data';

  @override
  String get lockResetLink => 'Delete Ilchon app data on this device';

  @override
  String get lockResetTitle => 'Delete Ilchon app data on this device?';

  @override
  String get lockRestoreContinue => 'Continue anyway';

  @override
  String lockRestoreCount(int n) {
    return 'You have $n now.\nEnter all 12 words.';
  }

  @override
  String get lockRestoreField => '12 words';

  @override
  String get lockRestoreHelp => 'Enter them in order, separated by spaces';

  @override
  String get lockRestoreNotFound => 'No contact list was found for these 12 words.\nPlease check them again.';

  @override
  String lockRestoreNotInList(String list) {
    return 'Word $list is not in the word list';
  }

  @override
  String lockRestoreNotInListMany(String list) {
    return 'Words $list are not in the word list';
  }

  @override
  String get lockRestoreRetype => 'Enter again';

  @override
  String get lockRestoreTitle => 'Restore with 12 words';

  @override
  String lockRestoreUnknown(String list) {
    return 'Check word $list';
  }

  @override
  String lockRestoreUnknownMany(String list) {
    return 'Check words $list';
  }

  @override
  String get lockSetupIntro => 'Trade bitcoin only with people you met.\nFirst, create your key on this device.';

  @override
  String get lockStartNoLockDev => 'Start without a lock';

  @override
  String get lockUnlock => 'Unlock';

  @override
  String get lockUnlockPasskeyBody => 'Unlock with your face or fingerprint';

  @override
  String get lockUnlockPinBody => 'Enter your 6-digit PIN to unlock';

  @override
  String get lockUnlockTitle => 'Locked';

  @override
  String get lockWordsBody =>
      'With these 12 words you can restore your key and contacts if you lose this phone.\nAnyone who sees them can act as you, so write them on paper and keep them where only you know.';

  @override
  String get lockWordsCheckRequired => 'Check the box once you\'ve written them down';

  @override
  String get lockWordsCopied => 'Copied your 12 words';

  @override
  String get lockWordsCopy => 'Copy 12 words';

  @override
  String get lockWordsCopyFailed => 'Couldn\'t copy. Please write them down by hand.';

  @override
  String get lockWordsPhishing =>
      'Anyone or any link that asks for your 12 words is a scam.\nNever enter your 12 words outside the ilchon app.';

  @override
  String get lockWordsSaved => 'I wrote down the 12 words in order';

  @override
  String get lockWordsTitle => 'Write down your 12 words';

  @override
  String get pinForgotLink => 'Forgot your PIN?';

  @override
  String get pinKeypadClear => 'Clear';

  @override
  String get pinKeypadDelete => 'Delete';

  @override
  String get pinKeypadShuffle => 'Shuffle keypad';

  @override
  String get pinSetupSaving => 'Saving securely…';

  @override
  String get pinSetupStep1Title => 'Enter a 6-digit PIN';

  @override
  String get pinSetupStep2Title => 'Enter it once more';

  @override
  String pinStepProgress(int step) {
    return '$step / 2';
  }

  @override
  String get pinUnlockChecking => 'Checking…';

  @override
  String get pinUnlockPrompt => 'Enter your 6-digit PIN';

  @override
  String get roomActivePlaceJump => 'Show in chat';

  @override
  String get roomActivePlacePinned => 'Where to send for the current trade';

  @override
  String get roomAddressShared => 'Address message sent.\nCheck your wallet for the bitcoin.';

  @override
  String get roomAddressWait =>
      'Ask for their receiving address.\nWhen it arrives, check the address and amount on the card and send from your wallet.';

  @override
  String get roomAddressWaitDeposit => 'Even with an address here, do not send until the deposit is confirmed';

  @override
  String get roomAgreeAgain => 'Confirm the amount and price again instead of relying on old terms';

  @override
  String get roomAgreeStep => 'Agree on an amount and price';

  @override
  String get roomAllDone => 'No amount remains, so your offer was withdrawn.\nYou can still chat.';

  @override
  String get roomAskAccount => 'Ask the seller for their bank account in chat';

  @override
  String get roomBuy => 'Buying';

  @override
  String get roomBuyDone => 'Once bitcoin arrives, tap [Mark done]';

  @override
  String get roomBuyDoneOnchain =>
      'Mark done once your wallet shows it.\nOn-chain can take more than 10 minutes to confirm.';

  @override
  String get roomBuyInvoice => 'Share where to receive bitcoin';

  @override
  String get roomBuyInvoiceWallet => 'You need a wallet to receive the bitcoin';

  @override
  String roomBuyRole(String currency) {
    return 'I pay $currency · I receive sats';
  }

  @override
  String roomBuyTransfer(String currency) {
    return 'Transfer $currency to the seller\'s bank account';
  }

  @override
  String get roomChipAskAccount => 'Ask for account';

  @override
  String get roomChipAskInvoice => 'Ask where to send';

  @override
  String get roomChipSendAccount => 'Send my account';

  @override
  String get roomCopied => 'Copied';

  @override
  String get roomCopy => 'Copy';

  @override
  String get roomCopyAddress => 'Copy address';

  @override
  String get roomCopyAddressOnly => 'Copy address only';

  @override
  String get roomCopyFailed => 'Could not copy';

  @override
  String get roomCopyLink => 'Copy link';

  @override
  String get roomDoneAmountLabel => 'Amount traded';

  @override
  String roomDoneApply(String amount) {
    return 'Mark $amount done too';
  }

  @override
  String roomDoneAsk(String amount) {
    return 'Once $amount is marked as done, it cannot be undone.\nDo you really want to mark it?';
  }

  @override
  String get roomDoneCheckBuyer => 'Double-check your bank transfer and the bitcoin you received in your wallet.';

  @override
  String get roomDoneCheckSeller =>
      'Check the amount deposited, the sender\'s name, and whether your bitcoin payment went through.';

  @override
  String get roomDoneCompleted => 'You both marked it done.\nThe trade is finished.';

  @override
  String get roomDoneConfirm => 'Mark done';

  @override
  String get roomDoneConfirmShort => 'Mark done';

  @override
  String get roomDoneConsequence => 'Reduces my open amount';

  @override
  String get roomDoneDeductMine => 'Confirming deducts this amount from what remains on your offer.';

  @override
  String get roomDoneErrPositive => 'Enter an amount above zero';

  @override
  String roomDoneErrTooMuch(String amount) {
    return 'It cannot exceed your open amount of $amount';
  }

  @override
  String get roomDoneFailed => 'Could not mark it done.\nTry again.';

  @override
  String roomDoneHelper(String amount) {
    return 'For a partial trade, enter only the amount traded.\nIt is deducted from your open amount of $amount; at zero, your offer is withdrawn.';
  }

  @override
  String roomDoneMismatchStatus(String mine, String peer) {
    return 'The amounts differ (yours: $mine / theirs: $peer). Agree on the amount in the chat.';
  }

  @override
  String get roomDoneMyConfirmedLabel => 'Amount I am confirming';

  @override
  String get roomDoneNotice1 =>
      'This app does not transfer money.\nUse a bank transfer for fiat and your own wallet for bitcoin.';

  @override
  String get roomDoneNotice1Onchain =>
      'This app does not transfer money.\nUse a bank transfer for fiat and your own wallet for bitcoin.';

  @override
  String roomDoneNotice2(String name) {
    return 'Check that the sender\'s name on the bank transfer matches $name\'s real name.';
  }

  @override
  String get roomDoneOk => 'Marked as done';

  @override
  String roomDonePeerMarkedLabel(String amount) {
    return 'Amount marked by the other person: $amount';
  }

  @override
  String get roomDoneSellerFirst =>
      'Tap this after sending the bitcoin.\nThe current invoice or address then turns inactive.';

  @override
  String get roomDoneTitle => 'Mark trade as done';

  @override
  String get roomDoneWaiting => 'You marked it done.\nThe trade finishes when they mark it too.';

  @override
  String roomDoneWaitingStatus(String amount) {
    return 'You marked $amount as done. Waiting for the other person to confirm.';
  }

  @override
  String get roomDraftHint => 'This opening message is a draft. Send it as is or edit it first.';

  @override
  String get roomEmptyBody => 'Start the conversation.\nAgree on the trade amount and payment method.';

  @override
  String get roomEmptyEither =>
      'Start the conversation.\nYou can exchange a Lightning invoice or an on-chain address, depending on the offer.';

  @override
  String get roomEmptyOnchain => 'Start the conversation.\nYou can share your on-chain address or receive theirs.';

  @override
  String get roomEmptyTitle => 'No messages yet';

  @override
  String roomFee(String fee) {
    return 'premium $fee';
  }

  @override
  String get roomInputPlaceholder => 'Message';

  @override
  String get roomInvAnyAmount => 'No amount';

  @override
  String get roomInvConfirmDeposit => 'Confirm the deposit before opening the wallet.';

  @override
  String get roomInvExpired => 'Expired';

  @override
  String roomInvExpiresAt(String time) {
    return 'Expires at $time';
  }

  @override
  String roomInvFiat(String amount) {
    return 'About $amount at my price';
  }

  @override
  String get roomInvHideQr => 'Hide QR';

  @override
  String get roomInvInactive => 'Not where to send for the current trade.\nDo not send bitcoin to it.';

  @override
  String get roomInvIssueDifferentAmount => 'This differs from the trade amount.';

  @override
  String get roomInvIssueExpired => 'This invoice has expired.\nDo not pay it; ask for a new one.';

  @override
  String roomInvIssueNetwork(String network) {
    return 'Not a Bitcoin mainnet invoice ($network).\nDo not pay it.';
  }

  @override
  String get roomInvIssueNoAmount => 'This invoice has no amount.\nEnter the agreed amount in your wallet yourself.';

  @override
  String get roomInvIssueNoAmountOnchain =>
      'This address has no amount.\nEnter the agreed amount in your wallet yourself.';

  @override
  String get roomInvIssueOver => 'This asks for more than the trade amount.\nCheck the amount before paying.';

  @override
  String get roomInvIssueOverOnchain =>
      'This address asks for more than the trade amount.\nCheck the amount before sending.';

  @override
  String get roomInvIssueSoon => 'Expires soon.\nIf it runs out, ask for a new one.';

  @override
  String get roomInvLabel => 'Lightning invoice';

  @override
  String roomInvLeftDays(int n) {
    return '$n d left';
  }

  @override
  String roomInvLeftHours(int n) {
    return '$n h left';
  }

  @override
  String roomInvLeftMinutes(int n) {
    return '$n min left';
  }

  @override
  String roomInvLeftSeconds(int n) {
    return '${n}s left';
  }

  @override
  String get roomInvMemo => 'Sender\'s memo';

  @override
  String roomInvMemoQuote(String memo) {
    return '“$memo”';
  }

  @override
  String get roomInvNotPayer =>
      'Buyers do not pay invoices, and the seller sends the bitcoin.\nBeing asked to pay this is a red flag.';

  @override
  String get roomInvNotPayerOnchain =>
      'Buyers do not send to this address, and the seller sends the bitcoin.\nBeing asked to send to it is a red flag.';

  @override
  String get roomInvOpenHint => 'Paste the copied invoice into your wallet. Confirm the deposit before sending.';

  @override
  String get roomInvOpenHintOnchain =>
      'Paste the copied link into your wallet. If you copied just the address, enter the amount on the card. Confirm the deposit before sending.';

  @override
  String get roomInvOpenHintOnchainNoAmount =>
      'Paste the copied address into your wallet and enter the agreed amount. Confirm the deposit before sending.';

  @override
  String get roomInvOpenWallet => 'Open in wallet app';

  @override
  String get roomInvShowQr => 'Show QR';

  @override
  String get roomInvWalletNotFound =>
      'We could not confirm that your wallet opened.\nCheck your wallet\'s payment history before trying again.';

  @override
  String get roomInvoiceExpiredBuy =>
      'Your invoice has expired.\nIf it has not been paid, make a new one in your wallet and send it.';

  @override
  String get roomInvoiceExpiredSell => 'Their invoice has expired.\nIf you have not paid it, ask for a new one.';

  @override
  String get roomInvoiceReceived =>
      'Once the deposit is confirmed, check the amount and expiry on the invoice card in chat, then tap [Open in wallet].';

  @override
  String get roomInvoiceShared => 'Paste a Lightning invoice or an on-chain receiving address from your wallet.';

  @override
  String get roomInvoiceWait => 'Ask for their invoice.\nCopy it into your wallet when it arrives.';

  @override
  String get roomInvoiceWaitDeposit => 'Even with an invoice here, do not pay until the deposit is confirmed';

  @override
  String get roomJPY => 'JPY';

  @override
  String get roomKRW => 'KRW';

  @override
  String get roomManualChecks =>
      'The app moves no money and cannot verify transfers or payments.\nCheck your bank and wallet yourself.';

  @override
  String get roomMarkDone => 'Mark done';

  @override
  String get roomMe => 'Me';

  @override
  String get roomMsgAskAccount => 'Please send me the bank account to pay into.';

  @override
  String get roomMsgAskInvoice =>
      'Please send me where to send the bitcoin (a Lightning invoice or an on-chain address).';

  @override
  String get roomMsgAskInvoiceLightning => 'Please send me a Lightning invoice for the bitcoin.';

  @override
  String get roomMsgAskInvoiceOnchain => 'Please send me an on-chain address to send the bitcoin to.';

  @override
  String get roomMsgSendAccount => 'My bank account: ';

  @override
  String get roomNeutralHint =>
      'You have no open offer.\nConfirm who buys and who sells, the amount and price in chat first.';

  @override
  String get roomNeutralRole => 'Confirm who buys and who sells';

  @override
  String get roomNextSteps => 'Next steps';

  @override
  String get roomNoBasisHint => 'Choose an offer or agree on an amount and payment method in the chat first.';

  @override
  String get roomNoRate => 'No rate available.\nAgree on the sats amount and price in chat.';

  @override
  String get roomNotMatched => 'Your offers do not match right now.\nYou can still chat.';

  @override
  String get roomOnchainLabel => 'On-chain address';

  @override
  String get roomOpeningLoading => 'Opening chat';

  @override
  String get roomPartialDone => 'Completed amount deducted.\nAgree on new terms before trading the remainder.';

  @override
  String get roomPasteCheck => 'Pasted.\nCheck the amount before sending.';

  @override
  String get roomPasteDenied => 'Could not read the clipboard.\nPaste into the field instead.';

  @override
  String get roomPasteEmpty => 'The clipboard is empty';

  @override
  String get roomPasteExpired => 'That invoice has already expired.\nCreate a new one in your wallet.';

  @override
  String get roomPasteInvalid => 'That invoice is malformed.\nCopy it from your wallet again.';

  @override
  String get roomPasteNetwork => 'Not a Bitcoin mainnet invoice.\nCreate it in a mainnet wallet.';

  @override
  String get roomPasteNotInvoice => 'That is not a Lightning invoice.\nCopy an invoice starting with lnbc.';

  @override
  String roomPeerBuyer(String name) {
    return '$name is buying';
  }

  @override
  String roomPeerSeller(String name) {
    return '$name is selling';
  }

  @override
  String get roomRateWarningStale => 'Calculated using an older rate. Verify the current rate before sending.';

  @override
  String get roomRateWarningUnavailable => 'Live rate unavailable. Agree on the amount directly in chat.';

  @override
  String get roomReceiveEmbeddedAmount => 'The payment request will be shared with its embedded amount.';

  @override
  String get roomReceiveMethodMismatchLightning => 'This offer only accepts Lightning. Paste a Lightning invoice.';

  @override
  String get roomReceiveMethodMismatchOnchain =>
      'This offer only accepts on-chain payments. Paste an on-chain address.';

  @override
  String get roomReceivePromptBoth => 'Paste a Lightning invoice or an on-chain receiving address from your wallet.';

  @override
  String get roomReceivePromptLightning => 'Paste a Lightning invoice from your wallet.';

  @override
  String get roomReceivePromptOnchain => 'Paste an on-chain receiving address from your wallet.';

  @override
  String get roomRefLabel => 'Reference conversion';

  @override
  String roomReopenAt(String time) {
    return 'Reconnecting with this contact.\nIt will connect again around $time.';
  }

  @override
  String get roomReopenScan =>
      'This connection has not reopened yet.\nMeet and scan each other\'s QR to reconnect now.';

  @override
  String get roomReopenSoon => 'Reconnecting with this contact.\nIt will connect again shortly.';

  @override
  String get roomReqAddressHint => 'Lightning invoice or on-chain address';

  @override
  String get roomReqAddressLabel => 'Bitcoin payment request';

  @override
  String get roomReqAmountLabel => 'Amount to receive';

  @override
  String get roomReqChanged => 'The offer changed meanwhile, so nothing was sent.\nCheck the amount again.';

  @override
  String get roomReqCustom => 'Enter an amount';

  @override
  String get roomReqErrAddrLightning => 'That is a Lightning invoice.\nEnter an on-chain address here.';

  @override
  String get roomReqErrAddrTestnet => 'That is a testnet address.\nEnter a mainnet address.';

  @override
  String get roomReqErrAddrTypo => 'The address is off by at least one character.\nCopy it again from the wallet.';

  @override
  String get roomReqErrAddrUnsupported =>
      'This kind of address cannot be used yet.\nGet a different address from the wallet.';

  @override
  String get roomReqErrBadAddress => 'Check that you entered a Bitcoin mainnet on-chain address.';

  @override
  String get roomReqErrBadLnAddress => 'That is not a Lightning address';

  @override
  String get roomReqErrMismatch => 'The invoice did not match the request, so it was not sent';

  @override
  String roomReqErrRange(int min, int max) {
    return 'This wallet takes $min–$max sats only';
  }

  @override
  String get roomReqErrRefused => 'Your wallet service did not give an invoice';

  @override
  String get roomReqErrReused => 'You already sent this address in this chat.\nGet a new address from your wallet.';

  @override
  String get roomReqErrRoom => 'You cannot send to this chat right now.\nTry again in a moment.';

  @override
  String get roomReqErrUnreachable => 'Could not reach your wallet service';

  @override
  String get roomReqFetching => 'Getting an invoice from your wallet service';

  @override
  String get roomReqNoAddress => 'Add your Lightning address in Settings and the app gets the invoice for you';

  @override
  String get roomReqNoRate => 'No price right now, so the amount cannot be calculated';

  @override
  String get roomReqOnchainManual => 'You can also send the address in the chat';

  @override
  String get roomReqPaste => 'Paste';

  @override
  String get roomReqPasteInvoice => 'Paste an invoice instead';

  @override
  String roomReqPreset(String amount) {
    return 'Agreed amount · $amount';
  }

  @override
  String roomReqSats(String sats) {
    return 'About $sats sats';
  }

  @override
  String get roomReqSend => 'Send';

  @override
  String roomReqTooMuch(String max) {
    return 'You can request up to the tradable amount ($max)';
  }

  @override
  String get roomRoleBuyer => 'I\'m the buyer';

  @override
  String get roomRoleSeller => 'I\'m the seller';

  @override
  String roomSatsAtBoth(String fee) {
    return 'At premium $fee';
  }

  @override
  String roomSatsAtMine(String fee) {
    return 'At my premium $fee';
  }

  @override
  String roomSatsAtTheirs(String fee) {
    return 'At their premium $fee';
  }

  @override
  String get roomSatsHint => 'Settle on a price between the two';

  @override
  String get roomSatsUnit => 'sats';

  @override
  String get roomSelectOfferMine => 'Use my offer';

  @override
  String get roomSelectOfferTheirs => 'Use their offer';

  @override
  String get roomSell => 'Selling';

  @override
  String get roomSellAccount => 'Share my bank account in chat';

  @override
  String get roomSellDone => 'Confirm bitcoin was sent, then tap [Mark done]';

  @override
  String get roomSellPay => 'Pay their invoice with my own Lightning wallet';

  @override
  String get roomSellPayOnchain => 'The app does not look at the blockchain.\nMark done once your wallet has sent it.';

  @override
  String get roomSellPayOnchainFee => 'Your wallet adds the on-chain fee on top when you send';

  @override
  String get roomSellPayOnchainTitle => 'Send to their address from my own bitcoin wallet';

  @override
  String roomSellPayTo(String name) {
    return 'Sending to: $name\nCheck that the depositor\'s name is this person before you send.';
  }

  @override
  String roomSellRole(String currency) {
    return 'I receive $currency · I send sats';
  }

  @override
  String get roomSellVerify => 'Check my bank for the incoming transfer';

  @override
  String get roomSend => 'Send';

  @override
  String get roomSendFailed => 'Message not sent.\nTry again.';

  @override
  String get roomSendLightning => 'Send Lightning invoice';

  @override
  String get roomSendOnchain => 'Send on-chain address';

  @override
  String get roomSep => ' · ';

  @override
  String get roomShowEarlier => 'Show earlier messages';

  @override
  String get roomStatusFailed => 'Not sent · Retry';

  @override
  String get roomStatusSending => 'Sending...';

  @override
  String roomStepGo(int n, String title) {
    return '$n, $title';
  }

  @override
  String roomStepGoChecked(int n, String title) {
    return '$n, $title, invoice sent';
  }

  @override
  String roomStepGoCheckedOnchain(int n, String title) {
    return '$n, $title, address sent';
  }

  @override
  String get roomStepNext => 'Next';

  @override
  String get roomStepPrev => 'Back';

  @override
  String roomStepSummary(int n, int total, String title) {
    return 'Step $n of $total · $title';
  }

  @override
  String get roomStepsLabel => 'Trade steps';

  @override
  String get roomSummaryTitle => 'Trade terms';

  @override
  String get roomSummaryToggle => 'Collapse or expand trade terms';

  @override
  String roomSysChangedAmount(String from, String to) {
    return 'They changed their terms: amount $from → $to';
  }

  @override
  String roomSysChangedBoth(String amountFrom, String amountTo, String feeFrom, String feeTo) {
    return 'They changed their terms: amount $amountFrom → $amountTo, premium $feeFrom → $feeTo';
  }

  @override
  String roomSysChangedFee(String from, String to) {
    return 'They changed their terms: premium $from → $to';
  }

  @override
  String roomSysDoneMine(String amount) {
    return 'You marked $amount as done';
  }

  @override
  String roomSysDoneTheirs(String amount) {
    return 'They marked $amount as done';
  }

  @override
  String get roomSysMatched => 'Your offers match.\nYou can arrange the trade here.';

  @override
  String roomSysMoneyJPY(String amount) {
    return '¥$amount';
  }

  @override
  String roomSysMoneyKRW(String amount) {
    return '₩$amount';
  }

  @override
  String roomSysMoneyUSD(String amount) {
    return '\$$amount';
  }

  @override
  String get roomSysReopened =>
      'The connection with this contact was reopened.\nIf you receive account details or an address, check them directly.';

  @override
  String roomTooLong(int max) {
    return 'Message too long.\nThe limit is $max characters.';
  }

  @override
  String get roomTradable => 'Tradable amount';

  @override
  String roomTradableShort(String amount) {
    return '$amount tradable';
  }

  @override
  String get roomUSD => 'USD';

  @override
  String get roomUnavailableBody =>
      'This contact\'s chat could not be opened. Go back to your contacts and check again.';

  @override
  String get roomUnnamed => 'Unnamed contact';

  @override
  String get roomVerifyName => 'Make sure the sender\'s name matches the other person\'s real name';

  @override
  String get roomWalletOpenUncertain =>
      'We could not confirm that your wallet opened.\nCheck your wallet\'s payment history before trying again or copying the address.';

  @override
  String get roomWalletRetryOpen => 'Open again';

  @override
  String get roomWriteAccount => 'Write account message';

  @override
  String get settingsAppTitle => 'App Settings';

  @override
  String get settingsBackupCheckingBody => 'Reading back your encrypted copy from backup relays.';

  @override
  String get settingsBackupCheckingTitle => 'Checking backup status';

  @override
  String get settingsBackupEmptyBody =>
      'Once you add a contact, your list is automatically encrypted and backed up to relays.';

  @override
  String get settingsBackupEmptyTitle => 'No contacts to back up yet';

  @override
  String get settingsBackupExportFailed => 'Could not save backup file.';

  @override
  String get settingsBackupExportFile => 'Save backup file';

  @override
  String get settingsBackupExported => 'Saved encrypted backup file.';

  @override
  String get settingsBackupIdleBody => 'Tap Check now to read back and verify your copies from backup relays.';

  @override
  String get settingsBackupIdleTitle => 'Backup status not checked yet';

  @override
  String get settingsBackupImportFile => 'Import backup file';

  @override
  String get settingsBackupImportInvalid => 'This backup file is damaged or belongs to another key.';

  @override
  String settingsBackupImported(int count) {
    return 'Imported $count contacts from backup file.';
  }

  @override
  String get settingsBackupImportedNone => 'Backup file checked. No new contacts to import.';

  @override
  String settingsBackupLastChecked(String date) {
    return 'Last checked $date';
  }

  @override
  String get settingsBackupNewerBody => 'Update to the latest version and check again.';

  @override
  String get settingsBackupNewerTitle => 'Backup from a newer version found';

  @override
  String get settingsBackupPartialTitle => 'Contact list backup is incomplete';

  @override
  String settingsBackupRelayCount(int total, int verified) {
    return 'Stored on $verified of $total backup relays.';
  }

  @override
  String get settingsBackupTitle => 'Contact list backup';

  @override
  String get settingsBackupUnavailableBody => 'Check your connection and retry, or save an encrypted backup file.';

  @override
  String get settingsBackupUnavailableTitle => 'Could not verify relay backup';

  @override
  String get settingsBackupVerifiedTitle => 'Contact list is backed up';

  @override
  String get settingsBackupVerifyNow => 'Check now';

  @override
  String get settingsClose => 'Close';

  @override
  String get settingsCopied => 'Copied';

  @override
  String get settingsCopy => 'Copy';

  @override
  String get settingsCopyFailed => 'Couldn\'t copy';

  @override
  String get settingsHideKey => 'Hide public key';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLegalDraftNote => 'Draft notice for the first release. Formal legal review and terms will follow.';

  @override
  String get settingsLegalPrivacyBody =>
      'We do not collect phone numbers, bank accounts, chats, or trade records on a central server; they stay encrypted on this device.\nHowever, your IP address may be visible to Nostr relays and price APIs when delivering messages, encrypted contact backups, or prices, and relays can see room IDs, sizes, and timestamps of encrypted events.\nAlways keep your 12 words somewhere safe before resetting the app or clearing browser data.';

  @override
  String get settingsLegalPrivacyHeading => 'Privacy notice';

  @override
  String get settingsLegalRow => 'Terms and privacy';

  @override
  String get settingsLegalTermsBody =>
      'ilchon helps you trade directly with your contacts without a central server, broker, escrow, or custody.\nSending bitcoin, checking bank transfers, and trusting a counterparty are your own responsibility.';

  @override
  String get settingsLegalTermsHeading => 'Trading and responsibility';

  @override
  String get settingsLegalTitle => 'Terms and privacy';

  @override
  String get settingsLimit1 => 'There is no escrow.\nYou are trusting the other person.';

  @override
  String get settingsLimit2 => 'Bank transfers are visible to the bank';

  @override
  String get settingsLimit3 => 'A determined contact can switch sides to probe which side you are on';

  @override
  String get settingsLimit4 =>
      'Chats and offers live only on this device.\nRestoring with 12 words does not bring back past chats.';

  @override
  String get settingsLimit5 => 'Built on early-stage (alpha) software';

  @override
  String get settingsLimitsTitle => 'Limits';

  @override
  String get settingsLnChecking => 'Checking the address';

  @override
  String get settingsLnConfirmBody =>
      'The app contacts this wallet service directly to check the address and get invoices in chat. The service sees your IP address, the request time, and the amount.\nYour Lightning address is not sent to your contacts.';

  @override
  String get settingsLnConfirmOk => 'Check and save';

  @override
  String get settingsLnConfirmTitle => 'Check with this wallet service?';

  @override
  String get settingsLnErrBadAddress => 'That is not a Lightning address';

  @override
  String get settingsLnErrRefused => 'Your wallet service did not give an invoice';

  @override
  String get settingsLnErrSave => 'Could not save it.\nTry again.';

  @override
  String get settingsLnErrUnreachable => 'Could not reach your wallet service';

  @override
  String get settingsLnHelper =>
      'This is the name@domain address from your wallet app.\nAdd it to let the app fetch invoices in chat.';

  @override
  String get settingsLnNone => 'Not set';

  @override
  String get settingsLnRemove => 'Delete';

  @override
  String get settingsLnRemoved => 'Lightning address deleted';

  @override
  String get settingsLnSave => 'Save';

  @override
  String get settingsLnSaved => 'Lightning address saved';

  @override
  String get settingsLnTitle => 'Lightning address';

  @override
  String get settingsLockChange => 'Change lock';

  @override
  String get settingsLockChanged => 'Lock changed';

  @override
  String get settingsLockMethod => 'Lock';

  @override
  String get settingsLockNone => 'No lock (development)';

  @override
  String get settingsLockNoneBadge => 'Unencrypted';

  @override
  String get settingsLockNow => 'Lock now';

  @override
  String get settingsLockPasskey => 'Face / fingerprint';

  @override
  String get settingsLockPin => 'PIN';

  @override
  String get settingsLockSave => 'Switch to this';

  @override
  String get settingsLockUnknown => 'Unknown';

  @override
  String get settingsNpub => 'My public key (npub)';

  @override
  String get settingsRelayAdd => 'Add';

  @override
  String get settingsRelayAddAnyway => 'Add anyway';

  @override
  String get settingsRelayAddHelp =>
      'The default relays passed real tests.\nWhen you add another one, the app checks its limits first.';

  @override
  String get settingsRelayAddLabel => 'Add another relay';

  @override
  String get settingsRelayApply => 'Save and restart';

  @override
  String get settingsRelayApplyBody =>
      'The app restarts. The new settings apply to how others reach you and to chats you start from now on.\nExisting chats keep the relays they were made with.';

  @override
  String get settingsRelayApplyNote => 'Changes apply after you save and restart';

  @override
  String get settingsRelayApplyTitle => 'Change the relay list?';

  @override
  String get settingsRelayCheck => 'Check';

  @override
  String get settingsRelayCheckLimit =>
      'This check only reads what the relay publishes about itself.\nWhether it really accepts the messages shows only in use.';

  @override
  String get settingsRelayCheckOk => 'No known problems';

  @override
  String get settingsRelayCount => 'Connected relays';

  @override
  String get settingsRelayDefaults => 'Restore default relays';

  @override
  String get settingsRelayDefaultsBody =>
      'The app restarts. Your own relay list is deleted, and the default relays are used for how others reach you and for chats you start from now on.\nExisting chats keep the relays they were made with.';

  @override
  String get settingsRelayDefaultsConfirm => 'Restore and restart';

  @override
  String get settingsRelayDefaultsTitle => 'Restore the default relays?';

  @override
  String get settingsRelayErrDup => 'That relay is already in the list';

  @override
  String get settingsRelayErrHost =>
      'Only public relay addresses work.\nIP addresses, localhost and local network names do not.';

  @override
  String settingsRelayErrMax(int n) {
    return 'You can use up to $n relays';
  }

  @override
  String settingsRelayErrMin(int n) {
    return 'Keep at least $n relays';
  }

  @override
  String get settingsRelayErrSave => 'Could not save the list.\nCheck your browser storage.';

  @override
  String get settingsRelayErrUrl => 'Enter a relay address starting with wss://';

  @override
  String get settingsRelayFallbackNow => 'None of your relays answer, so ilchon is using the default relays for now';

  @override
  String settingsRelayMinNote(int n) {
    return 'Keep at least $n relays.\nThat way the app still works if one stops.';
  }

  @override
  String get settingsRelayName => 'Name';

  @override
  String get settingsRelayNew => 'To add';

  @override
  String get settingsRelayNoDefault =>
      'Without a default relay, invitations and messages to contacts on the defaults may be late or never arrive.\nKeep at least one default relay.';

  @override
  String get settingsRelayOff => 'Offline';

  @override
  String get settingsRelayOn => 'Connected';

  @override
  String settingsRelayRemove(String host) {
    return 'Remove $host';
  }

  @override
  String get settingsRelayRow => 'Relays';

  @override
  String get settingsRelaySize => 'Message size limit';

  @override
  String get settingsRelaySoftware => 'Software';

  @override
  String get settingsRelayStatusConnected => 'Connected';

  @override
  String get settingsRelayStatusConnecting => 'Connecting';

  @override
  String get settingsRelayStatusOffline => 'Offline';

  @override
  String get settingsRelayStrict => 'Don\'t switch automatically';

  @override
  String get settingsRelayStrictHelp =>
      'Waits on the connection screen instead of switching to the default relays, even when none of your relays answer.';

  @override
  String get settingsRelaySubs => 'Subscription limit';

  @override
  String get settingsRelayUnknown => 'Unknown';

  @override
  String get settingsRelayWarnAuthRequired =>
      'This relay requires authentication.\nThe app cannot receive invitations from such relays yet.';

  @override
  String get settingsRelayWarnFewSubscriptions =>
      'Low subscription limit.\nWith many contacts, some chats may silently stop receiving messages.';

  @override
  String get settingsRelayWarnNoInfo => 'Could not read the relay\'s info.\nIt may be down or may not publish it.';

  @override
  String get settingsRelayWarnPaymentRequired =>
      'Paid relay.\nMessages are signed with one-time keys, so they will be rejected.';

  @override
  String get settingsRelayWarnRestrictedWrites =>
      'Only approved users may post.\nMessages signed with one-time keys may be rejected.';

  @override
  String get settingsRelayWarnSmallMessages =>
      'Small message size limit.\nInvitations to large groups may be rejected.';

  @override
  String get settingsRelaysEmpty => 'No relay information yet';

  @override
  String get settingsRelockHelp =>
      'The app locks after you have been away for the selected time.\nUnlock it to return to what you were doing recently.';

  @override
  String settingsRelockMin(int n) {
    return '$n min';
  }

  @override
  String get settingsRelockSaveFailed => 'Couldn\'t save the auto-lock time';

  @override
  String get settingsRelockTitle => 'Auto-lock';

  @override
  String get settingsReset => 'Delete Ilchon app data on this device';

  @override
  String get settingsResetBody =>
      'This deletes your key, contacts, chats, and posted offers from Ilchon on this device.\nHave your 12 words ready. You can restore your key and backed-up contacts. Chats and posted offers cannot be restored.';

  @override
  String get settingsResetConfirm => 'Delete app data';

  @override
  String get settingsResetFailed => 'Could not delete app data';

  @override
  String get settingsResetFailedTabs => 'Could not finish deleting the app data.\nClose other tabs and try again.';

  @override
  String get settingsResetHelp => 'Deletes your key, contacts, chats, and posted offers from Ilchon on this device.';

  @override
  String get settingsResetTitle => 'Delete Ilchon app data on this device?';

  @override
  String get settingsRevealKey => 'Show public key';

  @override
  String get settingsSecAbout => 'App info';

  @override
  String get settingsSecAdvanced => 'Advanced';

  @override
  String get settingsSecDanger => 'Delete app data';

  @override
  String get settingsSecDisplay => 'Display';

  @override
  String get settingsSecGeneral => 'General';

  @override
  String get settingsSecKey => 'My key';

  @override
  String get settingsSecProtect => 'Key protection';

  @override
  String get settingsSecReceive => 'Receiving';

  @override
  String get settingsSecSupport => 'Support';

  @override
  String get settingsSecretWords => 'Show 12 words';

  @override
  String get settingsSee1 => 'Relays see only ciphertext.\nThey cannot tell who wants to trade what, or for how much.';

  @override
  String get settingsSee2 =>
      'Only the contacts you choose receive your offer.\nExcluded and deleted contacts do not receive later offers.';

  @override
  String get settingsSee3 => 'Only contacts on the opposite side in the same currency see your amount and premium';

  @override
  String get settingsSeeTitle => 'Who can see what';

  @override
  String get settingsSupportBody =>
      'If something goes wrong, copy and share the log.\nThe app does not send it automatically. The log only contains technical details such as app and connection status, with no trade or contact information.';

  @override
  String get settingsSupportCopy => 'Copy support log';

  @override
  String settingsSupportVersion(String v) {
    return 'Version $v';
  }

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeTitle => 'Theme';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsWordsPinWait => 'Too many wrong PINs.\nTry again in a little while.';

  @override
  String get settingsWordsSheetTitle => 'My 12 words';

  @override
  String get settingsWordsSheetWarn =>
      'Anyone who sees these words can act as you.\nDo not take a photo or paste them into a chat.';

  @override
  String get setupLeaveDiscardRestoreBody =>
      'If you return to the start, you will need to enter your recovery information again.';

  @override
  String get setupLeaveDiscardTitle => 'Going back clears what you entered';

  @override
  String get setupLeaveDiscardWordsBody =>
      'If you return to the start, the 12 words you just checked will no longer be used for this setup.';

  @override
  String get setupRestoreContinue => 'Go on';

  @override
  String get setupRestoreContinueUnchecked => 'Go on without checking';

  @override
  String get setupRestoreDamagedBody => 'The backup stored on the relays is damaged. Please try again.';

  @override
  String get setupRestoreDamagedTitle => 'The backup could not be read';

  @override
  String get setupRestoreFoundBody =>
      'Set a PIN to restore your backed-up contacts.\nOffer sharing starts off for restored contacts.';

  @override
  String get setupRestoreFoundTitle => 'Backup found';

  @override
  String get setupRestoreFromFile => 'Restore from backup file';

  @override
  String get setupRestoreNetworkBody =>
      'We could not check for a backup. Check your internet connection and try again.\nIf you continue without checking, your contacts will not be restored.';

  @override
  String get setupRestoreNetworkTitle => 'Could not check for a backup';

  @override
  String get setupRestoreNewerBody => 'Update the app, then try restoring again.';

  @override
  String get setupRestoreNewerTitle => 'This backup needs a newer app';

  @override
  String get setupRestoreNothingBody =>
      'We could not find a backup for these 12 words.\nIf you continue, you start with the same key. When you meet in person, open Add contact and scan each other\'s QR codes again.';

  @override
  String get setupRestoreNothingTitle => 'No backup found';

  @override
  String get setupRestoreRetry => 'Check again';

  @override
  String get setupRestoreSearching => 'Looking for your backup';

  @override
  String get setupRestoreSearchingBody =>
      'Checking the relays for a backup made with these 12 words.\nKeep this screen open for a moment.';

  @override
  String get setupWalletSeparateNote =>
      'Create a key to chat securely on Ilchon. You need a separate wallet app to send and store bitcoin.';

  @override
  String get shellBanner => 'Early version · trade at your own risk';

  @override
  String get shellBootErrorBody => 'Couldn\'t start.\nPlease try again.';

  @override
  String get shellBootErrorTab => 'ilchon is already open in another tab.\nClose that tab and try again.';

  @override
  String get shellBootErrorTitle => 'Couldn\'t start';

  @override
  String get shellBootLine => 'Opening';

  @override
  String get shellBootSlow => 'This is taking a little longer';

  @override
  String get shellBootTitle => 'ilchon';

  @override
  String get shellConnBody => 'ilchon continues by itself once you\'re connected';

  @override
  String get shellConnRelaySettings => 'Relay settings';

  @override
  String get shellConnStrict => 'You set ilchon to use only the relays you chose';

  @override
  String get shellConnTitle => 'Check your internet connection';

  @override
  String get shellCrashBody => 'This screen couldn\'t be shown.\nPlease reload.';

  @override
  String get shellCrashReload => 'Reload';

  @override
  String get shellCrashTitle => 'Something went wrong';

  @override
  String get shellInstallAndroidTitle => 'Install it as an app and start';

  @override
  String get shellIntro1 => 'You trade only with people you met and connected to by scanning each other\'s QR';

  @override
  String get shellIntro2 => 'Your offer goes only to the contacts you choose';

  @override
  String get shellIntro3 => 'No ilchon server and no account.\nMessages travel encrypted through relays.';

  @override
  String get shellIntroDismiss => 'Dismiss';

  @override
  String get shellIntroTitle => 'Trade only with people you know';

  @override
  String get shellOfflineBanner => 'You are offline. Resend any failed messages after your connection returns.';

  @override
  String get shellReload => 'Reload';

  @override
  String get shellReplacedBody =>
      'To keep using this device, delete its Ilchon app data and restore with your 12 words.\nIf you did not restore elsewhere, someone may have found your 12 words.';

  @override
  String get shellReplacedRestore => 'Restore with 12 words again';

  @override
  String get shellReplacedTitle => 'Your key was restored on another device, so this device can no longer be used';

  @override
  String get shellResetFailedAgain => 'Could not finish deleting the app data.\nMake sure you closed all other tabs.';

  @override
  String get shellResetFailedBody =>
      'Some Ilchon app data remains on this device.\nClose other tabs and try deleting it again.';

  @override
  String get shellResetFailedTitle => 'Could not finish deleting app data';

  @override
  String get shellResetRetry => 'Try deleting again';

  @override
  String get shellRetry => 'Try again';

  @override
  String get shellSplashLoading => 'Loading';

  @override
  String get shellSplashSlow => 'This is taking a while.\nTap to reload.';

  @override
  String get shellStorageDamagedBody =>
      'The Ilchon app data stored on this device is damaged.\nDelete the app data and restore with your 12 words.';

  @override
  String get shellStorageDamagedTitle => 'Stored data can\'t be read';

  @override
  String get shellStorageQuotaBody => 'Free up some space on your phone, then reopen the app.';

  @override
  String get shellStorageQuotaTitle => 'There is not enough storage';

  @override
  String get shellStorageReset => 'Delete app data';

  @override
  String get shellStorageResetFailed => 'Could not delete the app data.\nTry again.';

  @override
  String get shellStorageUnavailableBody =>
      'Please reopen the app.\nIf this keeps happening, open it in Safari or Chrome.';

  @override
  String get shellStorageUnavailableTitle => 'Couldn\'t read storage';

  @override
  String get shellStoreNewerBody =>
      'It was saved by a newer app than this one, so it cannot be opened now.\nReload to open the latest version.';

  @override
  String get shellStoreNewerTitle => 'The data on this device is from a newer version';

  @override
  String get shellTabBoard => 'Offers';

  @override
  String get shellTabContacts => 'Contacts';

  @override
  String get shellTabSettings => 'Settings';

  @override
  String get uiBack => 'Back';

  @override
  String get uiCancel => 'Cancel';

  @override
  String get uiClose => 'Close';

  @override
  String get uiConfirm => 'OK';

  @override
  String get uiCopyLogCopied => 'Copied';

  @override
  String get uiCopyLogCopy => 'Copy log';

  @override
  String get uiCopyLogFailed => 'Couldn\'t copy';

  @override
  String get uiLoading => 'Loading';

  @override
  String get uiQrCode => 'QR code';
}
