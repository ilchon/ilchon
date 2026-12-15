import '../../domain/offer/offer.dart';
import '../../domain/shared/currency.dart';
import '../../domain/shared/instant.dart';
import '../../domain/shared/money.dart';
import '../../domain/wire/messages.dart';
import '../core/state.dart' show CoreFailure;
import '../ports/net_types.dart';
import '../ports/result.dart';

/// A value a screen reads now and then follows.
abstract interface class ViewStream<T> {
  /// The value at this moment.
  T get current;

  /// Every later value, in order. A new listener does not get [current] again.
  Stream<T> get changes;
}

/// How long a hidden page can stay unlocked. The default is [fiveMinutes].
enum RelockDelay {
  /// Locks after one minute.
  oneMinute(1),

  /// Locks after five minutes.
  fiveMinutes(5),

  /// Locks after fifteen minutes.
  fifteenMinutes(15),

  /// Locks after thirty minutes.
  thirtyMinutes(30);

  const RelockDelay(this.minutes);

  /// The delay in whole minutes.
  final int minutes;

  /// The delay counted from the start of a hidden interval.
  Duration get duration => Duration(minutes: minutes);
}

/// Why a command did not do what was asked. [code] is the wire string a screen picks its words by.
enum IlchonFailure {
  /// The offer values are out of range.
  invalidOffer('invalid_offer'),

  /// The chat text is longer than the limit.
  tooLong('too_long'),

  /// The contact is not in the list.
  noContact('no_contact'),

  /// The amount is not a positive amount the trade allows.
  invalidAmount('invalid_amount'),

  /// The change could not be saved.
  notSaved('not_saved'),

  /// The PIN was wrong.
  wrongPin('wrong-pin'),

  /// Too many wrong PINs: wait before the next try.
  pinWait('pin-wait'),

  /// Clearing the profile failed.
  resetFailed('reset-failed');

  const IlchonFailure(this.code);

  /// The failure as the core facade spec names it.
  final String code;
}

/// Who I am.
final class MeView {
  /// [pubkey] and its [npub] text.
  const MeView({required this.pubkey, required this.npub});

  /// My key.
  final PeerId pubkey;

  /// My key as an npub.
  final String npub;
}

/// The channel to one contact as the screen tells it.
enum ChannelView {
  /// Messages go through.
  open,

  /// The channel is being opened again. Nothing is lost; messages wait.
  reopening,
}

/// One contact.
final class ContactView {
  /// The contact [peer] named [name], linked at [since].
  const ContactView({
    required this.peer,
    required this.name,
    required this.since,
    this.channel = ChannelView.open,
    this.restored = false,
  });

  /// Who it is.
  final PeerId peer;

  /// The name I gave. Never sent.
  final String name;

  /// When we connected.
  final Instant since;

  /// How the channel to this contact is doing.
  final ChannelView channel;

  /// Came back from the backup when I restored with my words.
  final bool restored;
}

/// What I enter to post an offer.
final class OfferInput {
  /// An offer to [side] [amount] of [currency] (or satoshis when [unit] is [OfferUnit.sats]) at [feePct] by
  /// [methods].
  const OfferInput({
    required this.side,
    required this.currency,
    required this.amount,
    required this.feePct,
    required this.methods,
    this.unit = OfferUnit.fiat,
  });

  /// Whether I buy or sell bitcoin.
  final Side side;

  /// The fiat currency of [amount], or the quote currency when [unit] is [OfferUnit.sats].
  final Currency currency;

  /// The amount in minor units of [currency], or in satoshis when [unit] is [OfferUnit.sats].
  final Money amount;

  /// The premium over the market price in percent, -50 to 50.
  final double feePct;

  /// How I can pay or be paid. Not empty.
  final MethodSet methods;

  /// Whether [amount] is denominated in fiat minor units or in satoshis.
  final OfferUnit unit;
}

/// My offer on show.
final class MyOfferView {
  /// [offer], posted at [postedAt].
  const MyOfferView({required this.offer, required this.postedAt});

  /// What contacts receive.
  final OfferNotice offer;

  /// When I posted it.
  final Instant postedAt;
}

/// A contact's offer I received.
final class ContactOfferView {
  /// [offer] from [peer], received at [receivedAt].
  const ContactOfferView({required this.peer, required this.offer, required this.receivedAt});

  /// Who sent it.
  final PeerId peer;

  /// What it says.
  final OfferNotice offer;

  /// When it arrived, by my clock.
  final Instant receivedAt;
}

/// Whether contacts have my latest offer news yet.
sealed class OfferSendState {
  const OfferSendState();
}

/// Every chosen contact has it.
final class OfferSent extends OfferSendState {
  /// Nothing pending.
  const OfferSent();
}

/// Some rooms still wait for it.
final class OfferSending extends OfferSendState {
  /// [pendingRooms] rooms still wait.
  const OfferSending(this.pendingRooms);

  /// How many rooms still wait. At least 1.
  final int pendingRooms;
}

/// Delivery of one of my chat texts.
enum Delivery {
  /// Not yet taken by a relay.
  sending,

