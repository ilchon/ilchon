library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';

import '../app/peer_focus.dart';
import '../board/board_parts.dart' show offerInputText;
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show CopyText, NavDispatch;
import 'reference_rates.dart';

/// The longest chat text the core takes, as the core spec states it. The core is the judge; this is only
/// the number the "too long" message names.
const int roomChatMax = 2000;

/// Attempts to open a payment link and reports whether the platform observed a handoff.
typedef OpenLink = Future<bool> Function(String uri);

/// Launches a payment directly from the structured [PaymentRequest] when a host wallet handles it.
typedef PaymentLauncher = Future<bool> Function(PaymentRequest request);

/// How long a failed send or a failed copy is told to the person.
enum RoomProblem { tooLong, sendFailed, retryFailed }

/// What the last tap on a card action did, read once by the screen to show a toast.
enum CardOutcome { copied, copyFailed }

/// The wallet link of a payment request: `lightning:` for an invoice, `bitcoin:` for an address.
String walletLinkOf(PaymentRequest request) => switch (request) {
  LightningPaymentRequest(:final invoice) => 'lightning:${invoice.invoice}',
  OnchainPaymentRequest(:final request) => onchainCardValues(request).link,
};

/// How far the two marks of "done" have come in a room.
enum DoneStage {
  /// Nobody marked yet.
  open,

  /// I marked; the contact has not.
  waitingForThem,

  /// The contact marked; I have not.
  theyMarkedFirst,

  /// Both marked the same amount and currency.
  completed,

  /// The marks disagree and need to be checked in chat.
  mismatch,
}

typedef DoneProgress = ({DoneStage stage, DoneLine? mine, DoneLine? theirs});

/// A matched pair closes one round. The same offer can cover several partial trades.
DoneProgress doneProgressOf(List<RoomLine> entries) {
  DoneLine? mine;
  DoneLine? theirs;
  for (final line in entries) {
    if (line is! DoneLine || !line.isForCurrentTrade) continue;
    if (mine != null && theirs != null && _agree(mine, theirs)) {
      mine = null;
      theirs = null;
    }
    if (line.mine) {
      mine = line;
    } else {
      theirs = line;
    }
  }
  final stage = switch ((mine, theirs)) {
    (null, null) => DoneStage.open,
    (null, _) => DoneStage.theyMarkedFirst,
    (_, null) => DoneStage.waitingForThem,
    (final a?, final b?) => _agree(a, b) ? DoneStage.completed : DoneStage.mismatch,
  };
  return (stage: stage, mine: mine, theirs: theirs);
}

bool _agree(DoneLine a, DoneLine b) => a.unit == b.unit && a.currency == b.currency && a.amount.minor == b.amount.minor;

/// The trade room with one contact.
final class RoomViewModel extends ChangeNotifier {
  RoomViewModel({
    required this._core,
    required PeerFocus focus,
    required this._clock,
    required this._dispatch,
    required this._copy,
    this._open,
    this._launchPayment,
  }) : _peer = focus.peer,
       _focus = focus {
    final peer = _peer;
    if (peer != null) {
      final stream = _core.tradeView(peer);
      _view = stream.current;
      // The provider creates this model during build. Notify other focus listeners afterwards.
      scheduleMicrotask(() {
        if (!_disposed) _markSeen(peer);
      });
      _sub = stream.changes.listen((next) {
        _view = next;
        _markSeen(peer);
        notifyListeners();
      });
      _contacts = _core.contacts.changes.listen((_) {
        if (_view == null) notifyListeners();
      });
    }
    _scheduleRecount();
  }

  final IlchonCore _core;
  final PeerFocus _focus;
  final PeerId? _peer;
  final Clock _clock;
  final NavDispatch _dispatch;
  final CopyText _copy;
  final OpenLink? _open;
  final PaymentLauncher? _launchPayment;

  TradeView? _view;
  StreamSubscription<TradeView?>? _sub;
  StreamSubscription<List<ContactView>>? _contacts;
  Cancelable? _recount;
  bool _disposed = false;
  bool _busy = false;
  bool _selecting = false;
  RoomProblem? _problem;
  CardOutcome? _cardOutcome;

  /// The room as the core tells it, or null while there is none.
  TradeView? get view => _view;

  bool get opening => _view == null && _peer != null && _core.contacts.current.any((contact) => contact.peer == _peer);

