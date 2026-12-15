import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';

/// A mainnet invoice of 30 000 sats the repo's own parser reads (a vector of the lightning address checks).
const String demoInvoice =
    'lnbc300u1p45n5sqpp5qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurshp5ftfar7296hkd3kcnek8hja83uvadyc5vvhmt6u88g66t74swc2gsxqyz5vqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqsu030w';

/// A `bitcoin:` request for 0.0012 BTC to a mainnet address.
const String demoOnchainRequest = 'bitcoin:bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4?amount=0.0012';

/// The PIN the demo opens the words with.
const String demoPin = '123456';

/// The longest chat text, in UTF-16 units.
const int demoChatLimit = 2000;

/// A chat text containing this word fails to send once; retrying it works.
const String demoFailingWord = 'fail';

/// How long after I mark a trade done the counterpart marks it too.
const Duration demoCounterpartMarkDelay = Duration(seconds: 2);

/// How many wrong PINs in a row make the demo ask to wait.
const int demoPinTries = 5;

/// How long the demo asks to wait after [demoPinTries] wrong PINs.
const Duration demoPinWait = Duration(seconds: 30);

const List<String> _demoWords = [
  'legal',
  'winner',
  'thank',
  'year',
  'wave',
  'sausage',
  'worth',
  'useful',
  'legal',
  'winner',
  'thank',
  'yellow',
];

/// An in-memory [IlchonCore] with Korean seed data. Every command works on that data and the views follow;
/// nothing leaves the page. For screenshots and clicking through the screens while the real core is not ready.
final class DemoCore implements IlchonCore, ContactRenaming, ContactDeleting {
  /// A demo core whose delays and times come from [clock]. Call [dispose] to stop its timers.
  DemoCore(this._clock) {
    _seed();
  }

  final Clock _clock;
  final List<Cancelable> _timers = [];
  int _counter = 0;
  int _wrongPins = 0;
  int _pinBlockedUntil = 0;
  bool _disposed = false;

  final _Stream<MeView?> _me = _Stream(null);
  final _Stream<List<ContactView>> _contacts = _Stream(const []);
  final _Stream<MyOfferView?> _myOffer = _Stream(null);
  final _Stream<List<ContactOfferView>> _contactOffers = _Stream(const []);
  final _Stream<Map<PeerId, bool>> _audience = _Stream(const {});
  final _Stream<Map<PeerId, bool>> _defaultAudience = _Stream(const {});
  final _Stream<OfferSendState> _offerSendState = _Stream(const OfferSent());
  final _Stream<ConnectView> _connect = _Stream(const ConnectIdle());
  final _Stream<List<String>?> _secretWords = _Stream(null);
  final _Stream<int> _openRelays = _Stream(3);
  final _Stream<RelockDelay> _relockDelay = _Stream(RelockDelay.fiveMinutes);

  final Map<PeerId, List<RoomLine>> _rooms = {};
  final Map<PeerId, _Stream<TradeView?>> _trades = {};
  final Map<PeerId, ({String offerId, int start})> _tradeSelections = {};
  final Map<PeerId, String> _npubs = {};
  final List<Cancelable> _connectTimers = [];
  final List<Cancelable> _offerTimers = [];

  /// Stops every pending timer and closes every stream.
  void dispose() {
    _disposed = true;
    for (final timer in [..._timers, ..._connectTimers, ..._offerTimers]) {
      timer.cancel();
    }
    for (final stream in <_Stream<Object?>>[
      _me,
      _contacts,
      _myOffer,
      _contactOffers,
      _audience,
      _defaultAudience,
      _offerSendState,
      _connect,
      _secretWords,
      _openRelays,
      _relockDelay,
      ..._trades.values,
    ]) {
      stream.close();
    }
  }

  // ---- seed ----