  /// Taken by a relay.
  sent,

  /// Every retry failed. Retried only when I ask.
  failed,
}

/// One line in a trade room.
sealed class RoomLine {
  /// An entry [id] recorded at [at].
  const RoomLine({required this.id, required this.at, required this.mine});

  /// Unique within the room.
  final String id;

  /// When it was written.
  final Instant at;

  /// Written by me.
  final bool mine;
}

/// Chat text. A payment request in it is shown as a card by the screen.
final class ChatLine extends RoomLine {
  /// [text], with [delivery] for my own texts.
  const ChatLine({required super.id, required super.at, required super.mine, required this.text, this.delivery});

  /// What was written.
  final String text;

  /// Mine only; null for theirs.
  final Delivery? delivery;
}

/// A trade marked done.
final class DoneLine extends RoomLine {
  /// [amount] of [currency] (or satoshis when [unit] is [OfferUnit.sats]) marked done.
  const DoneLine({
    required super.id,
    required super.at,
    required super.mine,
    required this.amount,
    required this.currency,
    required this.isForCurrentTrade,
    this.unit = OfferUnit.fiat,
  });

  /// How much was traded.
  final Money amount;

  /// Its currency, or the quote currency when [unit] is [OfferUnit.sats].
  final Currency currency;

  /// Whether [amount] is denominated in fiat minor units or in satoshis.
  final OfferUnit unit;

  /// Whether this mark belongs to the room's current trade.
  final bool isForCurrentTrade;
}

/// Everything a trade room shows.
final class TradeView {
  /// The room with [peer].
  const TradeView({
    required this.peer,
    required this.entries,
    this.theirOffer,
    this.myOffer,
    this.basis,
    this.paymentCard,
  });

  /// The contact.
  final ContactView peer;

  /// Oldest first.
  final List<RoomLine> entries;

  /// The contact's offer on show, if any.
  final OfferNotice? theirOffer;

  /// My offer on show, if any.
  final OfferNotice? myOffer;

  /// The selected offer, my role in it, and whether it is still open to payment requests.
  final ({OfferNotice offer, Side mySide, bool paymentAvailable})? basis;

  /// The current buyer's payment card, identified by chat line and position within that line.
  final ({String lineId, int part})? paymentCard;
}

/// Why connecting stopped.
enum ConnectFailure {
  /// The scanned code is too old.
  expired,

  /// The text is not an ilchon code.
  invalid,

  /// It is my own code.
  self,

  /// The other side did not finish in time.
  timeout,

  /// The relays could not be reached.
  network,

  /// The other app is newer than mine.
  peerNewer,
}

/// Where connecting stands.
sealed class ConnectView {
  const ConnectView();
}

/// Not connecting.
final class ConnectIdle extends ConnectView {
  /// Idle.
  const ConnectIdle();
}

/// My QR is on show.
final class ConnectShowing extends ConnectView {
  /// [payload] is shown until [expiresAt]; [scanned] once I scanned the other side.
  const ConnectShowing({required this.payload, required this.expiresAt, this.scanned = false});

  /// The text in my QR.
  final String payload;

  /// When the code is replaced.
  final Instant expiresAt;

  /// I scanned the other side and wait for them to scan me.
  final bool scanned;
}

/// Both sides scanned; the channel is being made.
final class ConnectLinking extends ConnectView {
  /// Linking; [waitingPeer] once only the other side's answer is missing.
  const ConnectLinking({this.waitingPeer = false});

  /// Closing is safe: the link finishes when the other app is online.
  final bool waitingPeer;
}

/// Connected.
final class ConnectDone extends ConnectView {
  /// Connected to [contact].
  const ConnectDone(this.contact);

  /// The new contact.
  final ContactView contact;
}

/// Already a contact: nothing new starts.
final class ConnectAlready extends ConnectView {
  /// [contact] was already connected.
  const ConnectAlready(this.contact);

  /// The existing contact.
  final ContactView contact;
}

/// Connecting failed.
final class ConnectFailed extends ConnectView {
  /// Failed because of [reason].
  const ConnectFailed(this.reason);

  /// Why.
  final ConnectFailure reason;
}

/// How the scanned text came in.
enum ScanVia {
  /// Read by the camera.
  camera,

  /// Pasted.
  paste,
}

/// The screen-facing core: queries to follow and commands to send.
abstract interface class IlchonCore {
  /// Me, once an identity exists.
  ViewStream<MeView?> get me;

  /// Live contacts, newest first.
  ViewStream<List<ContactView>> get contacts;

  /// My offer, if one is on show.
  ViewStream<MyOfferView?> get myOffer;

  /// Offers contacts sent me, newest first.
  ViewStream<List<ContactOfferView>> get contactOffers;

  /// Per contact: true when it receives my offer news right now.
  ViewStream<Map<PeerId, bool>> get audience;

  /// Per contact: true when a newly posted offer will share with it by default (not excluded).
  ViewStream<Map<PeerId, bool>> get defaultAudience;