  void _markSeen(PeerId peer) {
    final latestId = _view?.entries.where((line) => !line.mine).lastOrNull?.id;
    if (latestId != null) _focus.markSeen(peer, latestId);
  }

  bool get selecting => _selecting;

  /// Omitting the received offer ID selects my active offer.
  Future<bool> selectOffer({String? offerId}) async {
    final peer = _peer;
    if (peer == null || _selecting || _view?.basis != null) return false;
    _selecting = true;
    notifyListeners();
    try {
      final result = await _core.openTrade(peer, offerId: offerId);
      return result is Ok<void, CoreFailure>;
    } finally {
      _selecting = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Now, by the app's clock, for expiry and warnings on cards.
  Instant get now => _clock.now();

  /// Whether a send is on its way.
  bool get busy => _busy;

  /// What is wrong with the last send, until the text changes or a send works.
  RoomProblem? get problem => _problem;

  /// Whether the channel to the contact is being opened again.
  bool get reopening => _view?.peer.channel == ChannelView.reopening;

  DoneProgress get doneProgress => doneProgressOf(_view?.entries ?? const []);

  void _scheduleRecount() {
    _recount?.cancel();
    // Expiry text on cards counts down, so the room looks again twice a minute.
    _recount = _clock.after(const Duration(seconds: 30), () {
      if (_disposed) return;
      notifyListeners();
      _scheduleRecount();
    });
  }

  /// Sends [text]. Returns true when it went out, so the view can clear its field.
  Future<bool> send(String text) async {
    final peer = _peer;
    if (peer == null || _busy) return false;
    if (text.trim().isEmpty) return false;
    _busy = true;
    _problem = null;
    notifyListeners();
    final result = await _core.sendChat(peer, text);
    _busy = false;
    final ok = result is Ok<void, IlchonFailure>;
    if (!ok) {
      _problem = switch (result) {
        Err(:final error) when error == IlchonFailure.tooLong => RoomProblem.tooLong,
        _ => RoomProblem.sendFailed,
      };
    }
    if (!_disposed) notifyListeners();
    return ok;
  }

  /// Forgets the problem line, for example when the person edits the text.
  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    notifyListeners();
  }

  /// Sends my failed text [entryId] again.
  Future<void> retry(String entryId) async {
    final peer = _peer;
    if (peer == null) return;
    final result = await _core.retryChat(peer, entryId);
    if (_disposed) return;
    _problem = result is Ok<void, IlchonFailure> ? null : RoomProblem.retryFailed;
    notifyListeners();
  }

  /// Opens the sheet to ask for payment.
  void openReceive() => _dispatch(const TapOpen(LayerKind.receiveSheet));

  /// Opens the sheet to mark the trade done.
  void openDone() => _dispatch(const TapOpen(LayerKind.doneSheet));

  bool canPay(String lineId, int part, PaymentRequest request) {
    final expiresAt = request.expiresAt;
    return _view?.basis?.mySide == Side.sell &&
        _view?.paymentCard == (lineId: lineId, part: part) &&
        request.mainnet &&
        (expiresAt == null || now.epochMs ~/ 1000 < expiresAt);
  }

  Future<bool> openInWallet(String lineId, int part, PaymentRequest request) async {
    if (!canPay(lineId, part, request)) return false;
    final launchPayment = _launchPayment;
    if (launchPayment != null) return launchPayment(request);
    final open = _open;
    return open != null && await open(walletLinkOf(request));
  }

  /// Copies [text] and records the result for a toast.
  Future<void> copyOut(String text) async {
    final ok = await _copy(text);
    _cardOutcome = ok ? CardOutcome.copied : CardOutcome.copyFailed;
    if (!_disposed) notifyListeners();
  }

  /// Reads and clears the last card result so that a toast is shown once.
  CardOutcome? takeCardOutcome() {
    final outcome = _cardOutcome;
    _cardOutcome = null;
    return outcome;
  }

  @override
  void dispose() {
    _disposed = true;
    _recount?.cancel();
    unawaited(_sub?.cancel());
    unawaited(_contacts?.cancel());
    super.dispose();
  }
}

/// What the request sheet finds wrong with what was typed.
enum ReceiveProblem {
  badAddress,
  addressIsInvoice,
  invoiceInvalid,
  addressTestnet,
  addressTypo,
  addressUnsupported,
  addressReused,
  lightningOnly,
  onchainOnly,
  expired,
  notMainnet,
  amountInvalid,
  tooMuch,
  noRate,
  basisGone,
  tooLong,
  sendFailed,
}

/// The sheet that asks the contact for payment. A Lightning invoice, or a `bitcoin:` link that carries its
/// own amount, goes out as it is; a bare on-chain address goes out as a link with the amount typed, turned
/// into satoshis at the offer's price.
final class ReceiveViewModel extends ChangeNotifier {
  ReceiveViewModel({
    required this._core,
    required this._peer,
    required this._clock,
    required this._rates,
    required this._dispatch,
  }) {
    _basis = _readBasis();
  }

