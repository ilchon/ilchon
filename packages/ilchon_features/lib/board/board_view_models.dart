library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ilchon_core/ilchon_core.dart';

import '../app/peer_focus.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;

/// Why a board command did not go through, as the screen words it.
enum BoardProblem { amount, range, post, withdraw }

/// The board tab: my offer, the offers my contacts sent me, and where its taps lead.
final class BoardViewModel extends ChangeNotifier {
  BoardViewModel({required this._core, required this._focus, required this._dispatch})
    : _contacts = _core.contacts.current,
      _myOffer = _core.myOffer.current,
      _received = _core.contactOffers.current,
      _sendState = _core.offerSendState.current,
      _audience = _core.audience.current {
    _subs = [
      _core.contacts.changes.listen((v) => _set(() => _contacts = v)),
      _core.audience.changes.listen((v) => _set(() => _audience = v)),
      _core.myOffer.changes.listen((v) => _set(() => _myOffer = v)),
      _core.contactOffers.changes.listen((v) => _set(() => _received = v)),
      _core.offerSendState.changes.listen((v) => _set(() => _sendState = v)),
    ];
  }

  final IlchonCore _core;
  final PeerFocus _focus;
  final NavDispatch _dispatch;
  late final List<StreamSubscription<Object?>> _subs;
  List<ContactView> _contacts;
  MyOfferView? _myOffer;
  List<ContactOfferView> _received;
  OfferSendState _sendState;
  Map<PeerId, bool> _audience;
  int get viewerCount => _contacts.where((c) => _audience[c.peer] ?? !c.restored).length;
  bool _disposed = false;
  bool _openingTrade = false;
  bool _withdrawing = false;
  bool get withdrawing => _withdrawing;