  /// Whether my offer news has gone out.
  ViewStream<OfferSendState> get offerSendState;

  /// The room with [peer], or null when [peer] is not a contact.
  ViewStream<TradeView?> tradeView(PeerId peer);

  /// The connect screen.
  ViewStream<ConnectView> get connect;

  /// My 12 words while the words view is open, else null.
  ViewStream<List<String>?> get secretWords;

  /// Open relay connections of mine.
  ViewStream<int> get openRelays;

  /// The saved delay before a hidden page locks.
  ViewStream<RelockDelay> watchRelockDelay();

  /// Saves [delay] for the next hidden interval.
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay);

  /// Posts a new offer to every contact in [audience] that is on.
  Future<Result<void, IlchonFailure>> postOffer(OfferInput input);

  /// Takes my offer back.
  Future<Result<void, IlchonFailure>> withdrawOffer();

  /// Turns [peer] on in [audience].
  Future<Result<void, IlchonFailure>> include(PeerId peer);

  /// Turns [peer] off in [audience].
  Future<Result<void, IlchonFailure>> exclude(PeerId peer);

  /// Shows my QR.
  Future<Result<void, IlchonFailure>> startConnect();

  /// Hands over a scanned or pasted [text]. The outcome shows in [connect].
  Future<Result<void, IlchonFailure>> submitScan(String text, {ScanVia via = ScanVia.camera});

  /// Leaves the connect screen.
  Future<Result<void, IlchonFailure>> cancelConnect();

  /// Selects a received offer, or my active offer when [offerId] is omitted.
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId});

  /// Writes [text] to [peer]. A payment request is sent as such text.
  Future<Result<void, IlchonFailure>> sendChat(PeerId peer, String text);

  /// Sends my failed text [entryId] again.
  Future<Result<void, IlchonFailure>> retryChat(PeerId peer, String entryId);

  /// Marks a trade of [amount] done with [peer], optionally specifying [unit].
  Future<Result<void, IlchonFailure>> markDone(PeerId peer, Money amount, {OfferUnit? unit});

  /// Opens [secretWords], checking [pin].
  Future<Result<void, IlchonFailure>> openSecretView({required String pin});

  /// Clears [secretWords].
  Future<Result<void, IlchonFailure>> closeSecretView();

  /// Text for the support log: app state without keys, words, names or messages.
  Future<String> supportLog();

  /// Wipes this profile from the device.
  Future<Result<void, IlchonFailure>> resetAll();
}

/// Verified relay persistence health of the user's contact-list backup.
enum BackupHealth {
  /// Verification has not run yet in this session.
  idle,

  /// Actively querying backup relays and checking readable copies.
  checking,

  /// Two or more backup relays returned a readable copy matching the local digest.
  verified,

  /// Exactly one backup relay returned a readable copy matching the local digest.
  partial,

  /// No backup relay returned a matching readable copy.
  unavailable,

  /// Contact list has no contacts or deletions to back up yet.
  empty,

  /// A backup created by a newer app version was observed.
  newerVersion,
}

/// Contact-list backup verification snapshot produced from actual relay readback.
final class BackupStatusView {
  /// Creates an immutable backup status snapshot.
  const BackupStatusView({
    required this.health,
    required this.verifiedRelays,
    required this.totalRelays,
    required this.checkedAtMs,
    required this.contactCount,
  });

  /// Initial status before any relay verification runs.
  static const initial = BackupStatusView(
    health: BackupHealth.idle,
    verifiedRelays: 0,
    totalRelays: 0,
    checkedAtMs: null,
    contactCount: 0,
  );

  /// Current verification outcome.
  final BackupHealth health;

  /// Number of unique backup relays that returned a readable copy matching the local list digest.
  final int verifiedRelays;

  /// Total configured/queried backup relays observed in the last check.
  final int totalRelays;

  /// Timestamp in Unix ms of the last check, or null if not yet checked.
  final int? checkedAtMs;

  /// Number of local contacts represented in the snapshot.
  final int contactCount;

  @override
  bool operator ==(Object other) =>
      other is BackupStatusView &&
      other.health == health &&
      other.verifiedRelays == verifiedRelays &&
      other.totalRelays == totalRelays &&
      other.checkedAtMs == checkedAtMs &&
      other.contactCount == contactCount;

  @override
  int get hashCode => Object.hash(health, verifiedRelays, totalRelays, checkedAtMs, contactCount);
}

/// Optional contact-list backup verification and encrypted file transfer controls.
abstract interface class ContactBackupControl {
  /// Latest relay-verified backup status for the active profile.
  ViewStream<BackupStatusView> get backupStatus;

  /// Re-syncs and verifies readable copies on backup relays via actual readback.
  Future<Result<BackupStatusView, CoreFailure>> verifyBackup();

  /// Exports an encrypted, authenticated JSON backup file of the current contact list.
  Future<Result<String, CoreFailure>> exportBackupFile();

  /// Decrypts, verifies, and merges contacts from an exported backup file into the active profile.
  Future<Result<({int imported}), CoreFailure>> importBackupFile(String fileText);
}