  final IlchonCore _core;
  final PeerId? _peer;
  final Clock _clock;
  final NavDispatch _dispatch;

  ReferenceRates _rates;
  String _address = '';
  String _amount = '';
  OfferNotice? _basis;
  String? _outgoing;
  PaymentRequest? _request;
  PaymentRequest? _pasted;
  int? _sats;
  ReceiveProblem? _problem;
  bool _busy = false;
  bool _disposed = false;

  /// The offer selected by the core for this purchase.
  OfferNotice? get basis => _basis;

  /// Whether the room's offer is denominated in fiat or satoshis.
  OfferUnit get unit => _basis?.unit ?? OfferUnit.fiat;

  /// The currency of the amount field.
  Currency get currency => _basis?.currency ?? Currency.krw;

  /// The current rate freshness snapshot for [currency].
  RateSnapshot get rateSnapshot => _rates.snapshotOf(currency);

  /// The agreed amount as the amount field would hold it, or null without an offer.
  String? get presetText => _basis == null ? null : offerInputText(_basis!.amount, _basis!.currency, _basis!.unit);

  /// The payment request that would go out, or null.
  PaymentRequest? get request => _request;

  bool get hasEmbeddedAmount => _pasted?.amountSats != null;

  bool get showAmountField =>
      (_basis?.methods.contains(PayMethod.onchain) ?? true) &&
      (_address.isEmpty || (_pasted is OnchainPaymentRequest && !hasEmbeddedAmount));

  /// The satoshis worked out from the amount typed, or null when the text carries its own amount.
  int? get sats => _sats;

  /// Why nothing can go out, or null.
  ReceiveProblem? get problem => _problem;

  /// Whether the send is on its way.
  bool get busy => _busy;

  /// Whether a request may go out.
  bool get canSend => _outgoing != null && _request != null && _problem == null && !_busy;

  /// Now, for the warnings of the preview.
  Instant get now => _clock.now();

  OfferNotice? _readBasis() {
    final peer = _peer;
    final basis = peer == null ? null : _core.tradeView(peer).current?.basis;
    return basis?.mySide == Side.buy && basis!.paymentAvailable ? basis.offer : null;
  }

  Set<String> _addressesSent() {
    final peer = _peer;
    final view = peer == null ? null : _core.tradeView(peer).current;
    return {
      for (final line in view?.entries ?? const <RoomLine>[])
        if (line is ChatLine && line.mine && line.delivery != Delivery.failed)
          for (final part in splitPaymentText(line.text))
            if (part.request case OnchainPaymentRequest(:final id)) id,
    };
  }

  /// Reads the address or invoice field.
  void edited(String raw) {
    _address = raw.trim();
    _pasted = paymentRequestOf(_address);
    _recompute();
  }

  /// Reads the amount field.
  void amountEdited(String raw) {
    _amount = raw.trim();
    _recompute();
  }

  /// Recalculates the request when the price in the offer's currency changes.
  void updateRates(ReferenceRates rates) {
    final previous = _rates;
    _rates = rates;
    final basis = _basis;
    if (basis != null &&
        (rates.of(basis.currency) != previous.of(basis.currency) ||
            rates.snapshotOf(basis.currency).freshness != previous.snapshotOf(basis.currency).freshness)) {
      _recompute();
    }
  }

  void _recompute() {
    _outgoing = null;
    _request = null;
    _sats = null;
    _problem = _address.isEmpty ? null : _read();
    notifyListeners();
  }

