@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/src/domain/relationship/relationship.dart' as rel;
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _now = Instant(1800000000000);
const _secretPubkey = 'a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1';
const _otherPubkey = 'b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2';
const _roomHex = 'c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3';
const _offerId = 'd4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4';
const _recordId = 'e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5';
const _code = 'f6f6f6f6f6f6f6f6f6f6f6f6f6f6f6f6';
const _lnAddress = 'satoshi.secret@privwallet.example'; // public-ok
const _chatSecret = 'SECRET_BANK_ACCOUNT_99887766';
const _minorAmt = 154321;
const _satsAmt = 98765;
const _kpRef = 'kp_secret_ref_123456';

String _repeat(String value, int count) => List<String>.filled(count, value).join();

void _expectRedacted(Object value, Iterable<String> secrets) {
  final text = value.toString();
  for (final secret in secrets) {
    expect(text, isNot(contains(secret)), reason: '$value leaked a secret');
  }
}

void main() {
  test('sensitive domain and application models redact their values from toString', () {
    final mnemonic = Mnemonic.fromEntropy(Uint8List.fromList(List.generate(16, (i) => i + 1)));
    _expectRedacted(mnemonic, mnemonic.words);

    final money = Money.fromMinor(_minorAmt)!;
    final sats = Sats.fromInt(_satsAmt)!;
    final myOffer = MyOffer.create(
      id: _offerId,
      side: Side.sell,
      currency: Currency.krw,
      amount: money,
      premium: 1.5,
      methods: {PayMethod.lightning},
      createdAt: _now,
      version: 1,
      postedAt: _now,
    ).offer!;
    final dispatch = AudienceDispatch(
      kind: AudienceDispatchKind.offer,
      noticeNumber: _satsAmt,
      outboxKey: _chatSecret,
      receipt: _lnAddress,
      lost: false,
      published: true,
    );
    final audience = OfferAudienceEntry(
      offerId: _offerId,
      peer: const PeerId(_secretPubkey),
      state: AudienceState.active,
      room: const RoomId(_roomHex),
      last: dispatch,
    );
    final notice = SendOfferNotice(offerId: _offerId, peer: const PeerId(_secretPubkey), room: const RoomId(_roomHex));
    final withdraw = SendWithdrawNotice(
      offerId: _offerId,
      peer: const PeerId(_secretPubkey),
      room: const RoomId(_roomHex),
    );
    final failures = FailureDescriptor(
      code: AppFailureCode.lnurlRange,
      policy: policyFor(AppFailureCode.lnurlRange),
      minSats: 12345,
      maxSats: 67890,
      maxLength: 444,
      waitUntil: _now,
    );
    final items = <Object>[
      money,
      sats,
      myOffer,
      OfferReduced(myOffer),
      ActiveContact(peer: const PeerId(_secretPubkey), name: _chatSecret, createdAt: _now),
      DeletedPeer(peer: const PeerId(_secretPubkey), deletedAt: _now),
      const Stranger(peer: PeerId(_secretPubkey)),
      rel.ConnectShowing(myPayload: _chatSecret, myCodeExpiresAt: _now),
      ConnectScanned(
        myPayload: _chatSecret,
        myCodeExpiresAt: _now,
        peer: const PeerId(_secretPubkey),
        peerCode: _code,
        peerKeyPackageRef: _kpRef,
        scannedAt: _now,
      ),
      rel.ConnectLinking(
        myPayload: _chatSecret,
        myCodeExpiresAt: _now,
        peer: const PeerId(_secretPubkey),
        waitingPeer: true,
      ),
      const rel.ConnectDone(contactId: PeerId(_secretPubkey)),
      const rel.ConnectFailed(reason: ConnectFailureReason.timeout, peer: PeerId(_secretPubkey)),
      ConnectAlreadyLinked(myPayload: _chatSecret, myCodeExpiresAt: _now, peer: const PeerId(_secretPubkey)),
      ChannelState(room: const RoomId(_roomHex), roomSentAtS: _minorAmt),
      AppSettings.defaults().withVerifiedLnAddress(_lnAddress),
      TextRoomEntry(
        id: _recordId,
        contactId: const PeerId(_secretPubkey),
        mine: true,
        at: _now,
        text: _chatSecret,
        amount: money,
      ),
      OfferRefRoomEntry(
        id: _recordId,
        contactId: const PeerId(_secretPubkey),
        mine: true,
        at: _now,
        owner: OfferRefOwner.me,
        offerId: _offerId,
      ),
      DoneRoomEntry.mine(
        id: _recordId,
        contactId: const PeerId(_secretPubkey),
        at: _now,
        amount: money,
        currency: Currency.krw,
        offerId: _offerId,
      ),
      DoneRoomEntry.theirs(
        id: _recordId,
        contactId: const PeerId(_secretPubkey),
        at: _now,
        amount: money,
        currency: Currency.krw,
        offerId: _offerId,
        basisOfferId: _offerId,
      ),
      ChangedRoomEntry(id: _recordId, contactId: const PeerId(_secretPubkey), mine: true, at: _now, offerId: _offerId),
      ScamCheckRoomEntry(
        id: _recordId,
        contactId: const PeerId(_secretPubkey),
        mine: true,
        at: _now,
        gate: _chatSecret,
        answer: _lnAddress,
        cardId: _kpRef,
      ),
      PeerNewerRoomEntry(id: _recordId, contactId: const PeerId(_secretPubkey), mine: false, at: _now),
      TradeCardRef(
        key: _chatSecret,
        messageIndex: 0,
        fromMine: true,
        sendFailed: false,
        requestId: _kpRef,
        method: PayMethod.lightning,
        amountSats: BigInt.from(_satsAmt),
        expiresAtS: _minorAmt,
        mainnet: true,
      ),
      MarkDoneAccepted(OfferReduced(myOffer)),
      audience,
      dispatch,
      notice,
      withdraw,
      CounterpartyOfferSummary(
        id: _offerId,
        side: Side.buy,
        currency: Currency.krw,
        amount: money,
        feePct: 0,
        methods: {PayMethod.onchain},
        createdAt: _now,
      ),
      failures,
      const StorageException(StorageFailure.damaged),
    ];
    for (final item in items) {
      _expectRedacted(item, [
        _secretPubkey,
        _otherPubkey,
        _roomHex,
        _offerId,
        _recordId,
        _code,
        _lnAddress,
        _chatSecret,
        '$_minorAmt',
        '$_satsAmt',
        _kpRef,
        '12345',
        '67890',
        '444',
        '${_now.epochMs}',
      ]);
    }

    final reduced = myOffer.deduct(Money.fromMinor(1)!);
    expect(reduced, isA<OfferReduced>());
    _expectRedacted(reduced, ['$_minorAmt', _offerId, _secretPubkey]);
    _expectRedacted(audience, [_offerId, _secretPubkey, _roomHex]);
    _expectRedacted(SkipOfferDelivery(SkipDeliveryReason.notActiveContact), [_offerId, _secretPubkey]);
    _expectRedacted(
      AudienceDispatch(
        kind: AudienceDispatchKind.withdraw,
        noticeNumber: 1,
        outboxKey: _chatSecret,
        lost: false,
        published: true,
      ),
      [_chatSecret],
    );
  });

  test('support logs scrub all secret classes and relay labels drop URL components', () {
    final mnemonic = Mnemonic.fromEntropy(Uint8List.fromList(List.generate(16, (i) => i + 1)));
    final numbered = [
      for (var index = 0; index < mnemonic.words.length; index++) '${index + 1}. ${mnemonic.words[index]}',
    ].join(' ');
    const relay = 'wss://user:supersecret@1234567890abcdef.relay.example:8443/room?token=xyz#frag'; // public-ok
    const defaultPortRelay =
        'wss://user:supersecret@1234567890abcdef.relay.example:443/room?token=xyz#frag'; // public-ok
    final buffer = SupportLogBuffer();
    final inputs = [
      mnemonic.words.join(' '),
      numbered,
      'nsec1secretvalue',
      'npub1secretvalue',
      'lnbc1secretvalue',
      'bc1q${_repeat('q', 30)}',
      '1A${_repeat('A', 26)}',
      'ilchon:${_repeat('A', 24)}',
      'alice.secret@wallet.example', // public-ok
      _secretPubkey,
      '154,321',
      '98765',
      relay,
    ];
    for (var index = 0; index < inputs.length; index++) {
      buffer.addEvery(SupportLogSource.app, 'private: ', Instant(_now.epochMs + index), detail: inputs[index]);
    }
    final dump = buffer.dump({'relays': relay});
    final lines = buffer.lines().join('\n');
    for (final secret in [
      ...mnemonic.words,
      'nsec1secretvalue',
      'npub1secretvalue',
      'lnbc1secretvalue',
      'bc1q${_repeat('q', 30)}',
      '1A${_repeat('A', 26)}',
      'ilchon:${_repeat('A', 24)}',
      'alice.secret@wallet.example', // public-ok
      _secretPubkey,
      '154,321',
      '98765',
      'user:supersecret',
      '/room?token=xyz#frag',
      'xyz',
    ]) {
      expect(dump, isNot(contains(secret)));
      expect(lines, isNot(contains(secret)));
    }
    expect(relayLabel(relay), 'wss://<hex>.relay.example:8443');
    expect(relayLabel(defaultPortRelay), 'wss://<hex>.relay.example');
    expect(
      formatAllowedSupportEvent(AllowedSupportEvent.unlockFailed, detail: '123456 secret')!.text,
      'unlock failed: other',
    );
    expect(
      formatAllowedSupportEvent(AllowedSupportEvent.storageDamaged, detail: '123456 secret')!.text,
      'damaged: app',
    );
    expect(buffer.lines(), isNot(contains('154,321')));
  });

  test('mnemonic errors and damaged offer records never surface raw input', () async {
    final invalid = List<String>.filled(12, 'SECRET_MNEMONIC_WORD').join(' ');
    expect(() => wordProblems(invalid), returnsNormally);
    expect(() => checksumOk(invalid), returnsNormally);
    expect(() => validate(invalid), returnsNormally);
    expect(() => Mnemonic.parse(invalid), returnsNormally);
    expect(Mnemonic.parse(invalid), isNull);

    final kv = MemorySecureKv();
    final observed = <(String, DamagePolicy)>[];
    const otherPubkey = _otherPubkey;
    await kv.write([Put('of:in:$otherPubkey', Uint8List.fromList(utf8.encode('{"secret":"abandon about 154321"}')))]);
    final store = TypedStore(kv, onDamaged: (key, policy) => observed.add((key, policy)));
    expect(await store.readContactOffer(otherPubkey), isNull);
    expect(observed, [('of:in:$otherPubkey', DamagePolicy.defaultValue)]);
  });

  test('deletes, strangers and excluded peers never receive offer notices', () {
    final offer = MyOffer.create(
      id: _offerId,
      side: Side.sell,
      currency: Currency.krw,
      amount: Money.fromMinor(_minorAmt)!,
      premium: 0,
      methods: {PayMethod.lightning},
      createdAt: _now,
      version: 1,
      postedAt: _now,
    ).offer!;
    final peer = const PeerId(_secretPubkey);
    final activeEntry = OfferAudienceEntry(
      offerId: _offerId,
      peer: peer,
      state: AudienceState.active,
      room: const RoomId(_roomHex),
    );
    for (final status in [AudiencePeerStatus.deleted, AudiencePeerStatus.stranger]) {
      for (final candidate in <MyOffer?>[null, offer]) {
        for (final entry in <OfferAudienceEntry?>[null, activeEntry]) {
          for (final isExcluded in [false, true]) {
            expect(
              planOfferDelivery(
                myOffer: candidate,
                peer: peer,
                peerStatus: status,
                isExcluded: isExcluded,
                usableRoom: const RoomId(_roomHex),
                currentEntry: entry,
              ),
              const SkipOfferDelivery(SkipDeliveryReason.notActiveContact),
            );
          }
        }
      }
    }
    expect(
      planOfferDelivery(
        myOffer: offer,
        peer: peer,
        peerStatus: AudiencePeerStatus.active,
        isExcluded: true,
        usableRoom: const RoomId(_roomHex),
        currentEntry: null,
      ),
      const SkipOfferDelivery(SkipDeliveryReason.excludedAndNotShown),
    );
  });

  test('counterparty mismatches expose no compatibility terms', () {
    final mine = MyOffer.create(
      id: _offerId,
      side: Side.sell,
      currency: Currency.krw,
      amount: Money.fromMinor(_minorAmt)!,
      premium: 0,
      methods: {PayMethod.lightning},
      createdAt: _now,
      version: 1,
      postedAt: _now,
    ).offer!;
    CounterpartyOfferSummary theirs({
      Side side = Side.buy,
      Currency currency = Currency.krw,
      Set<PayMethod> methods = const {PayMethod.lightning},
    }) => CounterpartyOfferSummary(
      id: _recordId,
      side: side,
      currency: currency,
      amount: Money.fromMinor(_satsAmt)!,
      feePct: 0,
      methods: methods,
      createdAt: _now,
    );
    for (final other in [
      theirs(side: Side.sell),
      theirs(currency: Currency.usd),
      theirs(methods: {PayMethod.onchain}),
    ]) {
      final result = evaluateCounterpartyCompatibility(mine, other);
      expect(result.compatible, isFalse);
      expect(result.sharedMethods, isEmpty);
      expect(result.tradableAmount, isNull);
    }
  });
}
