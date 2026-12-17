import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_core/src/domain/wire/codec.dart';
import 'package:ilchon_core/src/domain/wire/messages.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const pin = '482915';
const wordsA = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
const wordsB = 'legal winner thank year wave sausage worth useful legal winner thank yellow';
const wordsC = 'letter advice cage absurd amount doctor acoustic avoid letter advice cage above';

OfferInput offer(int amount, {Side side = Side.sell, Set<PayMethod> methods = const {PayMethod.lightning}}) =>
    OfferInput(side: side, currency: Currency.krw, amount: Money.fromMinor(amount)!, feePct: 2.75, methods: methods);

final class _DelayedListStore implements PrivateRecordStore {
  _DelayedListStore(this.store);

  final PrivateRecordStore store;
  Future<void>? delay;

  @override
  Future<List<RecordCopy>> fetchRecords() async {
    await delay;
    return store.fetchRecords();
  }

  @override
  Future<Uint8List?> fetchRecordsFor(RecordIdentity handle) => store.fetchRecordsFor(handle);

  @override
  Future<RecordIdentity> deriveRecordIdentity(String words) => store.deriveRecordIdentity(words);

  @override
  Future<Set<String>> publishRecords(Uint8List payload, int createdAtS, Set<String> to) =>
      store.publishRecords(payload, createdAtS, to);
}

final class Rig {
  final clock = VirtualClock(const Instant(1800000000000));
  late final relay = MemoryRelay(clock);
  final derivation = FakeIdentityDerivation();
  final vaults = <String, MemoryProfileVault>{};
  final cores = <RealCore>[];

  Future<RealCore> make(String words, {bool restore = false, PrivateRecordStore Function(PeerId)? recordsFor}) async {
    final pk = (await derivation.pubkeyOf(words) as Ok<String, IdentityFailure>).value;
    final vault = vaults.putIfAbsent(words, () => MemoryProfileVault(clock));
    final core = RealCore(
      vault: vault,
      network: relay.endpoint(PeerId(pk)),
      records: recordsFor?.call(PeerId(pk)) ?? relay.records(PeerId(pk)),
      clock: clock,
      entropy: SeededEntropy('core-${cores.length + 41}'),
      identityDerivation: derivation,
    );
    cores.add(core);
    expect(await core.start(lockHeld: true), isA<Ok<void, IlchonFailure>>());
    if (await vault.status() != null) {
      expect(await core.unlock(pin: pin), isA<Ok<void, IlchonFailure>>());
    } else if (restore) {
      expect(await core.checkMnemonic(words), isA<Ok<({bool found}), CoreFailure>>());
      expect(await core.restoreIdentity(words, pin: pin), isA<Ok<void, CoreFailure>>());
    } else {
      expect(await core.createIdentityFromWords(words, pin: pin), isA<Ok<void, CoreFailure>>());
    }
    await settle();
    return core;
  }

  Future<void> settle() async {
    for (var i = 0; i < 15; i++) {
      await clock.pump();
      await relay.flush();
      for (final core in cores) {
        await core.idle;
      }
    }
  }

  Future<void> pair(RealCore a, RealCore b, {bool highFirst = false}) async {
    await a.startConnect();
    await b.startConnect();
    final qa = (a.connect.current as ConnectShowing).payload;
    final qb = (b.connect.current as ConnectShowing).payload;
    if (highFirst) {
      await b.submitScan(qa);
      await a.submitScan(qb);
    } else {
      await a.submitScan(qb);
      await b.submitScan(qa);
    }
    await settle();
    expect(a.contacts.current.map((c) => c.peer), contains(b.me.current!.pubkey));
    expect(b.contacts.current.map((c) => c.peer), contains(a.me.current!.pubkey));
  }

  Future<void> deliverDone(PeerId sender, PeerId recipient, Done done) => relay
      .endpoint(recipient)
      .deliverVerified(
        InboundMessage(
          room: relay.roomFor(sender, recipient),
          sender: sender,
          content: encodeWire(done),
          claimedAtS: clock.now().epochMs ~/ 1000,
          messageId: done.id,
          seq: 0,
        ),
      );

  Future<void> close() async {
    for (final core in cores) {
      await core.dispose();
    }
  }
}