  ReceiveProblem? _read() {
    final parsed = _pasted;
    final basis = _basis;
    if (basis == null) return ReceiveProblem.basisGone;
    switch (parsed) {
      case null:
        return switch (addressProblem(_address)) {
          AddressProblem.lightning =>
            _looksLikeInvoice ? ReceiveProblem.invoiceInvalid : ReceiveProblem.addressIsInvoice,
          AddressProblem.testnet => ReceiveProblem.addressTestnet,
          AddressProblem.typo => ReceiveProblem.addressTypo,
          AddressProblem.unsupported => ReceiveProblem.addressUnsupported,
          _ => ReceiveProblem.badAddress,
        };
      case LightningPaymentRequest(:final invoice):
        if (!basis.methods.contains(PayMethod.lightning)) return ReceiveProblem.onchainOnly;
        final issues = invoiceIssues(invoice, _clock.now());
        if (issues.contains(InvoiceIssue.expired)) return ReceiveProblem.expired;
        if (issues.contains(InvoiceIssue.notMainnet)) return ReceiveProblem.notMainnet;
        if (_over(parsed.amountSats)) return ReceiveProblem.tooMuch;
        _accept(_address, parsed);
        return null;
      case OnchainPaymentRequest(:final request):
        if (!basis.methods.contains(PayMethod.onchain)) return ReceiveProblem.lightningOnly;
        if (_addressesSent().contains(request.address)) return ReceiveProblem.addressReused;
        final carried = request.sats;
        if (carried == null) return _fromAmount(request.address);
        if (_over(parsed.amountSats)) return ReceiveProblem.tooMuch;
        _accept(_address, parsed);
        return null;
    }
  }

  bool get _looksLikeInvoice {
    final lower = _address.toLowerCase();
    return lower.startsWith('lnbc') || lower.startsWith('lntb') || lower.startsWith('lightning:ln');
  }

  void _accept(String text, PaymentRequest request) {
    _outgoing = text;
    _request = request;
  }

  bool _over(BigInt? sats) {
    final basis = _basis!;
    if (sats == null) return false;
    return basis.unit == OfferUnit.sats
        ? asksOverSats(sats, basis.amount)
        : asksOverBigInt(sats, basis.amount, basis.currency, _rates.of(basis.currency), basis.feePct);
  }

  ReceiveProblem? _fromAmount(String address) {
    if (_amount.isEmpty) return null;
    final basis = _basis;
    if (basis == null) return ReceiveProblem.basisGone;
    final money = parseMinor(_amount, basis.unit == OfferUnit.sats ? Currency.krw : basis.currency);
    if (money == null) return ReceiveProblem.amountInvalid;
    if (money.minor > basis.amount.minor) return ReceiveProblem.tooMuch;
    final int? sats;
    if (basis.unit == OfferUnit.sats) {
      sats = money.minor;
    } else {
      final rate = _rates.of(basis.currency);
      if (rate == null) return ReceiveProblem.noRate;
      sats = requestSats(money, basis.currency, rate, basis.feePct);
    }
    final value = sats == null ? null : Sats.fromInt(sats);
    if (sats == null || value == null) return ReceiveProblem.amountInvalid;
    final link = bip21(address, value);
    final parsed = paymentRequestOf(link);
    if (parsed == null) return ReceiveProblem.badAddress;
    _sats = sats;
    _accept(link, parsed);
    return null;
  }

  /// Sends the request to the contact and closes the sheet when it went.
  Future<void> send() async {
    final peer = _peer;
    if (peer == null || !canSend) return;
    final before = _basis;
    _basis = _readBasis();
    final now = _basis;
    _recompute();
    if (before == null || now == null || !_sameTerms(before, now)) {
      _problem = ReceiveProblem.basisGone;
      notifyListeners();
      return;
    }
    final text = _outgoing;
    if (text == null || !canSend) return;
    _busy = true;
    notifyListeners();
    final result = await _core.sendChat(peer, text);
    _busy = false;
    if (_disposed) return;
    switch (result) {
      case Ok():
        notifyListeners();
        _dispatch(const Close(LayerKind.receiveSheet));
      case Err(:final error):
        _problem = error == IlchonFailure.tooLong ? ReceiveProblem.tooLong : ReceiveProblem.sendFailed;
        notifyListeners();
    }
  }

  bool _sameTerms(OfferNotice a, OfferNotice b) =>
      a.id == b.id &&
      a.unit == b.unit &&
      a.currency == b.currency &&
      a.amount.minor == b.amount.minor &&
      a.feePct == b.feePct &&
      setEquals(a.methods, b.methods);