  void _seed() {
    final now = _clock.now().epochMs;
    final me = _peer(0x10);
    _npubs[me] = _npubOf(me);
    _me.set(MeView(pubkey: me, npub: _npubs[me]!));

    ContactView contact(
      int seed,
      String name,
      Duration since, {
      ChannelView channel = ChannelView.open,
      bool restored = false,
    }) {
      final peer = _peer(seed);
      _npubs[peer] = _npubOf(peer);
      return ContactView(
        peer: peer,
        name: name,
        since: Instant(now - since.inMilliseconds),
        channel: channel,
        restored: restored,
      );
    }

    final minjun = contact(0x21, '김민준', const Duration(days: 9));
    final seoyeon = contact(0x32, '이서연', const Duration(days: 6));
    final jiho = contact(0x43, '박지호', const Duration(days: 3), channel: ChannelView.reopening);
    final yuna = contact(0x54, '최유나', const Duration(days: 21), restored: true);
    final useong = contact(0x65, '정우성', const Duration(days: 30), restored: true);
    _contacts.set([jiho, seoyeon, minjun, yuna, useong]);
    final initialAudience = {for (final c in _contacts.current) c.peer: !c.restored};
    _defaultAudience.set(initialAudience);
    _audience.set(initialAudience);

    Instant ago(int minutes) => Instant(now - minutes * Duration.millisecondsPerMinute);
    ChatLine theirs(int minutes, String text) => ChatLine(id: _nextId(), at: ago(minutes), mine: false, text: text);
    ChatLine mine(int minutes, String text, [Delivery delivery = Delivery.sent]) =>
        ChatLine(id: _nextId(), at: ago(minutes), mine: true, text: text, delivery: delivery);

    _rooms[minjun.peer] = [
      theirs(190, '안녕하세요! 올려주신 매물 보고 연락드렸어요.'),
      mine(186, '네 안녕하세요. 30만원어치 가능할까요?'),
      theirs(182, '가능합니다. 라이트닝으로 받으시나요?'),
      mine(180, '네 라이트닝이요. 인보이스 부탁드려요.'),
      theirs(176, '인보이스 드립니다.\n$demoInvoice'),
      mine(172, '확인했어요. 지금 결제할게요.'),
      // demo scenario: the counterpart marks the trade done first, so the done sheet offers to apply their mark.
      DoneLine(
        id: _nextId(),
        at: ago(150),
        mine: false,
        amount: Money.fromMinor(300000)!,
        currency: Currency.krw,
        isForCurrentTrade: true,
      ),
    ];
    _rooms[seoyeon.peer] = [
      theirs(1500, '비트코인 사려고 하는데 온체인으로도 받으실 수 있죠?'),
      mine(1496, '네 가능해요. 주소 보내드릴게요.'),
      mine(1495, demoOnchainRequest),
      theirs(1440, '보냈어요! 확인 부탁드려요.'),
      DoneLine(
        id: _nextId(),
        at: ago(1420),
        mine: true,
        amount: Money.fromMinor(150000)!,
        currency: Currency.krw,
        isForCurrentTrade: true,
      ),
      DoneLine(
        id: _nextId(),
        at: ago(1419),
        mine: false,
        amount: Money.fromMinor(150000)!,
        currency: Currency.krw,
        isForCurrentTrade: true,
      ),
      theirs(1415, '감사합니다 :)'),
    ];
    _rooms[jiho.peer] = [
      theirs(75, '혹시 오늘 저녁에도 거래 가능하세요?'),
      mine(70, '네 7시 이후에 가능합니다.'),
      mine(66, '확인되면 알려주세요.', Delivery.failed),
    ];
    _rooms[yuna.peer] = [theirs(60 * 24 * 14, '지난번 거래 고마웠어요.')];
    _rooms[useong.peer] = const [];

    _contactOffers.set([
      ContactOfferView(
        peer: seoyeon.peer,
        offer: _notice(Side.sell, Currency.krw, 500000, -0.5, {
          PayMethod.onchain,
        }, now - 90 * Duration.millisecondsPerMinute),
        receivedAt: ago(90),
      ),
      ContactOfferView(
        peer: jiho.peer,
        offer: _notice(Side.sell, Currency.usd, 30000, 2.0, {
          PayMethod.lightning,
        }, now - 5 * Duration.millisecondsPerHour),
        receivedAt: ago(300),
      ),
      ContactOfferView(
        peer: minjun.peer,
        offer: _notice(Side.sell, Currency.krw, 1500000, 1.5, {
          PayMethod.lightning,
          PayMethod.onchain,
        }, now - 8 * Duration.millisecondsPerHour),
        receivedAt: ago(480),
      ),
    ]);

    final posted = now - 2 * Duration.millisecondsPerHour;
    _myOffer.set(
      MyOfferView(
        offer: _notice(Side.buy, Currency.krw, 1000000, 1.0, {PayMethod.lightning, PayMethod.onchain}, posted),
        postedAt: Instant(posted),
      ),
    );
    for (final c in _contacts.current) {
      _publishTrade(c.peer);
    }
  }