void main() {
  late Rig r;
  setUp(() {
    r = Rig();
  });
  tearDown(() => r.close());

  for (final trigger in ['startup', 'foreground', 'periodic']) {
    test('persists the replaced device state after a $trigger check', () async {
      final initial = await r.make(wordsA);
      final peer = initial.me.current!.pubkey;
      final network = r.relay.endpoint(peer);
      final vault = r.vaults[wordsA]!;
      final lock = MemoryLockStore(vault.kv)..seedSchema(encodeRecord('meta:schema', domainSchema));
      await initial.dispose();

      RealCore open() {
        final core = RealCore(
          vault: vault,
          network: network,
          records: r.relay.records(peer),
          clock: r.clock,
          entropy: SeededEntropy('replaced'),
          identityDerivation: r.derivation,
          storageFormat: ProfileStorageFormat(
            lock: lock,
            config: const BootConfig(build: BuildKind.deploy),
          ),
        );
        r.cores.add(core);
        return core;
      }

      final checks = <Instant>[];
      final created = r.clock.now();
      var replaced = trigger == 'startup';
      network.identityCheck = (since) async {
        checks.add(since);
        return replaced;
      };
      final core = open();
      expect(await core.start(lockHeld: true), const Ok<void, IlchonFailure>(null));
      expect(await core.unlock(pin: pin), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(checks, [created]);
      if (trigger == 'foreground') {
        expect(await core.openSecretView(pin: pin), const Ok<void, IlchonFailure>(null));
        await core.setHidden(true);
        replaced = true;
        await core.setHidden(false);
      } else if (trigger == 'periodic') {
        replaced = true;
        await r.clock.advance(const Duration(minutes: 10));
      }
      await r.settle();
      expect(checks, everyElement(created));
      expect(core.boot.current, CoreBoot.error);
      expect(core.bootFailure, VaultFailure.replaced);
      expect(core.me.current, isNull);
      expect(core.secretWords.current, isNull);
      expect(network.status.myOpen, 0);
      expect(await lock.isReplaced(), isTrue);
      await core.dispose();

      final reopened = open();
      expect(await reopened.start(lockHeld: true), const Err<void, IlchonFailure>(IlchonFailure.notSaved));
      expect(reopened.bootFailure, VaultFailure.replaced);
      expect(await reopened.unlock(pin: pin), const Err<void, IlchonFailure>(IlchonFailure.notSaved));
      expect(await reopened.resetAll(), const Ok<void, IlchonFailure>(null));
      expect(reopened.boot.current, CoreBoot.setup);
      expect(await lock.isReplaced(), isFalse);
    });
  }

  test('a slow remote device check does not block profile work or apply a result after its deadline', () async {
    final initial = await r.make(wordsA);
    final peer = initial.me.current!.pubkey;
    await initial.dispose();
    final response = Completer<bool>();
    r.relay.endpoint(peer).identityCheck = (_) => response.future;
    final core = await r.make(wordsA);
    expect(await core.setRelockDelay(RelockDelay.fifteenMinutes), const Ok<void, IlchonFailure>(null));
    await r.clock.advance(const Duration(seconds: 15));
    response.complete(true);
    await r.settle();
    expect(core.boot.current, CoreBoot.ready);
  });

  test('relock delay defaults to five minutes, publishes a change and survives reopening', () async {
    final core = await r.make(wordsA);
    final delay = core.watchRelockDelay();
    expect(delay.current.duration, const Duration(minutes: 5));
    final changed = expectLater(delay.changes, emits(RelockDelay.fifteenMinutes));

    expect(await core.setRelockDelay(RelockDelay.fifteenMinutes), const Ok<void, IlchonFailure>(null));
    await changed;
    expect(delay.current, RelockDelay.fifteenMinutes);

    await core.dispose();
    final reopened = await r.make(wordsA);
    expect(reopened.watchRelockDelay().current, RelockDelay.fifteenMinutes);
    await reopened.setHidden(true);
    await r.clock.advance(const Duration(minutes: 5));
    expect(reopened.boot.current, CoreBoot.ready);
    await r.clock.advance(const Duration(minutes: 10));
    await reopened.idle;
    expect(reopened.boot.current, CoreBoot.locked);
  });

  for (final invalid in [null, 2, '5']) {
    test('relock delay repairs settings with a missing or invalid field (${jsonEncode(invalid)})', () async {
      final core = await r.make(wordsA);
      final kv = r.vaults[wordsA]!.kv;
      const key = 'pf:settings';
      const settings = {
        'lang': 'en',
        'sort': 'amount',
        'relays': ['wss://example.test'],
        'relayAuto': false,
        'lnAddress': null,
        'currency': 'USD',
        'push': true,
      };
      await core.lock();
      await kv.write([
        Put(key, utf8.encode(jsonEncode({...settings, 'relockMin': ?invalid}))),
      ]);
      expect(await core.unlock(pin: pin), const Ok<void, IlchonFailure>(null));
      expect(core.watchRelockDelay().current, RelockDelay.fiveMinutes);

      expect(await core.setRelockDelay(RelockDelay.fifteenMinutes), const Ok<void, IlchonFailure>(null));
      expect(decodeRecord(key, (await kv.get(key))!), {...settings, 'relockMin': 15});
    });
  }

  test('relock delay applies to the next hidden interval without extending the current one', () async {
    final core = await r.make(wordsA);
    await core.setHidden(true);
    await r.clock.advance(const Duration(minutes: 1));
    expect(await core.setRelockDelay(RelockDelay.fifteenMinutes), const Ok<void, IlchonFailure>(null));
    await r.clock.advance(const Duration(minutes: 4));
    await core.idle;
    expect(core.boot.current, CoreBoot.locked);

    await core.setHidden(false);
    expect(await core.unlock(pin: pin), const Ok<void, IlchonFailure>(null));
    await core.setHidden(true);
    await r.clock.advance(const Duration(minutes: 14));
    expect(core.boot.current, CoreBoot.ready);
    await r.clock.advance(const Duration(minutes: 1));
    await core.idle;
    expect(core.boot.current, CoreBoot.locked);
  });

  test('relock delay stays at the saved value if a write fails', () async {
    final core = await r.make(wordsA);
    final changes = <RelockDelay>[];
    final subscription = core.watchRelockDelay().changes.listen(changes.add);
    addTearDown(subscription.cancel);
    r.vaults[wordsA]!.kv.failNextWrite();

    expect(
      await core.setRelockDelay(RelockDelay.fifteenMinutes),
      const Err<void, IlchonFailure>(IlchonFailure.notSaved),
    );
    expect(core.watchRelockDelay().current, RelockDelay.fiveMinutes);
    expect(changes, isEmpty);
  });

  test('IN-VIEW: an offer changes the screen once despite maintenance and redelivery', () async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    await r.pair(a, b);
    var changes = 0;
    final sub = b.contactOffers.changes.listen((_) => changes++);
    await a.postOffer(offer(100));
    await r.settle();
    expect(changes, 1);
    await r.relay.redeliverLast();
    await r.settle();
    expect(changes, 1);
    await sub.cancel();
  });

  test('IN-QUEUE: each sender admits 1000 pending events and leaves overflow unacknowledged', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final ap = a.me.current!.pubkey;
    final bp = b.me.current!.pubkey;
    final room = r.relay.roomFor(ap, bp);
    final net = r.relay.endpoint(bp);
    final release = r.vaults[wordsB]!.kv.stall();
    final blocking = b.sendChat(ap, '쓰기 대기');
    await r.clock.pump();
    final accepted = <Future<bool>>[];
    for (var i = 0; i < 1001; i++) {
      accepted.add(
        net
            .deliverVerified(
              InboundMessage(
                room: room,
                sender: ap,
                content: '{}',
                claimedAtS: 0,
                messageId: 'queued-$i',
                seq: 1001 - i,
              ),
            )
            .then((_) => true, onError: (Object _) => false),
      );
    }
    final other = net
        .deliverVerified(
          InboundMessage(
            room: room,
            sender: const PeerId('other'),
            content: '{}',
            claimedAtS: 0,
            messageId: 'other',
            seq: 0,
          ),
        )
        .then((_) => true, onError: (Object _) => false);
    release();
    await blocking;
    expect((await Future.wait(accepted)).where((v) => v).length, 1000);
    expect(await other, true);
    await net.deliverVerified(
      InboundMessage(room: room, sender: ap, content: '{}', claimedAtS: 0, messageId: 'queued-1000', seq: 0),
    );
  });

  test('IN-CATCHUP: claimed times order only the current six-second batch and never cross my line', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final ap = a.me.current!.pubkey;
    final bp = b.me.current!.pubkey;
    final net = r.relay.endpoint(bp);
    final room = r.relay.roomFor(ap, bp);
    final ids = <String, String>{};
    Future<void> received(String id, int seconds, {String? event}) => net.deliverVerified(
      InboundMessage(
        room: room,
        sender: ap,
        content: jsonEncode({
          't': 'chat',
          'v': 1,
          'id': ids.putIfAbsent(id, () => ids.length.toRadixString(16).padLeft(32, '0')),
          'text': id,
        }),
        claimedAtS: seconds,
        messageId: event ?? id,
        seq: -seconds,
      ),
    );
    final now = r.clock.now().epochMs ~/ 1000;
    await received('later', now + 100);
    await received('earlier', now + 50);
    expect(b.tradeView(ap).current!.entries.whereType<ChatLine>().map((v) => v.text), ['earlier', 'later']);
    await b.sendChat(ap, '내 경계');
    await received('after-mine', now - 100);
    await r.clock.advance(const Duration(seconds: 6));
    await received('new-batch', now - 200);
    final before = b.tradeView(ap).current!.entries.length;
    var visibleChanges = 0;
    final sub = b.tradeView(ap).changes.listen((_) => visibleChanges++);
    await received('new-batch', now - 200);
    await received('new-batch', now - 200, event: 'same-record-new-event');
    expect(b.tradeView(ap).current!.entries.length, before);
    expect(visibleChanges, 0);
    expect(b.tradeView(ap).current!.entries.whereType<ChatLine>().map((v) => v.text), [
      'earlier',
      'later',
      '내 경계',
      'after-mine',
      'new-batch',
    ]);
    await sub.cancel();
  });

  test('PR-1: hidden core locks automatically and arms again after unlocking', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.openSecretView(pin: pin);
    await a.setHidden(true);
    await r.clock.advance(const Duration(minutes: 5));
    await r.settle();
    expect(a.boot.current, CoreBoot.locked);
    expect(a.secretWords.current, isNull);
    expect(a.me.current, isNull);
    expect(await a.sendChat(b.me.current!.pubkey, '잠김'), const Err<void, IlchonFailure>(IlchonFailure.notSaved));
    await a.setHidden(false);
    await a.unlock(pin: pin);
    expect(a.contacts.current.length, 1);
    await a.setHidden(true);
    await r.clock.advance(const Duration(minutes: 5));
    await r.settle();
    expect(a.boot.current, CoreBoot.locked);
  });

  test('PR-1: returning before hidden deadline cancels automatic locking', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.setHidden(true);
    await r.clock.advance(const Duration(minutes: 4));
    await a.setHidden(false);
    await r.clock.advance(const Duration(minutes: 2));
    await r.settle();
    expect(a.boot.current, CoreBoot.ready);
    expect(await a.sendChat(b.me.current!.pubkey, '복귀'), isA<Ok<void, IlchonFailure>>());
    await r.settle();
    expect(b.tradeView(a.me.current!.pubkey).current!.entries.whereType<ChatLine>().single.text, '복귀');
  });

  test('every secret view checks the PIN, including immediate retries and the vault wait', () async {
    final a = await r.make(wordsA);
    expect(await a.openSecretView(pin: pin), isA<Ok<void, IlchonFailure>>());
    expect(a.secretWords.current!.join(' '), wordsA);
    final attempts = r.vaults[wordsA]!.countedTries;
    await a.closeSecretView();
    expect(a.secretWords.current, isNull);
    for (var i = 0; i < 5; i++) {
      expect(await a.openSecretView(pin: '000000'), const Err<void, IlchonFailure>(IlchonFailure.wrongPin));
      expect(a.secretWords.current, isNull);
    }
    expect(await a.openSecretView(pin: pin), const Err<void, IlchonFailure>(IlchonFailure.pinWait));
    expect(a.secretWords.current, isNull);
    expect(r.vaults[wordsA]!.countedTries, attempts + 5);
    await r.clock.advance(pinWaitAfter(5));
    expect(await a.openSecretView(pin: pin), const Ok<void, IlchonFailure>(null));
    expect(a.secretWords.current!.join(' '), wordsA);
    expect(await a.openSecretView(pin: ''), const Err<void, IlchonFailure>(IlchonFailure.wrongPin));
    expect(a.secretWords.current, isNull);
  });

  test('PR-3: backward clock and lock invalidate closed secret authentication', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.openSecretView(pin: pin);
    final checkedAt = r.clock.now().epochMs;
    r.clock.setWallClock(Instant(checkedAt - 1));
    expect(a.secretWords.current!.join(' '), wordsA);
    await a.closeSecretView();
    expect(await a.openSecretView(pin: ''), const Err<void, IlchonFailure>(IlchonFailure.wrongPin));
    await a.openSecretView(pin: pin);
    await a.lock();
    await a.unlock(pin: pin);
    expect(a.secretWords.current, isNull);
    expect(await a.openSecretView(pin: ''), const Err<void, IlchonFailure>(IlchonFailure.wrongPin));
  });

  test('support log includes only app state and relay connectivity', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final bp = b.me.current!.pubkey;
    await a.renameContact(bp, 'private contact');
    await a.sendChat(bp, 'private message');
    await a.openSecretView(pin: pin);
    expect(await a.supportLog(), 'appState=ready\nopenRelays=1\nnetworkState=open\n');
    await a.lock();
    expect(await a.supportLog(), 'appState=locked\nopenRelays=0\nnetworkState=offline\n');
  });

  for (final reverse in [false, true]) {
    test('first scanner can share the rotated QR until mutual proof (reverse: $reverse)', () async {
      final first = await r.make(reverse ? wordsB : wordsA);
      final second = await r.make(reverse ? wordsA : wordsB);
      await first.startConnect();
      await second.startConnect();
      final initial = first.connect.current as ConnectShowing;
      expect(initial.scanned, isFalse);
      await first.submitScan((second.connect.current as ConnectShowing).payload);
      await r.settle();
      final waiting = first.connect.current as ConnectShowing;
      expect(waiting.scanned, isTrue);
      expect(waiting.payload, initial.payload);
      expect(waiting.expiresAt, initial.expiresAt);
      expect(first.contacts.current, isEmpty);
      await r.clock.advance(const Duration(seconds: 30));
      await r.settle();
      final rotated = first.connect.current as ConnectShowing;
      expect(rotated.scanned, isTrue);
      expect(rotated.payload, isNot(initial.payload));
      await second.submitScan(rotated.payload);
      await r.settle();
      expect((first.connect.current as ConnectDone).contact.peer, second.me.current!.pubkey);
      expect((second.connect.current as ConnectDone).contact.peer, first.me.current!.pubkey);
    });
  }

  test('a scan without a displayed local code falls back to linking', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await b.startConnect();
    await a.submitScan((b.connect.current as ConnectShowing).payload);
    expect(a.connect.current, isA<ConnectLinking>());
  });

  test('a one-sided scan times out while the QR is on show', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await a.startConnect();
    await b.startConnect();
    await a.submitScan((b.connect.current as ConnectShowing).payload);
    await r.clock.runUntil(() => a.connect.current is ConnectFailed, limit: const Duration(seconds: 125));
    await r.settle();
    expect((a.connect.current as ConnectFailed).reason, ConnectFailure.timeout);
    expect(a.contacts.current, isEmpty);
  });

  test('failure to open a room replaces the scanned QR with a network error', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    final low = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? a : b;
    final high = identical(low, a) ? b : a;
    await low.startConnect();
    await high.startConnect();
    r.relay.endpoint(low.me.current!.pubkey).openFailure = NetFailure.offline;
    await low.submitScan((high.connect.current as ConnectShowing).payload);
    expect((low.connect.current as ConnectFailed).reason, ConnectFailure.network);
  });

  test('adding a contact during an offer requires opt-in before any delivery', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    final bp = b.me.current!.pubkey;
    await a.postOffer(offer(100));
    final id = a.myOffer.current!.offer.id;
    await r.pair(a, b);
    expect(a.audience.current[bp], isFalse);
    expect(await r.vaults[wordsA]!.kv.get('of:aud:$id:${bp.hex}'), isNull);
    expect(r.relay.sent.where((m) => m.peer == bp && m.type == 'offer'), isEmpty);
    expect(b.contactOffers.current, isEmpty);
    expect(await a.include(bp), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(a.audience.current[bp], isTrue);
    expect(b.contactOffers.current.single.offer.id, id);
  });

  test('R1: mutual scan, published offer, chat, explicit trade and completion', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    final transitions = <Type>[];
    final sub = a.connect.changes.listen((v) => transitions.add(v.runtimeType));
    await r.pair(a, b);
    expect(transitions, containsAllInOrder([ConnectShowing, ConnectShowing, ConnectDone]));
    expect(a.audience.current[b.me.current!.pubkey], isTrue);
    final sendStates = <Type>[];
    final sendSub = a.offerSendState.changes.listen((v) => sendStates.add(v.runtimeType));
    await a.postOffer(offer(100));
    await r.settle();
    expect(b.contactOffers.current.single.offer.amount.minor, 100);
    expect(sendStates, containsAllInOrder([OfferSending, OfferSent]));
    final ap = a.me.current!.pubkey;
    final bp = b.me.current!.pubkey;
    await b.openTrade(ap, offerId: b.contactOffers.current.single.offer.id);
    await b.sendChat(ap, '거래할게요');
    await r.settle();
    expect(a.tradeView(bp).current!.entries.whereType<ChatLine>().single.text, '거래할게요');
    expect(await b.markDone(ap, Money.fromMinor(40)!), isA<Ok<void, IlchonFailure>>());
    expect(await a.markDone(bp, Money.fromMinor(40)!), isA<Ok<void, IlchonFailure>>());
    await r.settle();
    expect(a.myOffer.current!.offer.amount.minor, 60);
    expect(b.tradeView(ap).current!.entries.whereType<DoneLine>().length, 2);
    await sub.cancel();
    await sendSub.cancel();
  });

  test('the same room keeps completion history while a new offer starts with no marks', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final ap = a.me.current!.pubkey;
    final bp = b.me.current!.pubkey;
    final sellerRoom = a.tradeView(bp);
    final buyerRoom = b.tradeView(ap);
    final rooms = [sellerRoom, buyerRoom];

    Iterable<DoneLine> history(ViewStream<TradeView?> room) => room.current!.entries.whereType<DoneLine>();
    Iterable<int> currentMarks(ViewStream<TradeView?> room) =>
        history(room).where((line) => line.isForCurrentTrade).map((line) => line.amount.minor);

    await a.postOffer(offer(100));
    await r.settle();
    final first = b.contactOffers.current.single.offer.id;
    await b.openTrade(ap, offerId: first);
    expect(await a.markDone(bp, Money.fromMinor(10)!), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(await b.markDone(ap, Money.fromMinor(10)!), const Ok<void, IlchonFailure>(null));
    await r.settle();
    for (final room in rooms) {
      expect(currentMarks(room), [10, 10]);
    }

    await a.postOffer(offer(110));
    await r.settle();
    expect(b.contactOffers.current.single.offer.id, first);
    for (final room in rooms) {
      expect(currentMarks(room), [10, 10]);
    }

    await a.withdrawOffer();
    await r.settle();
    await a.postOffer(offer(120));
    await r.settle();
    final second = b.contactOffers.current.single.offer.id;
    expect(second, isNot(first));
    await b.openTrade(ap, offerId: second);
    for (final room in rooms) {
      expect(history(room).map((line) => line.amount.minor), [10, 10]);
      expect(currentMarks(room), isEmpty);
    }

    expect(await a.markDone(bp, Money.fromMinor(20)!), const Ok<void, IlchonFailure>(null));
    await r.settle();
    expect(currentMarks(buyerRoom), [20]);
    expect(await b.markDone(ap, Money.fromMinor(20)!), const Ok<void, IlchonFailure>(null));
    await r.settle();
    for (final room in rooms) {
      expect(currentMarks(room), [20, 20]);
    }
  });

  group('completion membership', () {
    late RealCore seller, buyer;
    late PeerId sellerPeer, buyerPeer;

    setUp(() async {
      seller = await r.make(wordsA);
      buyer = await r.make(wordsB);
      await r.pair(seller, buyer);
      sellerPeer = seller.me.current!.pubkey;
      buyerPeer = buyer.me.current!.pubkey;
    });

    Future<String> openSellerOffer() async {
      expect(await seller.postOffer(offer(100)), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final id = buyer.contactOffers.current.single.offer.id;
      expect(await buyer.openTrade(sellerPeer, offerId: id), const Ok<void, CoreFailure>(null));
      return id;
    }

    test('a pending mark blocks another deduction until a matching confirmation arrives', () async {
      final id = await openSellerOffer();
      final amount = Money.fromMinor(30)!;
      const rejected = Err<void, IlchonFailure>(IlchonFailure.invalidAmount);
      final first = seller.markDone(buyerPeer, amount);
      final duplicate = seller.markDone(buyerPeer, amount);
      expect(await first, const Ok<void, IlchonFailure>(null));
      expect(await duplicate, rejected);
      await r.settle();
      expect(seller.myOffer.current!.offer.amount.minor, 70);
      expect(buyer.tradeView(sellerPeer).current!.entries.whereType<DoneLine>(), hasLength(1));

      await r.deliverDone(
        buyerPeer,
        sellerPeer,
        Done(id: '1' * 32, offerId: id, amountMinor: 20, currency: Currency.krw),
      );
      await r.deliverDone(
        buyerPeer,
        sellerPeer,
        Done(id: '2' * 32, offerId: id, amountMinor: 30, currency: Currency.usd),
      );
      expect(await seller.markDone(buyerPeer, Money.fromMinor(10)!), rejected);
      expect(seller.myOffer.current!.offer.amount.minor, 70);

      expect(await buyer.markDone(sellerPeer, amount), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(await seller.markDone(buyerPeer, amount), const Ok<void, IlchonFailure>(null));
      expect(await seller.markDone(buyerPeer, amount), rejected);
      expect(seller.myOffer.current!.offer.amount.minor, 40);
    });

    test('peer-first marks pair once and cannot extend the remaining amount in the next round', () async {
      await openSellerOffer();
      final amount = Money.fromMinor(60)!;
      const rejected = Err<void, IlchonFailure>(IlchonFailure.invalidAmount);
      expect(await buyer.markDone(sellerPeer, amount), const Ok<void, IlchonFailure>(null));
      expect(await buyer.markDone(sellerPeer, amount), rejected);
      await r.settle();
      expect(await seller.markDone(buyerPeer, amount), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(await buyer.markDone(sellerPeer, amount), rejected);
      final rest = Money.fromMinor(40)!;
      expect(await buyer.markDone(sellerPeer, rest), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(await seller.markDone(buyerPeer, rest), const Ok<void, IlchonFailure>(null));
      expect(seller.myOffer.current, isNull);
    });

    test('a confirmation before the latest selection cannot clear a new pending mark', () async {
      final id = await openSellerOffer();
      await buyer.postOffer(offer(90, side: Side.buy));
      await r.settle();
      final amount = Money.fromMinor(30)!;
      expect(await seller.markDone(buyerPeer, amount), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(await buyer.openTrade(sellerPeer, offerId: id), const Ok<void, CoreFailure>(null));
      expect(await buyer.markDone(sellerPeer, amount), const Ok<void, IlchonFailure>(null));
      expect(await buyer.markDone(sellerPeer, amount), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));
    });

    test('TR-NEW-9: a peer mark in a different currency stays in history outside the trade', () async {
      final offerId = await openSellerOffer();
      await r.deliverDone(
        sellerPeer,
        buyerPeer,
        Done(id: '1' * 32, offerId: offerId, amountMinor: 30, currency: Currency.usd),
      );
      expect(await seller.markDone(buyerPeer, Money.fromMinor(30)!), const Ok<void, IlchonFailure>(null));
      await r.settle();

      final lines = buyer.tradeView(sellerPeer).current!.entries.whereType<DoneLine>();
      expect(lines.map((line) => (line.currency, line.isForCurrentTrade)), [
        (Currency.usd, false),
        (Currency.krw, true),
      ]);
    });

    test('a peer mark received before its offer stays outside the trade after opening that offer', () async {
      r.relay.delayDelivery = true;
      expect(await seller.postOffer(offer(100)), const Ok<void, IlchonFailure>(null));
      final offerId = seller.myOffer.current!.offer.id;
      expect(buyer.contactOffers.current, isEmpty);

      final room = buyer.tradeView(sellerPeer);
      await r.deliverDone(
        sellerPeer,
        buyerPeer,
        Done(id: '1' * 32, offerId: offerId, amountMinor: 30, currency: Currency.krw),
      );
      final early = room.current!.entries.whereType<DoneLine>().single;
      expect(early.isForCurrentTrade, isFalse);

      r.relay.delayDelivery = false;
      await r.settle();
      expect(buyer.contactOffers.current.single.offer.id, offerId);
      expect(await buyer.openTrade(sellerPeer, offerId: offerId), const Ok<void, CoreFailure>(null));
      expect(await buyer.markDone(sellerPeer, Money.fromMinor(30)!), const Ok<void, IlchonFailure>(null));
      expect(
        await buyer.markDone(sellerPeer, Money.fromMinor(30)!),
        const Err<void, IlchonFailure>(IlchonFailure.invalidAmount),
      );

      final lines = room.current!.entries.whereType<DoneLine>();
      expect(lines.map((line) => (line.id == early.id, line.mine, line.isForCurrentTrade)), [
        (true, false, false),
        (false, true, true),
      ]);
    });

    test('TR-NEW-12: only my mark belongs when the peer marked the previously selected offer', () async {
      expect(await buyer.postOffer(offer(90, side: Side.buy)), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final buyOfferId = seller.contactOffers.current.single.offer.id;
      expect(await seller.openTrade(buyerPeer, offerId: buyOfferId), const Ok<void, CoreFailure>(null));
      expect(await seller.markDone(buyerPeer, Money.fromMinor(10)!), const Ok<void, IlchonFailure>(null));
      await r.settle();
      final room = buyer.tradeView(sellerPeer);
      expect(room.current!.entries.whereType<DoneLine>().single.isForCurrentTrade, isTrue);

      await openSellerOffer();
      expect(await buyer.markDone(sellerPeer, Money.fromMinor(20)!), const Ok<void, IlchonFailure>(null));

      final lines = room.current!.entries.whereType<DoneLine>();
      expect(lines.map((line) => (line.mine, line.amount.minor, line.isForCurrentTrade)), [
        (false, 10, false),
        (true, 20, true),
      ]);
      expect(buyer.myOffer.current!.offer.amount.minor, 90);
    });

    test('TR-NEW-2: the buyer keeps the peer mark current after full completion withdraws the offer', () async {
      await openSellerOffer();
      final room = buyer.tradeView(sellerPeer);
      final fullAmount = Money.fromMinor(100)!;
      expect(await seller.markDone(buyerPeer, fullAmount), const Ok<void, IlchonFailure>(null));
      await r.settle();

      expect(buyer.contactOffers.current, isEmpty);
      expect(room.current!.theirOffer, isNull);
      final peerMark = room.current!.entries.whereType<DoneLine>().single;
      expect((peerMark.mine, peerMark.amount.minor, peerMark.isForCurrentTrade), (false, 100, true));
      expect(await buyer.markDone(sellerPeer, fullAmount), const Ok<void, IlchonFailure>(null));
      expect(room.current!.entries.whereType<DoneLine>().map((line) => (line.mine, line.isForCurrentTrade)), [
        (false, true),
        (true, true),
      ]);
    });

    test('both marks stay in the seller’s history when full completion removes the only basis', () async {
      await openSellerOffer();
      final room = seller.tradeView(buyerPeer);
      final fullAmount = Money.fromMinor(100)!;
      expect(await buyer.markDone(sellerPeer, fullAmount), const Ok<void, IlchonFailure>(null));
      await r.settle();
      expect(room.current!.entries.whereType<DoneLine>().single.isForCurrentTrade, isTrue);

      expect(await seller.markDone(buyerPeer, fullAmount), const Ok<void, IlchonFailure>(null));

      expect(seller.myOffer.current, isNull);
      expect(room.current!.myOffer, isNull);
      expect(
        room.current!.entries.whereType<DoneLine>().map(
          (line) => (line.mine, line.amount.minor, line.isForCurrentTrade),
        ),
        [(false, 100, false), (true, 100, false)],
      );
      expect(await seller.markDone(buyerPeer, fullAmount), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));
    });
  });

  test('mutual registration finishes while a recovery-list read is slow', () async {
    late _DelayedListStore listsA, listsB;
    final a = await r.make(wordsA, recordsFor: (peer) => listsA = _DelayedListStore(r.relay.records(peer)));
    final b = await r.make(wordsB, recordsFor: (peer) => listsB = _DelayedListStore(r.relay.records(peer)));
    final highLists = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) > 0 ? listsA : listsB;
    await a.startConnect();
    await b.startConnect();
    final codeA = (a.connect.current as ConnectShowing).payload;
    final codeB = (b.connect.current as ConnectShowing).payload;
    await a.submitScan(codeB);
    await b.submitScan(codeA);

    final release = Completer<void>();
    highLists.delay = release.future;
    final delivery = <Future<void>>[];
    try {
      for (var turn = 0; turn < 12; turn++) {
        delivery.add(r.relay.flush());
        await r.clock.pump();
      }
      expect(a.connect.current, isA<ConnectDone>());
      expect(b.connect.current, isA<ConnectDone>());
    } finally {
      release.complete();
      await Future.wait(delivery);
    }
  });

  test('restart recovers an accepted QR invite after saving its room fails', () async {
    final first = await r.make(wordsA);
    final second = await r.make(wordsB);
    final firstIsLower = first.me.current!.pubkey.hex.compareTo(second.me.current!.pubkey.hex) < 0;
    final lower = firstIsLower ? first : second;
    var upper = firstIsLower ? second : first;
    final upperWords = firstIsLower ? wordsB : wordsA;
    final lowerPeer = lower.me.current!.pubkey;
    final upperPeer = upper.me.current!.pubkey;
    await lower.startConnect();
    await upper.startConnect();
    final lowerQr = (lower.connect.current as ConnectShowing).payload;
    final upperQr = (upper.connect.current as ConnectShowing).payload;
    await upper.submitScan(lowerQr);
    final net = r.relay.endpoint(upperPeer);
    net.afterAccept = () {
      net.afterAccept = null;
      r.vaults[upperWords]!.kv.failNextWrite();
    };
    await lower.submitScan(upperQr);
    await r.relay.flush();
    await upper.idle;
    final saved = jsonDecode(utf8.decode((await r.vaults[upperWords]!.kv.get('rel:scan:${lowerPeer.hex}'))!)) as Map;
    expect(saved['acceptInvite'], isA<String>());
    expect(saved['groupId'], isNull);
    await upper.dispose();
    net.acceptFailure = NetFailure.storageUnavailable;
    r.relay.deliveryHeldFor.add(upperPeer);
    upper = await r.make(upperWords);
    expect(upper.contacts.current.map((c) => c.peer), isNot(contains(lowerPeer)));
    expect((await net.rooms()).where((room) => room.peer == lowerPeer), hasLength(1));
    r.relay.deliveryHeldFor.remove(upperPeer);
    final delivery = r.relay.flush();
    await r.clock.pump();
    net.acceptFailure = null;
    await upper.reconnect();
    await delivery;
    await r.settle();
    expect(upper.contacts.current.map((c) => c.peer), contains(lowerPeer));
    expect(lower.contacts.current.map((c) => c.peer), contains(upperPeer));
    expect((await net.rooms()).where((room) => room.peer == lowerPeer), hasLength(1));
  });

  for (final expired in [true, false]) {
    test('pending QR acceptance is cleared when ${expired ? "expired" : "rejected"}', () async {
      final first = await r.make(wordsA);
      final second = await r.make(wordsB);
      final firstIsLower = first.me.current!.pubkey.hex.compareTo(second.me.current!.pubkey.hex) < 0;
      final lower = firstIsLower ? first : second;
      var upper = firstIsLower ? second : first;
      final upperWords = firstIsLower ? wordsB : wordsA;
      final lowerPeer = lower.me.current!.pubkey;
      final upperPeer = upper.me.current!.pubkey;
      await lower.startConnect();
      await upper.startConnect();
      final lowerQr = (lower.connect.current as ConnectShowing).payload;
      final upperQr = (upper.connect.current as ConnectShowing).payload;
      await upper.submitScan(lowerQr);
      final net = r.relay.endpoint(upperPeer);
      net.afterAccept = () {
        net.afterAccept = null;
        r.vaults[upperWords]!.kv.failNextWrite();
      };
      await lower.submitScan(upperQr);
      await r.relay.flush();
      await upper.idle;
      final saved = jsonDecode(utf8.decode((await r.vaults[upperWords]!.kv.get('rel:scan:${lowerPeer.hex}'))!)) as Map;
      expect(saved['acceptInvite'], isA<String>());
      await upper.dispose();
      if (expired) {
        r.clock.setWallClock(Instant(r.clock.now().epochMs + 121000));
      } else {
        net.acceptFailure = NetFailure.inviteExpired;
      }
      upper = await r.make(upperWords);
      expect(upper.contacts.current.map((c) => c.peer), isNot(contains(lowerPeer)));
      expect((await net.rooms()).where((room) => room.peer == lowerPeer), isEmpty);
    });
  }

  test('restart restores contacts, exclusion, offers and history from the same vault', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final bp = b.me.current!.pubkey;
    await a.postOffer(offer(100));
    await a.sendChat(bp, '보존');
    await r.settle();
    await a.dispose();
    a = await r.make(wordsA);
    expect(a.contacts.current.single.peer, bp);
    expect(a.myOffer.current!.offer.amount.minor, 100);
    expect(a.tradeView(bp).current!.entries.whereType<ChatLine>().single.text, '보존');
    await a.exclude(bp);
    await r.settle();
    await a.dispose();
    a = await r.make(wordsA);
    expect(a.audience.current[bp], false);
    expect(b.contactOffers.current, isEmpty);
  });

  for (final health in [RoomHealth.missing, RoomHealth.unreadable]) {
    for (final eraseA in [false, true]) {
      test('R6: $health on ${eraseA ? 'A' : 'B'} reopens without rescanning or a visible history line', () async {
        final a = await r.make(wordsA);
        final b = await r.make(wordsB);
        await r.pair(a, b);
        await a.postOffer(offer(100));
        await r.settle();
        final before = r.relay.roomFor(a.me.current!.pubkey, b.me.current!.pubkey);
        r.relay.endpoint((eraseA ? a : b).me.current!.pubkey).loseRoom(before, health: health);
        await r.settle();
        await r.clock.advance(const Duration(seconds: 16));
        await r.settle();
        expect(r.relay.roomFor(a.me.current!.pubkey, b.me.current!.pubkey), isNot(before));
        expect(b.contactOffers.current.single.offer.amount.minor, 100);
        expect(b.contacts.current.single.channel, ChannelView.open);
        expect(b.tradeView(a.me.current!.pubkey).current!.entries, isEmpty);
      });
    }
  }

  test('R7: reset and words restore every contact excluded; only selected B gets a new offer', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    final c = await r.make(wordsC);
    await r.pair(a, b);
    await r.pair(a, c);
    await r.settle();
    expect(await a.openSecretView(pin: pin), isA<Ok<void, IlchonFailure>>());
    expect(a.secretWords.current!.join(' '), wordsA);
    await a.resetAll();
    await a.dispose();
    a = await r.make(wordsA, restore: true);
    await r.settle();
    expect(a.contacts.current.length, 2);
    expect(a.audience.current.values, everyElement(false));
    final offset = r.relay.sent.length;
    await a.postOffer(offer(43219));
    await r.settle();
    expect(r.relay.sent.skip(offset).where((m) => m.sender == a.me.current!.pubkey && m.type == 'offer'), isEmpty);
    await a.include(b.me.current!.pubkey);
    await a.postOffer(offer(43220));
    await r.settle();
    expect(b.contactOffers.current.single.offer.amount.minor, 43220);
    expect(c.contactOffers.current, isEmpty);
  });

  test('reopening replicates a lone current backup to an empty responding server', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final peer = a.me.current!.pubkey;
    final list = r.relay.records(peer);
    final copy = (await list.fetchRecords()).firstWhere((copy) => copy.body != null);
    final another = (await list.fetchRecords()).firstWhere((other) => other.url != copy.url).url;
    final unreachable = (await list.fetchRecords()).firstWhere((other) => ![copy.url, another].contains(other.url)).url;
    await a.dispose();
    r.relay.replaceRecordCopies(peer, [
      copy,
      RecordCopy(url: another, answered: true),
      RecordCopy(url: unreachable, answered: false),
    ]);
    a = await r.make(wordsA);

    expect(a.contacts.current.single.peer, b.me.current!.pubkey);
    final saved = await list.fetchRecords();
    expect(saved.map((entry) => entry.url), unorderedEquals([copy.url, another]));
    expect(saved.map((entry) => entry.body), everyElement(copy.body));
    expect(saved.map((entry) => entry.createdAtS), everyElement(greaterThan(copy.createdAtS!)));
  });

  test('offline offer edits coalesce and excluded contacts receive no offer or withdraw', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final bp = b.me.current!.pubkey;
    r.relay.endpoint(a.me.current!.pubkey).setOnline(false);
    await a.postOffer(offer(100));
    await a.postOffer(offer(43219));
    await a.exclude(bp);
    final offset = r.relay.sent.length;
    r.relay.endpoint(a.me.current!.pubkey).setOnline(true);
    await r.settle();
    expect(r.relay.sent.skip(offset).where((m) => m.type == 'offer' || m.type == 'withdraw'), isEmpty);
    expect(b.contactOffers.current, isEmpty);
  });

  test('completion and deduction roll back together on storage failure', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.postOffer(offer(100));
    await r.settle();
    r.vaults[wordsA]!.kv.failNextWrite(afterOps: 1);
    expect(
      await a.markDone(b.me.current!.pubkey, Money.fromMinor(40)!),
      const Err<void, IlchonFailure>(IlchonFailure.notSaved),
    );
    expect(a.myOffer.current!.offer.amount.minor, 100);
    expect(a.tradeView(b.me.current!.pubkey).current!.entries.whereType<DoneLine>(), isEmpty);
  });

  test('a saved completion succeeds and is delivered once after the handoff write fails', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.postOffer(offer(100));
    await r.settle();
    final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
    final failHandoff = a.myOffer.changes.take(1).listen((_) => r.vaults[wordsA]!.kv.failNextWrite());
    addTearDown(failHandoff.cancel);

    expect(await a.markDone(to, Money.fromMinor(40)!), const Ok<void, IlchonFailure>(null));
    expect(a.myOffer.current!.offer.amount.minor, 60);
    expect(a.tradeView(to).current!.entries.whereType<DoneLine>(), hasLength(1));

    await r.clock.advance(const Duration(seconds: 2));
    await r.settle();
    expect(b.tradeView(from).current!.entries.whereType<DoneLine>().single.amount.minor, 40);
    expect(r.relay.sent.where((tx) => tx.sender == from && tx.type == 'done'), hasLength(1));
    expect(a.myOffer.current!.offer.amount.minor, 60);
  });

  test('a damaged offer sequence continues after the last advertised number when the clock moves back', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.postOffer(offer(100));
    await r.settle();
    await a.withdrawOffer();
    await r.settle();
    final kv = r.vaults[wordsA]!.kv;
    final last = decodeRecord('of:seq', (await kv.get('of:seq'))!)! as int;
    await a.dispose();
    kv.damage('of:seq');
    r.clock.setWallClock(Instant(r.clock.now().epochMs - const Duration(hours: 1).inMilliseconds));

    a = await r.make(wordsA);
    expect(await a.postOffer(offer(200)), const Ok<void, IlchonFailure>(null));
    await r.settle();
    final notice = b.contactOffers.current.single.offer;
    expect(notice.amount.minor, 200);
    expect(notice.n, last + 1);
  });

  for (final handed in [false, true]) {
    test('storage damage excludes the audience and withdraws only with handoff evidence ($handed)', () async {
      var a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
      final net = r.relay.endpoint(from);
      net.setOnline(handed);
      await a.postOffer(offer(100));
      await r.settle();
      expect(b.contactOffers.current, hasLength(handed ? 1 : 0));
      final id = a.myOffer.current!.offer.id;
      final key = 'of:aud:$id:${to.hex}';
      final kv = r.vaults[wordsA]!.kv;
      expect(await kv.get(key), isNotNull);
      await a.dispose();
      kv.damage(key);
      final before = r.relay.sent.length;
      net.setOnline(true);

      a = await r.make(wordsA);
      expect(a.audience.current[to], isFalse);
      expect(b.contactOffers.current, isEmpty);
      expect(decodeRecord('of:ex:${to.hex}', (await kv.get('of:ex:${to.hex}'))!), isTrue);
      final restored = decodeRecord(key, (await kv.get(key))!)! as Map<String, Object?>;
      expect(restored['state'], 'revoked');
      expect(restored['handedN'], handed ? isNotNull : isNull);
      await a.editOffer(offer(200));
      await a.postOffer(offer(300, side: Side.buy));
      await a.dispose();
      a = await r.make(wordsA);
      expect(a.audience.current[to], isFalse);
      expect(
        r.relay.sent.skip(before).where((tx) => tx.sender == from && tx.peer == to).map((tx) => tx.type),
        handed ? ['withdraw'] : isEmpty,
      );
      expect(b.contactOffers.current, isEmpty);

      await a.include(to);
      await r.settle();
      expect(b.contactOffers.current.single.offer.amount.minor, 300);
    });
  }

  for (final opensRoom in [true, false]) {
    test('storage damage preserves the channel movement limits and pin ($opensRoom)', () async {
      final a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      final aIsLow = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0;
      final ownerIsA = opensRoom == aIsLow;
      final owner = ownerIsA ? a : b;
      final friend = ownerIsA ? b : a;
      final me = owner.me.current!.pubkey, other = friend.me.current!.pubkey;
      final key = 'ch:${other.hex}';
      final words = ownerIsA ? wordsA : wordsB;
      final kv = r.vaults[words]!.kv;
      final net = r.relay.endpoint(me);
      final attempts = net.openAttempts.length;
      final now = r.clock.now().epochMs;
      final pinUntil = now + const Duration(days: 7).inMilliseconds;
      await owner.dispose();
      kv.damage(key);

      var reopened = await r.make(words);
      expect(decodeRecord(key, (await kv.get(key))!), {
        'moves': [now, now],
        'answered': [now, now],
        'pinnedUntil': pinUntil,
      });
      expect(reopened.contacts.current.single.channel, ChannelView.reopening);
      expect(net.openAttempts, hasLength(attempts));
      final invite = r.relay.injectInvite(other, me);
      await r.settle();
      expect((await net.rooms()).map((room) => room.id), isNot(contains(invite.room)));
      expect(net.openAttempts, hasLength(attempts));

      await reopened.dispose();
      r.clock.setWallClock(Instant(now + const Duration(hours: 25).inMilliseconds));
      reopened = await r.make(words);
      expect(net.openAttempts.length, greaterThan(attempts));
      final recovered = decodeRecord(key, (await kv.get(key))!)! as Map<String, Object?>;
      expect(recovered['pinnedUntil'], pinUntil);
    });
  }

  test('at-least-once duplicates and reordered notices preserve only the newest offer', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    r.relay.delayDelivery = true;
    await a.postOffer(offer(100));
    await a.postOffer(offer(200));
    r.relay.delayDelivery = false;
    await r.relay.flush(reverse: true, duplicate: true);
    await r.settle();
    expect(b.contactOffers.current.single.offer.amount.minor, 200);
    await a.sendChat(b.me.current!.pubkey, '한 번');
    await r.settle();
    await r.relay.redeliverLast();
    await r.settle();
    expect(b.tradeView(a.me.current!.pubkey).current!.entries.whereType<ChatLine>().length, 1);
  });

  test('one scan cannot create a contact; persisted proof completes after a restart', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await a.startConnect();
    await b.startConnect();
    final qa = (a.connect.current as ConnectShowing).payload;
    final qb = (b.connect.current as ConnectShowing).payload;
    await a.submitScan(qb);
    await r.settle();
    expect(a.contacts.current, isEmpty);
    expect(b.contacts.current, isEmpty);
    await a.dispose();
    a = await r.make(wordsA);
    await b.submitScan(qa);
    await r.settle();
    expect(a.contacts.current.single.peer, b.me.current!.pubkey);
    expect(b.contacts.current.single.peer, a.me.current!.pubkey);
  });

  test('a received offer needs explicit local trade selection before completion', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.postOffer(offer(100));
    await r.settle();
    final offset = r.relay.sent.length;
    expect(
      await b.markDone(a.me.current!.pubkey, Money.fromMinor(10)!),
      const Err<void, IlchonFailure>(IlchonFailure.invalidAmount),
    );
    expect(r.relay.sent.length, offset);
  });

  test('handoff is not publication, and deleting recalls every unsent key without withdrawing', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    r.relay.holdPublishing = true;
    final bp = b.me.current!.pubkey;
    await a.postOffer(offer(100));
    await a.sendChat(bp, '지우기 전');
    expect(a.offerSendState.current, isA<OfferSending>());
    expect(await a.markDone(bp, Money.fromMinor(10)!), isA<Ok<void, IlchonFailure>>());
    final offset = r.relay.sent.length;
    await a.deleteContact(bp);
    expect(r.relay.endpoint(a.me.current!.pubkey).recalled.single.length, 4);
    r.relay.holdPublishing = false;
    await r.settle();
    expect(r.relay.sent.skip(offset).where((m) => m.sender == a.me.current!.pubkey), isEmpty);
    expect(b.contactOffers.current, isEmpty);
    expect(await a.sendChat(bp, '금지'), const Err<void, IlchonFailure>(IlchonFailure.noContact));
  });

  test('failed text stays failed until explicit retry and keeps its record id', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final bp = b.me.current!.pubkey;
    final net = r.relay.endpoint(a.me.current!.pubkey);
    net.setOnline(false);
    await a.sendChat(bp, '재시도');
    final line = a.tradeView(bp).current!.entries.whereType<ChatLine>().single;
    expect(line.delivery, Delivery.failed);
    net.setOnline(true);
    await r.settle();
    expect(b.tradeView(a.me.current!.pubkey).current!.entries, isEmpty);
    await a.retryChat(bp, line.id);
    await r.settle();
    expect(a.tradeView(bp).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sent);
    expect(b.tradeView(a.me.current!.pubkey).current!.entries.whereType<ChatLine>().single.id, line.id);
  });

  test('chat before the room route opens fails until the user retries', () async {
    final a = await r.make(wordsA), b = await r.make(wordsB);
    await r.pair(a, b);
    final me = a.me.current!.pubkey, peer = b.me.current!.pubkey;
    final room = r.relay.roomFor(me, peer), net = r.relay.endpoint(me);
    await a.lock();
    net.setRoomRouteOpen(room, false);
    await a.unlock(pin: pin);
    expect(net.status.myOpen, greaterThan(0));
    await a.sendChat(peer, '경로 닫힘');
    ChatLine line() => a.tradeView(peer).current!.entries.whereType<ChatLine>().single;
    final id = line().id;
    expect(line().delivery, Delivery.failed);
    net.setRoomRouteOpen(room, true);
    await r.settle();
    expect(line().delivery, Delivery.failed);
    expect(net.handed.where((tx) => tx.type == 'chat'), isEmpty);
    expect(b.tradeView(me).current!.entries.whereType<ChatLine>(), isEmpty);
    await a.retryChat(peer, id);
    await r.settle();
    expect(line().delivery, Delivery.sent);
    expect(net.handed.where((tx) => tx.type == 'chat').single.room, room);
    expect(b.tradeView(me).current!.entries.whereType<ChatLine>().single.id, id);
  });

  group('U4c', () {
    for (final restart in [false, true]) {
      final name = restart
          ? 'restart after a saved deletion recalls unsent traffic in current and previous rooms'
          : 'contact deletion recalls unsent traffic in current and previous rooms';
      test(name, () async {
        final first = await r.make(wordsA), second = await r.make(wordsB);
        await r.pair(first, second);
        final firstIsLow = first.me.current!.pubkey.hex.compareTo(second.me.current!.pubkey.hex) < 0;
        var sender = firstIsLow ? second : first;
        final peer = firstIsLow ? first : second;
        final words = firstIsLow ? wordsB : wordsA;
        final from = sender.me.current!.pubkey, to = peer.me.current!.pubkey;
        final net = r.relay.endpoint(from);
        final old = r.relay.roomFor(from, to);
        r.relay.holdPublishing = true;
        await sender.postOffer(offer(100));
        await sender.sendChat(to, '이전 방 대화');
        await sender.markDone(to, Money.fromMinor(10)!);
        expect(net.handed.where((tx) => tx.room == old).map((tx) => tx.type), containsAll(['offer', 'chat', 'done']));

        await r.clock.advance(const Duration(seconds: 2));
        final move = r.relay.injectInvite(to, from);
        await r.settle();
        await sender.sendChat(to, '현재 방 대화');
        expect(net.handed.last.room, move.room);
        final before = r.relay.sent.length;

        if (restart) {
          await sender.dispose();
          final tombstone = 'rel:t:${to.hex}';
          final kv = r.vaults[words]!.kv;
          await kv.write([
            Del('rel:c:${to.hex}'),
            Del('of:out:${to.hex}'),
            Del('ob:pending:${move.room.value}'),
            for (final key in await kv.keys())
              if (key.startsWith('of:aud:') && key.endsWith(':${to.hex}')) Del(key),
            Put(tombstone, encodeRecord(tombstone, {'at': r.clock.now().epochMs})),
          ]);
          kv.damage('ob:pending:${old.value}');
          r.relay.holdPublishing = false;
          final publishOnStart = net.statusChanges.where((status) => status.myOpen > 0).listen((_) {
            unawaited(r.relay.flush());
          });
          addTearDown(publishOnStart.cancel);
          sender = await r.make(words);
        } else {
          expect(await sender.deleteContact(to), isA<Ok<void, IlchonFailure>>());
          r.relay.holdPublishing = false;
          await r.settle();
        }

        expect(sender.contacts.current, isEmpty);
        expect(
          r.relay.sent.skip(before).where((tx) => tx.sender == from && tx.peer == to && tx.type != 'hello'),
          isEmpty,
        );
      });
    }

    test('offline restart reattaches the original text receipt before it can be published', () async {
      var a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
      final net = r.relay.endpoint(from);
      r.relay.holdPublishing = true;
      await a.sendChat(to, '다시 켜고 연결하기');
      final id = a.tradeView(to).current!.entries.whereType<ChatLine>().single.id;
      final original = net.handed.last.key;
      await a.dispose();
      net.setOnline(false);

      a = await r.make(wordsA);
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sending);
      r.relay.holdPublishing = false;
      net.setOnline(true);
      await r.settle();
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sent);
      expect(b.tradeView(from).current!.entries.whereType<ChatLine>().single.id, id);
      expect(r.relay.sent.where((tx) => tx.sender == from && tx.type == 'chat').map((tx) => tx.key), [original]);
    });

    test('reattaches owned payment traffic after withdrawal and refuses new payment sends on that basis', () async {
      var a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
      final net = r.relay.endpoint(from);
      await a.postOffer(offer(100, side: Side.buy, methods: {PayMethod.onchain}));
      await r.settle();
      r.relay.holdPublishing = true;
      const payment = 'bitcoin:bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4?amount=0.0012';
      expect(await a.sendChat(to, payment), const Ok<void, IlchonFailure>(null));
      final original = net.handed.last.key;
      net.failNextSend = NetFailure.offline;
      expect(await a.sendChat(to, payment), const Ok<void, IlchonFailure>(null));
      final failed = a
          .tradeView(to)
          .current!
          .entries
          .whereType<ChatLine>()
          .singleWhere((line) => line.delivery == Delivery.failed);
      expect(await a.withdrawOffer(), const Ok<void, IlchonFailure>(null));
      await a.dispose();
      net.setOnline(false);

      a = await r.make(wordsA);
      expect(await a.retryChat(to, failed.id), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));
      expect(await a.sendChat(to, payment), const Err<void, IlchonFailure>(IlchonFailure.invalidAmount));
      r.relay.holdPublishing = false;
      net.setOnline(true);
      await r.settle();

      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().map((line) => line.delivery), [
        Delivery.sent,
        Delivery.failed,
      ]);
      expect(net.handed.where((tx) => tx.type == 'chat').map((tx) => tx.key), [original]);
      expect(r.relay.sent.where((tx) => tx.sender == from && tx.type == 'chat').map((tx) => tx.key), [original]);
    });

    for (final unreadablePort in [false, true]) {
      test('restores a damaged pending ledger with port readable=${!unreadablePort}', () async {
        var a = await r.make(wordsA);
        final b = await r.make(wordsB);
        await r.pair(a, b);
        final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
        final room = r.relay.roomFor(from, to);
        final net = r.relay.endpoint(from);
        r.relay.holdPublishing = true;
        await a.sendChat(to, '보류 목록 복구');
        await a.dispose();
        r.vaults[wordsA]!.kv.damage('ob:pending:${room.value}');
        if (unreadablePort) net.failPendingOutbox.add(room);

        a = await r.make(wordsA);
        net.failPendingOutbox.clear();
        r.relay.holdPublishing = false;
        await r.settle();
        final published = r.relay.sent.where((tx) => tx.sender == from && tx.type == 'chat');
        expect(published, hasLength(unreadablePort ? 0 : 1));
        expect(
          a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery,
          unreadablePort ? Delivery.failed : Delivery.sent,
        );
      });
    }

    for (final moveBeforeRestart in [false, true]) {
      final name = moveBeforeRestart
          ? 'retry after restart publishes a text still pending in the previous room only once'
          : 'retry after restart publishes a pending text only once';
      test(name, () async {
        final first = await r.make(wordsA), second = await r.make(wordsB);
        await r.pair(first, second);
        final firstIsLow = first.me.current!.pubkey.hex.compareTo(second.me.current!.pubkey.hex) < 0;
        var sender = firstIsLow ? second : first;
        final peer = firstIsLow ? first : second;
        final words = firstIsLow ? wordsB : wordsA;
        final from = sender.me.current!.pubkey, to = peer.me.current!.pubkey;
        r.relay.holdPublishing = true;
        await sender.sendChat(to, '다시 켜기 전 대화');
        final net = r.relay.endpoint(from);
        final original = net.handed.last;
        final id = sender.tradeView(to).current!.entries.whereType<ChatLine>().single.id;
        if (moveBeforeRestart) {
          await r.clock.advance(const Duration(seconds: 2));
          final move = r.relay.injectInvite(to, from);
          await r.settle();
          expect((await net.rooms()).map((room) => room.id), contains(move.room));
        }
        await sender.dispose();
        sender = await r.make(words);
        expect(await sender.retryChat(to, id), isA<Ok<void, IlchonFailure>>());
        r.relay.holdPublishing = false;
        await r.settle();
        expect(sender.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sent);
        expect(await sender.retryChat(to, id), isA<Ok<void, IlchonFailure>>());
        await r.settle();

        final published = r.relay.sent.where((tx) => tx.sender == from && tx.peer == to && tx.type == 'chat');
        expect(published.map((tx) => tx.key), [original.key]);
        expect(peer.tradeView(from).current!.entries.whereType<ChatLine>().single.id, id);
      });
    }

    test('retry after restart keeps the key when publication succeeded before its status was saved', () async {
      var a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
      r.relay.holdPublishing = true;
      await a.sendChat(to, '발행 확인 저장 실패');
      final line = a.tradeView(to).current!.entries.whereType<ChatLine>().single;
      final original = r.relay.endpoint(from).handed.last;
      r.vaults[wordsA]!.kv.failNextWrite();
      r.relay.holdPublishing = false;
      await r.settle();
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sending);
      expect(b.tradeView(from).current!.entries.whereType<ChatLine>().single.id, line.id);

      await a.dispose();
      a = await r.make(wordsA);
      expect(await a.retryChat(to, line.id), isA<Ok<void, IlchonFailure>>());
      await r.settle();
      expect(r.relay.sent.where((tx) => tx.sender == from && tx.type == 'chat').map((tx) => tx.key), [original.key]);
    });

    test('replayed published receipt restores the original chat without sending again', () async {
      var a = await r.make(wordsA);
      final b = await r.make(wordsB);
      await r.pair(a, b);
      final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
      final net = r.relay.endpoint(from);
      r.relay.holdPublishing = true;
      await a.sendChat(to, '복구된 발행');
      final line = a.tradeView(to).current!.entries.whereType<ChatLine>().single;
      final receipt = await net.receiptFor(net.handed.last.key);
      r.vaults[wordsA]!.kv.failNextWrite();
      r.relay.holdPublishing = false;
      await r.settle();
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sending);
      await a.dispose();

      a = await r.make(wordsA);
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.failed);
      net.update(receipt, SendState.published, identify: true);
      await r.settle();
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sent);
      expect(b.tradeView(from).current!.entries.whereType<ChatLine>().single.id, line.id);
      expect(r.relay.sent.where((tx) => tx.sender == from && tx.type == 'chat'), hasLength(1));
    });

    test('retry after a confirmed port failure publishes the same text record', () async {
      final a = await r.make(wordsA), b = await r.make(wordsB);
      await r.pair(a, b);
      final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
      final net = r.relay.endpoint(from);
      r.relay.holdPublishing = true;
      await a.sendChat(to, '발행 실패 뒤 다시 보내기');
      final id = a.tradeView(to).current!.entries.whereType<ChatLine>().single.id;
      net.update(await net.receiptFor(net.handed.last.key), SendState.failed);
      await r.settle();
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.failed);

      expect(await a.retryChat(to, id), isA<Ok<void, IlchonFailure>>());
      r.relay.holdPublishing = false;
      await r.settle();
      expect(a.tradeView(to).current!.entries.whereType<ChatLine>().single.delivery, Delivery.sent);
      expect(b.tradeView(from).current!.entries.whereType<ChatLine>().single.id, id);
    });

    test('fixed ports cannot show the previous identity invite after reset', () async {
      final a = await r.make(wordsA);
      await a.startConnect();
      final before = decodeConnectPayload((a.connect.current as ConnectShowing).payload)!;
      expect(before.kp, r.relay.endpoint(a.me.current!.pubkey).myInviteRef!.value);
      expect(await a.resetAll(), isA<Ok<void, IlchonFailure>>());
      expect(await a.createIdentityFromWords(wordsB, pin: pin), const Err<void, CoreFailure>(CoreFailure.notAllowed));
      await a.startConnect();
      expect(a.connect.current, isNot(isA<ConnectShowing>()));
    });

    test('reset installs a new identity with its own invite and list ports', () async {
      Future<PeerId> peerOf(String words) async =>
          PeerId((await r.derivation.pubkeyOf(words) as Ok<String, IdentityFailure>).value);
      final oldPeer = await peerOf(wordsA), newPeer = await peerOf(wordsB);
      final core = RealCore.withIdentityPorts(
        vault: MemoryProfileVault(r.clock),
        portsForIdentity: (peer) => (network: r.relay.endpoint(peer), records: r.relay.records(peer)),
        recoveryRecords: r.relay.records(oldPeer),
        clock: r.clock,
        entropy: SeededEntropy('identity-reset'),
        identityDerivation: r.derivation,
      );
      r.cores.add(core);
      expect(await core.start(lockHeld: true), isA<Ok<void, IlchonFailure>>());
      expect(await core.createIdentityFromWords(wordsA, pin: pin), isA<Ok<void, CoreFailure>>());
      await core.startConnect();
      final before = decodeConnectPayload((core.connect.current as ConnectShowing).payload)!;
      expect(before.pk, oldPeer.hex);
      expect(await core.resetAll(), isA<Ok<void, IlchonFailure>>());
      expect(await core.createIdentityFromWords(wordsB, pin: pin), isA<Ok<void, CoreFailure>>());
      await core.startConnect();
      final after = decodeConnectPayload((core.connect.current as ConnectShowing).payload)!;
      expect(after.pk, newPeer.hex);
      expect(after.kp, r.relay.endpoint(newPeer).myInviteRef!.value);
      expect(after.kp, isNot(before.kp));

      final c = await r.make(wordsC);
      await r.pair(core, c);
      expect((await r.relay.records(newPeer).fetchRecords()).any((copy) => copy.body != null), isTrue);
      expect((await r.relay.records(oldPeer).fetchRecords()).every((copy) => copy.body == null), isTrue);
    });
  });

  test('resendNeeded drops obsolete bytes and resends only a fresh current offer', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    r.relay.holdPublishing = true;
    await a.postOffer(offer(100));
    final net = r.relay.endpoint(a.me.current!.pubkey);
    final handed = net.handed.last;
    final receipt = await net.receiptFor(handed.key);
    await a.exclude(b.me.current!.pubkey);
    net.update(receipt, SendState.resendNeeded);
    await r.settle();
    expect(net.droppedResends, contains(receipt));
    r.relay.holdPublishing = false;
    await r.settle();
    expect(b.contactOffers.current, isEmpty);
  });

  test('resendNeeded after restart fails only the invalidated chat attempt', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final from = a.me.current!.pubkey, to = b.me.current!.pubkey;
    await a.sendChat(to, '갈래가 바뀐 대화');
    await r.settle();
    ChatLine line() => a.tradeView(to).current!.entries.whereType<ChatLine>().single;
    expect(line().delivery, Delivery.sent);
    final net = r.relay.endpoint(from);
    final receipt = await net.receiptFor(net.handed.last.key);
    await a.dispose();
    a = await r.make(wordsA);

    net.update(receipt, SendState.resendNeeded);
    await r.settle();
    expect(line().delivery, Delivery.failed);
    expect(net.droppedResends, contains(receipt));
    expect(net.handed.where((tx) => tx.type == 'chat'), hasLength(1));

    await a.retryChat(to, line().id);
    await r.settle();
    expect(line().delivery, Delivery.sent);
    net.update(receipt, SendState.resendNeeded);
    await r.settle();
    expect(line().delivery, Delivery.sent);
    expect(net.handed.where((tx) => tx.type == 'chat'), hasLength(2));
  });

  test('a failed inbox write is retried without duplicate visible effects', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.sendChat(b.me.current!.pubkey, '원자 수신');
    r.vaults[wordsB]!.kv.failNextWrite();
    await r.relay.flush();
    expect(b.tradeView(a.me.current!.pubkey).current!.entries, isEmpty);
    await r.settle();
    expect(r.relay.inboxFailures, isNotEmpty);
    expect(b.tradeView(a.me.current!.pubkey).current!.entries.whereType<ChatLine>().single.text, '원자 수신');
  });

  test('QR rotates at 30 seconds and rejects an expired scan without saving a relationship', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await a.startConnect();
    await b.startConnect();
    final first = (a.connect.current as ConnectShowing).payload;
    await r.clock.advance(const Duration(seconds: 30));
    await r.settle();
    expect((a.connect.current as ConnectShowing).payload, isNot(first));
    await r.clock.advance(const Duration(seconds: 91));
    await r.settle();
    await b.submitScan(first);
    expect((b.connect.current as ConnectFailed).reason, ConnectFailure.expired);
    expect(b.contacts.current, isEmpty);
  });

  test('a write stalled for ten seconds stops the profile and never emits uncommitted state', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final release = r.vaults[wordsA]!.kv.stall();
    final posting = a.postOffer(offer(43219));
    await r.clock.pump();
    await r.clock.advance(const Duration(seconds: 10));
    expect(await posting, const Err<void, IlchonFailure>(IlchonFailure.notSaved));
    expect(a.myOffer.current, isNull);
    expect(a.boot.current, CoreBoot.error);
    release();
    await r.clock.pump();
  });

  test('newer or corrupt recovery lists do not install an identity or write profile records', () async {
    final a = await r.make(wordsA);
    final peer = a.me.current!.pubkey;
    await a.resetAll();
    final writes = r.vaults[wordsA]!.kv.writeLog.length;
    r.relay.replaceRecordCopies(peer, [
      RecordCopy(
        url: 'wss://relay.coinos.io',
        answered: true,
        body: utf8.encode('{"v":2}${' ' * (32768 - 7)}'),
        createdAtS: r.clock.now().epochMs ~/ 1000,
      ),
    ]);
    expect(await a.checkMnemonic(wordsA), const Err<({bool found}), CoreFailure>(CoreFailure.newerVersion));
    expect(await a.restoreIdentity(wordsA, pin: pin), const Err<void, CoreFailure>(CoreFailure.notAllowed));
    expect(a.me.current, isNull);
    expect(r.vaults[wordsA]!.kv.writeLog.length, writes);
    r.relay.replaceRecordCopies(peer, [
      RecordCopy(
        url: 'wss://relay.coinos.io',
        answered: true,
        body: utf8.encode('bad'),
        createdAtS: r.clock.now().epochMs ~/ 1000,
      ),
    ]);
    expect(await a.checkMnemonic(wordsA), const Err<({bool found}), CoreFailure>(CoreFailure.corrupt));
    expect(r.vaults[wordsA]!.kv.writeLog.length, writes);
  });

  test('room compaction preserves the current payment card and explicit trade basis', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final bp = b.me.current!.pubkey;
    await a.postOffer(offer(100, side: Side.buy, methods: {PayMethod.onchain}));
    await r.settle();
    const request = 'bitcoin:bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4?amount=0.0012';
    await a.sendChat(bp, request);
    for (var i = 0; i < 260; i++) {
      await a.sendChat(bp, '기록 $i');
    }
    expect(a.tradeView(bp).current!.entries.length, lessThanOrEqualTo(253));
    expect(a.tradeView(bp).current!.entries.whereType<ChatLine>().any((e) => e.text == request), true);
    expect(await a.markDone(bp, Money.fromMinor(1)!), isA<Ok<void, IlchonFailure>>());
  });

  test('a replayed registration proof cannot revive a deleted contact without a new local scan', () async {
    final first = await r.make(wordsA);
    final second = await r.make(wordsB);
    await r.pair(first, second);
    final a = first.me.current!.pubkey.hex.compareTo(second.me.current!.pubkey.hex) < 0 ? first : second;
    final b = identical(a, first) ? second : first;
    final net = r.relay.endpoint(b.me.current!.pubkey);
    final proof = net.handed.firstWhere((m) => m.type == 'hello');
    await a.deleteContact(b.me.current!.pubkey);
    await a.postOffer(offer(43219));
    final offset = r.relay.sent.length;
    final visible = <List<ContactView>>[];
    final sub = a.contacts.changes.listen(visible.add);
    await net.send(
      proof.room,
      PeerPayload(proof.content),
      const OutboxKey('replayed-proof'),
      kind: proof.kind,
      tags: proof.tags,
      createdAtS: proof.createdAtS,
    );
    await r.settle();
    expect(a.contacts.current, isEmpty);
    expect(a.tradeView(b.me.current!.pubkey).current, isNull);
    expect(visible, everyElement(isEmpty));
    expect(r.relay.sent.skip(offset).where((m) => m.sender == a.me.current!.pubkey && m.type == 'offer'), isEmpty);
    await sub.cancel();
  });

  test('received offers expire after seven days plus one hour and preserve an already selected basis', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.postOffer(offer(100));
    await r.settle();
    final ap = a.me.current!.pubkey;
    await b.openTrade(ap, offerId: b.contactOffers.current.single.offer.id);
    r.relay.endpoint(ap).setOnline(false);
    final start = r.clock.now().epochMs;
    r.clock.setWallClock(Instant(start + 604800000 + 1800000));
    await b.reconnect();
    expect(b.contactOffers.current.length, 1);
    r.clock.setWallClock(Instant(start + 608400001));
    await b.reconnect();
    expect(b.contactOffers.current, isEmpty);
    expect(b.tradeView(ap).current!.theirOffer, isNull);
    expect(await b.markDone(ap, Money.fromMinor(10)!), isA<Ok<void, IlchonFailure>>());
  });

  test('the counterpart may confirm the completed amount after the offer owner deducts it', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await a.postOffer(offer(100));
    await r.settle();
    final ap = a.me.current!.pubkey;
    final bp = b.me.current!.pubkey;
    await b.openTrade(ap, offerId: b.contactOffers.current.single.offer.id);
    await a.markDone(bp, Money.fromMinor(60)!);
    await r.settle();
    expect(b.contactOffers.current.single.offer.amount.minor, 40);
    expect(await b.markDone(ap, Money.fromMinor(60)!), isA<Ok<void, IlchonFailure>>());
  });

  for (final deleteFirst in [true, false]) {
    test(
      'reciprocal rescan after deletion ($deleteFirst) preserves counterpart history and converges on one room',
      () async {
        final first = await r.make(wordsA);
        final second = await r.make(wordsB);
        await r.pair(first, second);
        final a = deleteFirst ? first : second;
        final b = deleteFirst ? second : first;
        final ap = a.me.current!.pubkey;
        final bp = b.me.current!.pubkey;
        await b.renameContact(ap, '보존할 이름');
        await b.sendChat(ap, '이전 기록');
        await r.settle();
        await a.deleteContact(bp);
        await r.clock.advance(const Duration(milliseconds: 1));
        await r.pair(a, b);
        expect(b.contacts.current.single.name, '보존할 이름');
        await a.sendChat(bp, '다시 연결');
        await r.settle();
        expect(
          b.tradeView(ap).current!.entries.whereType<ChatLine>().map((e) => e.text),
          containsAll(['이전 기록', '다시 연결']),
        );
        expect((await r.relay.endpoint(ap).rooms()).length, 1);
        expect((await r.relay.endpoint(bp).rooms()).length, 1);
      },
    );
  }

  test('concurrent posts at the notice-number limit serialize before validating and saving', () async {
    var a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    await r.vaults[wordsA]!.kv.write([Put('of:seq', encodeRecord('of:seq', 9007199254740990))]);
    await a.dispose();
    a = await r.make(wordsA);
    final first = a.postOffer(offer(100));
    final second = a.postOffer(offer(200));
    expect(await first, isA<Ok<void, IlchonFailure>>());
    expect(await second, const Err<void, IlchonFailure>(IlchonFailure.invalidOffer));
    expect(a.myOffer.current!.offer.amount.minor, 100);
    expect(await a.withdrawOffer(), const Err<void, IlchonFailure>(IlchonFailure.invalidOffer));
    expect(a.myOffer.current!.offer.amount.minor, 100);
  });

  test('backupStatus verifies readback health across empty, verified, partial and unavailable relays', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    expect(a.backupStatus.current.health, BackupHealth.empty);

    await r.pair(a, b);
    expect(a.backupStatus.current.health, BackupHealth.verified);
    expect(a.backupStatus.current.verifiedRelays, 4);
    expect(a.backupStatus.current.totalRelays, 4);
    expect(a.backupStatus.current.contactCount, 1);

    // Replace relays with only 1 matching copy + 3 unanswered -> verifyBackup reports partial 1/4.
    final ap = a.me.current!.pubkey;
    final copies = await r.relay.records(ap).fetchRecords();
    final matchingFirst = copies.first;
    r.relay.replaceRecordCopies(ap, [
      matchingFirst,
      RecordCopy(url: copies[1].url, answered: false),
      RecordCopy(url: copies[2].url, answered: false),
      RecordCopy(url: copies[3].url, answered: false),
    ]);
    final partial = await a.verifyBackup();
    expect(partial, isA<Ok<BackupStatusView, CoreFailure>>());
    expect((partial as Ok<BackupStatusView, CoreFailure>).value.health, BackupHealth.partial);
    expect(partial.value.verifiedRelays, 1);
    expect(partial.value.totalRelays, 1);

    // Clear answered copies and prevent publish by keeping all relays unanswered -> unavailable 0/4.
    r.relay.replaceRecordCopies(ap, [for (final c in copies) RecordCopy(url: c.url, answered: false)]);
    final offline = await a.verifyBackup();
    expect(offline, isA<Ok<BackupStatusView, CoreFailure>>());
    expect((offline as Ok<BackupStatusView, CoreFailure>).value.health, BackupHealth.unavailable);
    expect(offline.value.verifiedRelays, 0);
    expect(offline.value.totalRelays, 4);
  });

  test('exportBackupFile, importBackupFile and checkMnemonicBackupFile round-trip and isolate keys', () async {
    final a = await r.make(wordsA);
    final b = await r.make(wordsB);
    await r.pair(a, b);
    final bp = b.me.current!.pubkey;
    await a.renameContact(bp, '단골일촌');

    final exported = await a.exportBackupFile();
    expect(exported, isA<Ok<String, CoreFailure>>());
    final fileText = (exported as Ok<String, CoreFailure>).value;

    // Another account refuses to decrypt A's backup file.
    expect(await b.importBackupFile(fileText), const Err<({int imported}), CoreFailure>(CoreFailure.corrupt));

    // Fresh core with same wordsA on a relay-blackout network can check and restore directly from backup file.
    final fresh = RealCore(
      vault: MemoryProfileVault(r.clock),
      network: r.relay.endpoint(a.me.current!.pubkey),
      records: r.relay.records(a.me.current!.pubkey),
      clock: r.clock,
      entropy: SeededEntropy('core-restore-file'),
      identityDerivation: r.derivation,
    );
    r.cores.add(fresh);
    expect(await fresh.start(lockHeld: true), isA<Ok<void, IlchonFailure>>());
    final checked = await fresh.checkMnemonicBackupFile(wordsA, fileText);
    expect(checked, const Ok<({bool found}), CoreFailure>((found: true)));
    expect(await fresh.restoreIdentity(wordsA, pin: pin), isA<Ok<void, CoreFailure>>());
    await r.settle();
    expect(fresh.contacts.current.single.peer, bp);
    expect(fresh.contacts.current.single.name, '단골일촌');
    expect(fresh.contacts.current.single.restored, isTrue);

    // Deleting contact locally then importing the backup file merges cleanly as excluded.
    final a2 = await r.make(wordsA);
    final a2Peer = a2.me.current!.pubkey;
    expect(await a2.resetAll(), isA<Ok<void, IlchonFailure>>());
    r.relay.replaceRecordCopies(a2Peer, []);
    expect(await a2.createIdentityFromWords(wordsA, pin: pin), isA<Ok<void, CoreFailure>>());
    await r.settle();
    expect(a2.contacts.current, isEmpty);
    final imported = await a2.importBackupFile(fileText);
    expect(imported, const Ok<({int imported}), CoreFailure>((imported: 1)));
    expect(a2.contacts.current.single.peer, bp);
    expect(a2.audience.current[bp], isFalse);
  });
}