  /// Leaves the sheet.
  void close() => _dispatch(const Close(LayerKind.receiveSheet));

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// What the done sheet says about the amount typed.
enum DoneProblem { notPositive, tooMuch, failed }

/// The sheet that marks a trade done for an amount in the room's offer currency.
final class DoneViewModel extends ChangeNotifier {
  DoneViewModel({required this._core, required this._peer, required this._dispatch}) {
    final peer = _peer;
    _view = peer == null ? null : _core.tradeView(peer).current;
  }

  final IlchonCore _core;
  final PeerId? _peer;
  final NavDispatch _dispatch;

  TradeView? _view;
  DoneProblem? _problem;
  bool _busy = false;
  bool _disposed = false;

  /// The room as it is now.
  TradeView? get view => _view;

  /// The offer selected by the core for this trade.
  OfferNotice? get offer => _view?.basis?.offer;

  bool get deductsMine => offer != null && offer!.id == _view?.myOffer?.id;

  /// Whether the room's offer is denominated in fiat or satoshis.
  OfferUnit get unit => offer?.unit ?? OfferUnit.fiat;

  /// The currency of the amount field.
  Currency get currency => offer?.currency ?? Currency.krw;

  /// The most that can be marked: the offer's amount, or null without an offer.
  Money? get remaining {
    final basis = offer;
    final mark = theirMark;
    if (basis != null &&
        _view?.basis?.mySide != basis.side &&
        mark != null &&
        mark.unit == basis.unit &&
        mark.currency == basis.currency &&
        mark.amount.minor > basis.amount.minor) {
      return mark.amount;
    }
    return basis?.amount;
  }

  /// The contact's mark when they marked before me, else null.
  DoneLine? get theirMark {
    final progress = doneProgressOf(_view?.entries ?? const []);
    return progress.stage == DoneStage.theyMarkedFirst ? progress.theirs : null;
  }

  /// What the amount field starts with: the contact's marked amount, else the offer's amount.
  String get initialAmount {
    final theirs = theirMark;
    if (theirs != null && theirs.unit == unit && theirs.currency == currency) {
      return offerInputText(theirs.amount, currency, unit);
    }
    final open = remaining;
    return open == null ? '' : offerInputText(open, currency, unit);
  }

  /// What the typed amount lacks, or null.
  DoneProblem? get problem => _problem;

  /// Whether the mark is on its way.
  bool get busy => _busy;

  /// Reads the amount [text], and says what is wrong with it. Does not send.
  Money? parse(String text) {
    final money = parseMinor(text, unit == OfferUnit.sats ? Currency.krw : currency);
    final limit = remaining;
    if (money == null) {
      _problem = DoneProblem.notPositive;
      return null;
    }
    if (limit != null && money.minor > limit.minor) {
      _problem = DoneProblem.tooMuch;
      return null;
    }
    _problem = null;
    return money;
  }

  /// Reads the amount [text] and tells the screen about what is wrong with it. Returns the amount when it is fine.
  Money? check(String text) {
    final money = parse(text);
    notifyListeners();
    return money;
  }

  /// Forgets the problem line, for example when the amount changes.
  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    notifyListeners();
  }

  /// Marks the trade done for [text] and closes the sheet when it worked. Returns whether it did.
  Future<bool> submit(String text) async {
    final peer = _peer;
    if (peer == null || _busy) return false;
    final previous = offer;
    _view = _core.tradeView(peer).current;
    final selected = offer;
    if (selected == null ||
        previous?.id != selected.id ||
        previous?.unit != selected.unit ||
        previous?.currency != selected.currency) {
      _problem = DoneProblem.failed;
      notifyListeners();
      return false;
    }
    final money = parse(text);
    if (money == null) {
      notifyListeners();
      return false;
    }
    _busy = true;
    notifyListeners();
    final result = await _core.markDone(peer, money, unit: selected.unit);
    _busy = false;
    if (_disposed) return false;
    switch (result) {
      case Ok():
        notifyListeners();
        return true;
      case Err(:final error):
        _problem = error == IlchonFailure.invalidAmount ? DoneProblem.notPositive : DoneProblem.failed;
        notifyListeners();
        return false;
    }
  }

  /// Closes the sheet.
  void close() => _dispatch(const Close(LayerKind.doneSheet));

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