  void _set(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  bool get hasContacts => _contacts.isNotEmpty;
  MyOfferView? get myOffer => _myOffer;
  OfferSendState get sendState => _sendState;
  List<ContactOfferView> get received => _received;

  /// The name I gave [peer], or null when it is not a contact or has no name.
  String? nameOf(PeerId peer) {
    for (final c in _contacts) {
      if (c.peer == peer) return c.name.trim().isEmpty ? null : c.name;
    }
    return null;
  }

  void openOfferSheet() => _dispatch(const TapOpen(LayerKind.offerSheet));
  void openAudience() => _dispatch(const TapOpen(LayerKind.audienceSheet));
  void connect() => _dispatch(const TapOpen(LayerKind.connect));

  /// Selects the same offer from the row and its action. Only the action supplies a draft.
  Future<CoreFailure?> openRoom(ContactOfferView offer, {String? opening}) async {
    if (_openingTrade) return null;
    _openingTrade = true;
    try {
      final result = await _core.openTrade(offer.peer, offerId: offer.offer.id);
      if (_disposed) return null;
      if (result case Err(:final error)) return error;
      if (opening != null) _focus.prefillOpening(opening);
      _focus.choose(offer.peer);
      _dispatch(const TapOpen(LayerKind.room));
      return null;
    } finally {
      _openingTrade = false;
    }
  }

  Future<bool> withdraw(OfferNotice offer) async {
    if (_disposed || _withdrawing || _core.myOffer.current?.offer != offer) return false;
    _set(() => _withdrawing = true);
    try {
      final result = await _core.withdrawOffer();
      return result is Ok;
    } finally {
      _set(() => _withdrawing = false);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }
}

/// The sheet to post, change or take back my offer.
final class OfferSheetViewModel extends ChangeNotifier {
  OfferSheetViewModel({required this._core, required this._dispatch, required Currency startCurrency})
    : _current = _core.myOffer.current,
      _currency = currencies.contains(startCurrency) ? startCurrency : Currency.usd {
    final mine = _current?.offer;
    if (mine != null) {
      _side = mine.side;
      _methods = {...mine.methods};
      // Never reinterpret a legacy amount in a different currency.
      if (currencies.contains(mine.currency)) {
        _currency = mine.currency;
        amountText = minorToInput(mine.amount.minor, mine.currency);
      }
      feeText = _feeText(mine.feePct);
    }
  }

  final IlchonCore _core;
  final NavDispatch _dispatch;
  final MyOfferView? _current;

  static const currencies = [Currency.krw, Currency.usd];

  Side _side = Side.buy;
  Currency _currency;
  Set<PayMethod> _methods = {PayMethod.lightning, PayMethod.onchain};
  String amountText = '';
  String feeText = '0';
  bool _busy = false;
  bool _confirmingWithdraw = false;
  BoardProblem? _problem;
  bool _disposed = false;

  static String _feeText(double pct) => pct == pct.truncateToDouble() ? pct.toInt().toString() : pct.toString();

  void openAudience() => _dispatch(const TapOpen(LayerKind.audienceSheet));

  bool get editing => _current != null;
  Side get side => _side;
  Currency get currency => _currency;
  Set<PayMethod> get methods => _methods;
  bool get busy => _busy;
  bool get confirmingWithdraw => _confirmingWithdraw;
  BoardProblem? get problem => _problem;

  Money? get amount => parseMinor(amountText, _currency);
  double? get fee => double.tryParse(feeText.replaceAll('−', '-').trim());
  bool get feeValid => fee != null && fee! >= -50 && fee! <= 50;
  bool get canPost => !_busy && amount != null && feeValid && _methods.isNotEmpty;

  void _change(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  void chooseSide(Side side) => _change(() {
    _side = side;
    _problem = null;
  });

  void chooseCurrency(Currency currency) => _change(() {
    if (!currencies.contains(currency) || currency == _currency) return;
    _currency = currency;
    amountText = '';
    _problem = null;
  });

  void toggleMethod(PayMethod method) => _change(() {
    final next = {..._methods};
    if (!next.remove(method)) next.add(method);
    _methods = next.isEmpty ? _methods : next;
  });

  void setAmount(String raw) => _change(() {
    amountText = sanitizeAmount(raw, _currency);
    _problem = null;
  });

  void addAmount(int majorUnits) => _change(() {
    final base = amount?.minor ?? 0;
    final sum = base + majorUnits * _currency.minorPerUnit;
    amountText = minorToInput(sum > maxMinor ? maxMinor : sum, _currency);
    _problem = null;
  });

  void setFee(String raw) => _change(() {
    feeText = raw;
    _problem = null;
  });

  void flipFeeSign() => _change(() {
    final text = feeText.trim();
    feeText = text.startsWith('-') ? text.substring(1) : (text.isEmpty ? '-' : '-$text');
  });

  /// Posts the offer. Closes the sheet when it went through.
  Future<void> post() async {
    final amount = this.amount;
    final fee = this.fee;
    if (!canPost || amount == null || fee == null) return;
    _change(() {
      _busy = true;
      _problem = null;
    });
    final result = await _core.postOffer(
      OfferInput(side: _side, currency: _currency, amount: amount, feePct: fee, methods: _methods),
    );
    if (_disposed) return;
    switch (result) {
      case Ok():
        _busy = false;
        notifyListeners();
        _dispatch(const Close(LayerKind.offerSheet));
      case Err(:final error):
        _change(() {
          _busy = false;
          _problem = switch (error) {
            IlchonFailure.invalidAmount => BoardProblem.amount,
            IlchonFailure.invalidOffer => BoardProblem.range,
            _ => BoardProblem.post,
          };
        });
    }
  }

  void askWithdraw() => _change(() => _confirmingWithdraw = true);
  void cancelWithdraw() => _change(() => _confirmingWithdraw = false);

  /// Takes my offer back. Closes the sheet when it went through.
  Future<void> withdraw() async {
    if (_busy) return;
    _change(() {
      _busy = true;
      _problem = null;
    });
    final result = await _core.withdrawOffer();
    if (_disposed) return;
    switch (result) {
      case Ok():
        _busy = false;
        notifyListeners();
        _dispatch(const Close(LayerKind.offerSheet));
      case Err():
        _change(() {
          _busy = false;
          _confirmingWithdraw = false;
          _problem = BoardProblem.withdraw;
        });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The sheet that lists every contact with a switch for receiving my offer.
final class AudienceSheetViewModel extends ChangeNotifier {
  AudienceSheetViewModel({required this._core})
    : _contacts = _core.contacts.current,
      _audience = _core.audience.current {
    _subs = [
      _core.contacts.changes.listen((v) => _set(() => _contacts = v)),
      _core.audience.changes.listen((v) => _set(() => _audience = v)),
    ];
  }

  final IlchonCore _core;
  late final List<StreamSubscription<Object?>> _subs;
  List<ContactView> _contacts;
  Map<PeerId, bool> _audience;
  final _failed = <PeerId>{};
  final _pending = <PeerId>{};
  bool _disposed = false;

  void _set(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  List<ContactView> get contacts => _contacts;
  int get viewerCount => _contacts.where(isOn).length;
  bool failed(PeerId peer) => _failed.contains(peer);
  bool pending(PeerId peer) => _pending.contains(peer);

  /// Whether [contact] receives my offer. A contact the core has not listed yet counts as on, except a
  /// restored one, which starts off.
  bool isOn(ContactView contact) => _audience[contact.peer] ?? !contact.restored;

  Future<void> set(ContactView contact, {required bool on}) async {
    final peer = contact.peer;
    if (_disposed || !_pending.add(peer)) return;
    _failed.remove(peer);
    notifyListeners();
    final result = on ? await _core.include(peer) : await _core.exclude(peer);
    _set(() {
      _pending.remove(peer);
      if (result is Err) _failed.add(peer);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }
}
