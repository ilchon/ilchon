import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/contacts/contact_renaming.dart' show contactDeletingOf;
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/demo/demo_core.dart';
import 'package:test/test.dart';

void main() {
  late VirtualClock clock;
  late DemoCore core;

  setUp(() {
    clock = VirtualClock(const Instant(1790000000000));
    core = DemoCore(clock);
  });
  tearDown(() => core.dispose());

  PeerId firstPeer() => core.contacts.current.first.peer;

  test('seed has a reopening contact and two restored contacts that are off in the audience', () {
    final contacts = core.contacts.current;
    expect(contacts.length, 5);
    expect(contacts.where((c) => c.channel == ChannelView.reopening), hasLength(1));
    final restored = contacts.where((c) => c.restored).toList();
    expect(restored, hasLength(2));
    for (final c in restored) {
      expect(core.audience.current[c.peer], isFalse);
    }
  });

  test('the demo core offers contact deletion, which drops the contact and its audience entry', () async {
    final deleting = contactDeletingOf(core);
    expect(deleting, isNotNull);
    final peer = firstPeer();
    expect(await deleting!.remove(peer), isTrue);
    expect(core.contacts.current.map((c) => c.peer), isNot(contains(peer)));
    expect(core.audience.current.containsKey(peer), isFalse);
    expect(await deleting.remove(peer), isFalse);
  });

  test('demo invoice and onchain request are accepted by the repo parser', () {
    final invoice = decodeInvoice(demoInvoice);
    expect(invoice, isNotNull);
    expect(invoice!.network, LnNetwork.mainnet);
    expect(hasPaymentRequest(demoOnchainRequest), isTrue);
  });

  test('sendChat appends sending then sent; too long and unknown peer fail', () async {
    final peer = firstPeer();
    expect(await core.sendChat(peer, '안녕하세요'), isA<Ok<void, IlchonFailure>>());
    ChatLine last() => core.tradeView(peer).current!.entries.last as ChatLine;
    expect(last().delivery, Delivery.sending);
    await clock.advance(const Duration(seconds: 1));
    expect(last().delivery, Delivery.sent);
    final long = await core.sendChat(peer, 'a' * (demoChatLimit + 1));
    expect((long as Err).error, IlchonFailure.tooLong);
    final unknown = await core.sendChat(PeerId('ab' * 32), 'hi');
    expect((unknown as Err).error, IlchonFailure.noContact);
  });

  test('retryChat turns the failed line into sent', () async {
    PeerId? owner;
    String? failedId;
    for (final c in core.contacts.current) {
      for (final line in core.tradeView(c.peer).current!.entries) {
        if (line is ChatLine && line.delivery == Delivery.failed) {
          owner = c.peer;
          failedId = line.id;
        }
      }
    }
    expect(failedId, isNotNull);
    expect(await core.retryChat(owner!, failedId!), isA<Ok<void, IlchonFailure>>());
    await clock.advance(const Duration(seconds: 1));
    final line = core.tradeView(owner).current!.entries.whereType<ChatLine>().firstWhere((l) => l.id == failedId);
    expect(line.delivery, Delivery.sent);
  });

  test('postOffer shows the offer then cycles the send state; withdrawOffer clears it', () async {
    final input = OfferInput(
      side: Side.sell,
      currency: Currency.krw,
      amount: Money.fromMinor(1000000)!,
      feePct: 1.5,
      methods: {PayMethod.values.first},
    );
    expect(await core.postOffer(input), isA<Ok<void, IlchonFailure>>());
    expect(core.myOffer.current, isNotNull);
    expect(core.offerSendState.current, isA<OfferSending>());
    await clock.advance(const Duration(seconds: 5));
    expect(core.offerSendState.current, isA<OfferSent>());
    await core.withdrawOffer();
    expect(core.myOffer.current, isNull);
  });

  test('posting with no selected contacts reports zero rooms and keeps the offer', () async {
    for (final contact in core.contacts.current) {
      await core.exclude(contact.peer);
    }
    final input = OfferInput(
      side: Side.sell,
      currency: Currency.krw,
      amount: Money.fromMinor(50000)!,
      feePct: 0,
      methods: {PayMethod.lightning},
    );
    expect(await core.postOffer(input), isA<Ok<void, IlchonFailure>>());
    expect((core.offerSendState.current as OfferSending).pendingRooms, 0);
    expect(core.myOffer.current, isNotNull);
    await clock.advance(const Duration(seconds: 2));
    expect(core.offerSendState.current, isA<OfferSent>());
    await core.include(firstPeer());
    await core.postOffer(input);
    expect((core.offerSendState.current as OfferSending).pendingRooms, 1);
  });

  test('include and exclude change the audience', () async {
    final peer = firstPeer();
    await core.exclude(peer);
    expect(core.audience.current[peer], isFalse);
    await core.include(peer);
    expect(core.audience.current[peer], isTrue);
  });

  test('markDone appends a DoneLine', () async {
    final peer = firstPeer();
    await core.markDone(peer, Money.fromMinor(50000)!);
    expect(core.tradeView(peer).current!.entries.last, isA<DoneLine>());
  });

  test('connect: show, invalid, already, and a new link after about seven seconds', () async {
    await core.startConnect();
    final showing = core.connect.current as ConnectShowing;
    expect(showing.expiresAt.epochMs - clock.now().epochMs, const Duration(minutes: 5).inMilliseconds);

    await core.submitScan('invalid');
    expect((core.connect.current as ConnectFailed).reason, ConnectFailure.invalid);

    await core.submitScan(core.contacts.current.first.peer.hex);
    expect(core.connect.current, isA<ConnectAlready>());

    await core.startConnect();
    await core.submitScan('npub1someonenew');
    expect((core.connect.current as ConnectShowing).scanned, isTrue);
    await clock.advance(const Duration(milliseconds: 1000));
    expect(core.connect.current, isA<ConnectLinking>());
    await clock.advance(const Duration(seconds: 6));
    expect(core.connect.current, isA<ConnectDone>());
    expect(core.contacts.current.length, 6);
  });

  test('openSecretView gives 12 words for the demo pin and wrongPin otherwise', () async {
    final wrong = await core.openSecretView(pin: '0000');
    expect((wrong as Err).error, IlchonFailure.wrongPin);
    expect(await core.openSecretView(pin: demoPin), isA<Ok<void, IlchonFailure>>());
    expect(core.secretWords.current, hasLength(12));
    await core.closeSecretView();
    expect(core.secretWords.current, isNull);
  });

  test('support log and reset work', () async {
    expect((await core.supportLog()).isNotEmpty, isTrue);
    expect(await core.resetAll(), isA<Ok<void, IlchonFailure>>());
  });
}