  // ---- queries ----

  @override
  ViewStream<MeView?> get me => _me;

  @override
  ViewStream<List<ContactView>> get contacts => _contacts;

  @override
  ViewStream<MyOfferView?> get myOffer => _myOffer;

  @override
  ViewStream<List<ContactOfferView>> get contactOffers => _contactOffers;

  @override
  ViewStream<Map<PeerId, bool>> get audience => _audience;

  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => _defaultAudience;

  @override
  ViewStream<OfferSendState> get offerSendState => _offerSendState;

  @override
  ViewStream<TradeView?> tradeView(PeerId peer) => _trades.putIfAbsent(peer, () => _Stream(_buildTrade(peer)));

  @override
  ViewStream<ConnectView> get connect => _connect;

  @override
  ViewStream<List<String>?> get secretWords => _secretWords;

  @override
  ViewStream<int> get openRelays => _openRelays;

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) async {
    if (_relockDelay.current != delay) _relockDelay.set(delay);
    return const Ok(null);
  }

  // ---- offers ----

  // Demo-only limit so the out-of-range wording is reachable: more than 100,000,000 KRW/sats or 100,000 USD.
  bool _amountOutOfDemoRange(OfferInput input) {
    if (input.unit == OfferUnit.sats) return input.amount.minor > 100000000;
    final limitMajor = input.currency == Currency.krw ? 100000000 : 100000;
    return input.amount.minor > limitMajor * input.currency.minorPerUnit;
  }

  void _showOfferSending(int audience) {
    _cancelAll(_offerTimers);
    _offerSendState.set(OfferSending(audience));
    _offerTimers.add(_after(const Duration(milliseconds: 1500), () => _offerSendState.set(const OfferSent())));
  }

  @override
  Future<Result<void, IlchonFailure>> postOffer(OfferInput input) async {
    if (input.currency != Currency.krw && input.currency != Currency.usd) return const Err(IlchonFailure.invalidOffer);
    if (!input.feePct.isFinite || input.feePct < -50 || input.feePct > 50) return const Err(IlchonFailure.invalidOffer);
    if (input.methods.isEmpty) return const Err(IlchonFailure.invalidOffer);
    if (_amountOutOfDemoRange(input)) return const Err(IlchonFailure.invalidOffer);
    final now = _clock.now();
    _myOffer.set(
      MyOfferView(
        offer: OfferNotice(
          id: _hex32(++_counter),
          n: now.epochMs,
          side: input.side,
          currency: input.currency,
          amount: input.amount,
          feePct: input.feePct,
          methods: input.methods,
          createdAt: now,
          unit: input.unit,
        ),
        postedAt: now,
      ),
    );
    _audience.set(Map.unmodifiable(_defaultAudience.current));
    _publishAllTrades();
    _showOfferSending(_audience.current.values.where((on) => on).length);
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> withdrawOffer() async {
    _myOffer.set(null);
    _audience.set(Map.unmodifiable(_defaultAudience.current));
    _showOfferSending(_audience.current.values.where((on) => on).length);
    _publishAllTrades();
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> include(PeerId peer) => _setAudience(peer, true);

  @override
  Future<Result<void, IlchonFailure>> exclude(PeerId peer) => _setAudience(peer, false);

  Future<Result<void, IlchonFailure>> _setAudience(PeerId peer, bool on) async {
    if (!_isContact(peer)) return const Err(IlchonFailure.noContact);
    _defaultAudience.set({..._defaultAudience.current, peer: on});
    _audience.set({..._audience.current, peer: on});
    _publishTrade(peer);
    return const Ok(null);
  }

  // ---- connect ----

  @override
  Future<Result<void, IlchonFailure>> startConnect() async {
    _cancelAll(_connectTimers);
    _connect.set(_showing());
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> submitScan(String text, {ScanVia via = ScanVia.camera}) async {
    _cancelAll(_connectTimers);
    final trimmed = text.trim();
    final lower = trimmed.toLowerCase();
    final shown = _connect.current;
    final failure = switch (lower) {
      '' => ConnectFailure.invalid,
      _ when lower.contains('invalid') => ConnectFailure.invalid,
      _ when lower.contains('expired') => ConnectFailure.expired,
      _ when lower.contains('timeout') => ConnectFailure.timeout,
      _ when lower.contains('network') => ConnectFailure.network,
      _ when lower.contains('newer') => ConnectFailure.peerNewer,
      _ when trimmed == _me.current!.npub || (shown is ConnectShowing && trimmed == shown.payload) =>
        ConnectFailure.self,
      _ => null,
    };
    if (failure != null) {
      _connect.set(ConnectFailed(failure));
      return const Ok(null);
    }
    for (final contact in _contacts.current) {
      if (trimmed.contains(_npubs[contact.peer]!) || trimmed.contains(contact.peer.hex)) {
        _connect.set(ConnectAlready(contact));
        return const Ok(null);
      }
    }
    final base = shown is ConnectShowing ? shown : _showing();
    _connect.set(ConnectShowing(payload: base.payload, expiresAt: base.expiresAt, scanned: true));
    _connectTimers.add(_after(const Duration(milliseconds: 900), () => _connect.set(const ConnectLinking())));
    if (lower.contains('linking')) return const Ok(null);
    _connectTimers.add(
      _after(const Duration(milliseconds: 2400), () => _connect.set(const ConnectLinking(waitingPeer: true))),
    );
    if (lower.contains('waiting')) return const Ok(null);
    _connectTimers.add(_after(const Duration(milliseconds: 7000), _finishConnect));
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> cancelConnect() async {
    _cancelAll(_connectTimers);
    _connect.set(const ConnectIdle());
    return const Ok(null);
  }

  ConnectShowing _showing() {
    final now = _clock.now().epochMs;
    return ConnectShowing(
      payload: 'ilchon1${_npubOf(PeerId(_hex32(now))).substring(5, 45)}',
      expiresAt: Instant(now + const Duration(minutes: 5).inMilliseconds),
    );
  }

  void _finishConnect() {
    final index = _contacts.current.length + 1;
    final peer = _peer(0x70 + index);
    _npubs[peer] = _npubOf(peer);
    final contact = ContactView(peer: peer, name: '새 일촌 $index', since: _clock.now());
    _rooms[peer] = [];
    _contacts.set([contact, ..._contacts.current]);
    _defaultAudience.set({..._defaultAudience.current, peer: true});
    _audience.set({..._audience.current, peer: _myOffer.current == null});
    _publishTrade(peer);
    _connect.set(ConnectDone(contact));
  }

  // ---- naming (connect and contacts screens) ----

  /// A name containing this text fails to save, so the save-failed lines can be looked at.
  static const List<String> _saveFailureMarks = ['fail', '실패'];

  @override
  Future<bool> rename(PeerId peer, String name) async {
    final waited = Completer<void>();
    _timers.add(_after(const Duration(milliseconds: 500), waited.complete));
    await waited.future;
    if (_disposed) return false;
    final lower = name.toLowerCase();
    if (_saveFailureMarks.any(lower.contains)) return false;
    final current = _contacts.current;
    final index = current.indexWhere((c) => c.peer == peer);
    if (index < 0) return false;
    final old = current[index];
    final renamed = ContactView(
      peer: old.peer,
      name: name,
      since: old.since,
      channel: old.channel,
      restored: old.restored,
    );
    _contacts.set([...current.sublist(0, index), renamed, ...current.sublist(index + 1)]);
    _publishTrade(peer);
    return true;
  }

  @override
  Future<bool> remove(PeerId peer) async {
    if (_disposed || !_isContact(peer)) return false;
    _contacts.set([
      for (final c in _contacts.current)
        if (c.peer != peer) c,
    ]);
    _contactOffers.set([
      for (final o in _contactOffers.current)
        if (o.peer != peer) o,
    ]);
    _audience.set({..._audience.current}..remove(peer));
    _rooms.remove(peer);
    _tradeSelections.remove(peer);
    _npubs.remove(peer);
    _publishTrade(peer);
    return true;
  }

  // ---- rooms ----

  @override
  Future<Result<void, IlchonFailure>> sendChat(PeerId peer, String text) async {
    final room = _rooms[peer];
    if (room == null) return const Err(IlchonFailure.noContact);
    if (text.length > demoChatLimit) return const Err(IlchonFailure.tooLong);
    if (text.trim().isEmpty) return const Ok(null);
    final id = _nextId();
    room.add(ChatLine(id: id, at: _clock.now(), mine: true, text: text, delivery: Delivery.sending));
    _publishTrade(peer);
    final delivery = text.toLowerCase().contains(demoFailingWord) ? Delivery.failed : Delivery.sent;
    _timers.add(_after(const Duration(milliseconds: 700), () => _setDelivery(peer, id, delivery)));
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> retryChat(PeerId peer, String entryId) async {
    final room = _rooms[peer];
    if (room == null) return const Err(IlchonFailure.noContact);
    final failed = room.any((l) => l is ChatLine && l.id == entryId && l.mine && l.delivery == Delivery.failed);
    if (!failed) return const Err(IlchonFailure.notSaved);
    _setDelivery(peer, entryId, Delivery.sending);
    _timers.add(_after(const Duration(milliseconds: 700), () => _setDelivery(peer, entryId, Delivery.sent)));
    return const Ok(null);
  }

  void _setDelivery(PeerId peer, String id, Delivery delivery) {
    final room = _rooms[peer];
    if (room == null) return;
    for (var i = 0; i < room.length; i++) {
      final line = room[i];
      if (line is ChatLine && line.id == id) {
        room[i] = ChatLine(id: line.id, at: line.at, mine: line.mine, text: line.text, delivery: delivery);
      }
    }
    _publishTrade(peer);
  }

  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) async {
    final trade = _buildTrade(peer);
    if (trade == null) return const Err(CoreFailure.notReady);
    final offer = offerId == null ? trade.myOffer : trade.theirOffer;
    if (offer == null || offerId != null && offerId != offer.id) return const Err(CoreFailure.noTradeBasis);
    if (trade.basis?.offer.id != offer.id) {
      _tradeSelections[peer] = (offerId: offer.id, start: trade.entries.length);
      _publishTrade(peer);
    }
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> markDone(PeerId peer, Money amount, {OfferUnit? unit}) async {
    final room = _rooms[peer];
    if (room == null) return const Err(IlchonFailure.noContact);
    final trade = _buildTrade(peer);
    final offer = trade?.basis?.offer;
    if (offer == null) return const Err(IlchonFailure.notSaved);
    if (unit != null && unit != offer.unit) return const Err(IlchonFailure.invalidAmount);
    final theirMarks = room.whereType<DoneLine>().where((l) => !l.mine).length;
    final myMarks = room.whereType<DoneLine>().where((l) => l.mine).length;
    room.add(
      DoneLine(
        id: _nextId(),
        at: _clock.now(),
        mine: true,
        amount: amount,
        currency: offer.currency,
        unit: offer.unit,
        isForCurrentTrade: true,
      ),
    );
    final mine = _myOffer.current;
    if (mine != null && offer.id == mine.offer.id) {
      final left = mine.offer.amount.minor - amount.minor;
      if (left <= 0) {
        _myOffer.set(null);
        _audience.set(Map.unmodifiable(_defaultAudience.current));
      } else {
        _myOffer.set(
          MyOfferView(
            offer: OfferNotice(
              id: mine.offer.id,
              n: mine.offer.n + 1,
              side: mine.offer.side,
              currency: mine.offer.currency,
              amount: Money.fromMinor(left)!,
              feePct: mine.offer.feePct,
              methods: mine.offer.methods,
              createdAt: mine.offer.createdAt,
              unit: mine.offer.unit,
            ),
            postedAt: mine.postedAt,
          ),
        );
      }
      _publishAllTrades();
    } else {
      _publishTrade(peer);
    }
    if (theirMarks <= myMarks) {
      _timers.add(
        _after(demoCounterpartMarkDelay, () {
          room.add(
            DoneLine(
              id: _nextId(),
              at: _clock.now(),
              mine: false,
              amount: amount,
              currency: offer.currency,
              unit: offer.unit,
              isForCurrentTrade: true,
            ),
          );
          _publishTrade(peer);
        }),
      );
    }
    return const Ok(null);
  }

  // ---- settings ----

  @override
  Future<Result<void, IlchonFailure>> openSecretView({required String pin}) async {
    final now = _clock.now().epochMs;
    if (now < _pinBlockedUntil) return const Err(IlchonFailure.pinWait);
    if (pin != demoPin) {
      _wrongPins++;
      if (_wrongPins >= demoPinTries) {
        _wrongPins = 0;
        _pinBlockedUntil = now + demoPinWait.inMilliseconds;
        return const Err(IlchonFailure.pinWait);
      }
      return const Err(IlchonFailure.wrongPin);
    }
    _wrongPins = 0;
    _secretWords.set(_demoWords);
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> closeSecretView() async {
    _secretWords.set(null);
    return const Ok(null);
  }

  @override
  Future<String> supportLog() async {
    final contacts = _contacts.current;
    final lines = [
      'ilchon demo support log',
      'build: demo (in-memory core)',
      'time: ${DateTime.fromMillisecondsSinceEpoch(_clock.now().epochMs, isUtc: true).toIso8601String()}',
      'contacts: ${contacts.length} (reopening: ${contacts.where((c) => c.channel == ChannelView.reopening).length}, '
          'restored: ${contacts.where((c) => c.restored).length})',
      'audience on: ${_audience.current.values.where((on) => on).length}',
      'my offer: ${_myOffer.current == null ? 'none' : 'on show'}',
      'received offers: ${_contactOffers.current.length}',
      'open relays: ${_openRelays.current}',
      'offer send: ${switch (_offerSendState.current) {
        OfferSent() => 'sent',
        OfferSending(:final pendingRooms) => 'sending $pendingRooms',
      }}',
    ];
    return lines.join('\n');
  }

  @override
  Future<Result<void, IlchonFailure>> resetAll() => setRelockDelay(RelockDelay.fiveMinutes);

  // ---- helpers ----

  bool _isContact(PeerId peer) => _contacts.current.any((c) => c.peer == peer);

  TradeView? _buildTrade(PeerId peer) {
    final contact = _contacts.current.where((c) => c.peer == peer).firstOrNull;
    if (contact == null) return null;
    final theirs = _contactOffers.current.where((o) => o.peer == peer).firstOrNull?.offer;
    final mine = _audience.current[peer] == true ? _myOffer.current?.offer : null;
    final entries = _rooms[peer] ?? const <RoomLine>[];
    final selection = _tradeSelections[peer];
    final selected = selection == null
        ? theirs ?? mine
        : [theirs, mine].where((o) => o?.id == selection.offerId).firstOrNull;
    final mySide = selected?.id == mine?.id
        ? selected?.side
        : selected?.side == Side.buy
        ? Side.sell
        : Side.buy;
    ({String lineId, int part})? paymentCard;
    if (selected != null) {
      final mineIsBuyer = mySide == Side.buy;
      final latestDone = entries.lastIndexWhere((line) => line is DoneLine && line.mine && line.isForCurrentTrade);
      for (final (index, line) in entries.indexed) {
        if (index < (selection?.start ?? 0) ||
            index <= latestDone ||
            line is! ChatLine ||
            line.mine != mineIsBuyer ||
            line.delivery == Delivery.failed) {
          continue;
        }
        for (final (part, token) in splitPaymentText(line.text).indexed) {
          final request = token.request;
          if (request == null) continue;
          final method = request is LightningPaymentRequest ? PayMethod.lightning : PayMethod.onchain;
          paymentCard = selected.methods.contains(method) ? (lineId: line.id, part: part) : null;
        }
      }
    }
    return TradeView(
      peer: contact,
      entries: List.unmodifiable(entries),
      theirOffer: theirs,
      myOffer: mine,
      basis: selected == null ? null : (offer: selected, mySide: mySide!, paymentAvailable: true),
      paymentCard: paymentCard,
    );
  }

  void _publishTrade(PeerId peer) {
    final stream = _trades[peer];
    if (stream != null) stream.set(_buildTrade(peer));
  }

  void _publishAllTrades() {
    for (final peer in _trades.keys.toList()) {
      _publishTrade(peer);
    }
  }

  Cancelable _after(Duration delay, void Function() callback) => _clock.after(delay, () {
    if (!_disposed) callback();
  });

  void _cancelAll(List<Cancelable> timers) {
    for (final timer in timers) {
      timer.cancel();
    }
    timers.clear();
  }

  String _nextId() => 'e${++_counter}';

  OfferNotice _notice(
    Side side,
    Currency currency,
    int amountMinor,
    double feePct,
    MethodSet methods,
    int createdAtMs,
  ) => OfferNotice(
    id: _hex32(++_counter + 0xa0000),
    n: createdAtMs,
    side: side,
    currency: currency,
    amount: Money.fromMinor(amountMinor)!,
    feePct: feePct,
    methods: methods,
    createdAt: Instant(createdAtMs),
  );
}

PeerId _peer(int seed) =>
    PeerId(List.generate(32, (i) => ((seed * 31 + i * 7) & 0xff).toRadixString(16).padLeft(2, '0')).join());

String _hex32(int n) => n.toRadixString(16).padLeft(32, '0');

const String _bech32Chars = 'qpzry9x8gf2tvdw0s3jn54khce6mua7l';

String _npubOf(PeerId peer) {
  final tail = StringBuffer();
  for (var i = 0; i < 58; i++) {
    tail.write(_bech32Chars[peer.hex.codeUnitAt(i % peer.hex.length) % 32]);
  }
  return 'npub1$tail';
}

final class _Stream<T> implements ViewStream<T> {
  _Stream(this._value);

  T _value;
  final StreamController<T> _controller = StreamController<T>.broadcast();

  @override
  T get current => _value;

  @override
  Stream<T> get changes => _controller.stream;

  void set(T value) {
    _value = value;
    if (!_controller.isClosed) _controller.add(value);
  }

  void close() => unawaited(_controller.close());
}

/// The demo's backup search: the 12 words decide how it ends, so each restore state can be reached.
/// `abandon … about` finds the relays unreachable the first time and a backup the second time;
/// `letter advice … above` finds no backup; any other words find one.
final class DemoBackupSearch implements BackupSearch {
  static const String _unreachableFirst =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  static const String _nothing = 'letter advice cage absurd amount doctor acoustic avoid letter advice cage above';

  final Set<String> _unreachableSeen = {};

  @override
  Future<BackupOutcome> search(String words) async {
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    if (words == _nothing) return BackupOutcome.nothing;
    if (words == _unreachableFirst && _unreachableSeen.add(words)) return BackupOutcome.unreachable;
    return BackupOutcome.found;
  }
}
