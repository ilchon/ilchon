import '../matching/matching.dart';
import '../shared/currency.dart';
import '../shared/instant.dart';
import '../shared/money.dart';
import '../wire/messages.dart';
import 'room_entry.dart';
import 'trade_step.dart';

/// A payment request found in a chat message: one card of the trade room.
final class TradeCardRef {
  /// A card of these values.
  const TradeCardRef({
    required this.key,
    required this.messageIndex,
    required this.fromMine,
    required this.sendFailed,
    required this.requestId,
    required this.method,
    required this.mainnet,
    this.amountSats,
    this.expiresAtS,
  });

  /// Which card this is: the message id and the place of the request in it.
  final String key;

  /// The index of the message in the room.
  final int messageIndex;

  /// I sent the message.
  final bool fromMine;

  /// The message is mine and its send failed.
  final bool sendFailed;

  /// What identifies the request itself, the same wherever it is pasted.
  final String requestId;

  /// Whether the request is an invoice or an address.
  final PayMethod method;

  /// The amount the request asks for, if it names one.
  final BigInt? amountSats;

  /// When the request expires, in seconds since 1970, if it does.
  final int? expiresAtS;

  /// The request is for the main bitcoin network.
  final bool mainnet;

  @override
  bool operator ==(Object other) =>
      other is TradeCardRef &&
      other.key == key &&
      other.messageIndex == messageIndex &&
      other.fromMine == fromMine &&
      other.sendFailed == sendFailed &&
      other.requestId == requestId &&
      other.method == method &&
      other.amountSats == amountSats &&
      other.expiresAtS == expiresAtS &&
      other.mainnet == mainnet;

  @override
  int get hashCode =>
      Object.hash(key, messageIndex, fromMine, sendFailed, requestId, method, amountSats, expiresAtS, mainnet);

  @override
  String toString() => 'TradeCardRef(<redacted>)';
}

/// What a card is in the current trade.
enum TradeCardStatus {
  /// The one card of the current trade that may be paid.
  active,

  /// Grey: of a finished trade, superseded, or with no trade.
  inactive,

  /// A card the contact sent me while I buy: I never pay it.
  notPayer,
}

/// How one card is shown.
final class TradeCardView {
  /// A view of these values.
  const TradeCardView({
    required this.status,
    required this.canPay,
    required this.selfCheckRecorded,
    required this.selfCheckRequired,
  });

  /// What the card is.
  final TradeCardStatus status;

  /// The pay button is shown.
  final bool canPay;

  /// A scam check was answered for this card.
  final bool selfCheckRecorded;

  /// Paying waits for a scam check that was not answered yet.
  final bool selfCheckRequired;

  @override
  bool operator ==(Object other) =>
      other is TradeCardView &&
      other.status == status &&
      other.canPay == canPay &&
      other.selfCheckRecorded == selfCheckRecorded &&
      other.selfCheckRequired == selfCheckRequired;

  @override
  int get hashCode => Object.hash(status, canPay, selfCheckRecorded, selfCheckRequired);

  @override
  String toString() =>
      'TradeCardView(status: ${status.name}, canPay: $canPay, selfCheckRecorded: $selfCheckRecorded, '
      'selfCheckRequired: $selfCheckRequired)';
}

/// Where the active card of the buyer's guide stands.
enum TradeReceiveStatus {
  /// No active card on the main network.
  none,

  /// The active card can still be paid.
  live,

  /// The active card expired.
  expired,
}

/// Where the current trade of a room starts, worked out from the completions in it.
final class TradeBounds {
  /// Bounds of these values.
  TradeBounds({required this.cutIndex, required this.lastDoneAtMs, required List<int> peerOpenDoneIndexes})
    : peerOpenDoneIndexes = List.unmodifiable(peerOpenDoneIndexes);

  /// The index of my last completion that ended a trade, -1 when none. Cards before it are of finished trades.
  final int cutIndex;

  /// When I last marked a completion, in milliseconds by my clock, null when never.
  final int? lastDoneAtMs;

  /// The indexes of the contact's completions within my offer that I have not answered, ascending.
  final List<int> peerOpenDoneIndexes;

  @override
  bool operator ==(Object other) =>
      other is TradeBounds &&
      other.cutIndex == cutIndex &&
      other.lastDoneAtMs == lastDoneAtMs &&
      other.peerOpenDoneIndexes.length == peerOpenDoneIndexes.length &&
      Iterable<int>.generate(peerOpenDoneIndexes.length)
          .every((i) => other.peerOpenDoneIndexes[i] == peerOpenDoneIndexes[i]);

  @override
  int get hashCode => Object.hash(cutIndex, lastDoneAtMs, Object.hashAll(peerOpenDoneIndexes));

  @override
  String toString() => 'TradeBounds(cutIndex: $cutIndex)';
}

/// Where the current trade in [entries] starts, given [myOffer].
///
/// A completion of mine that answers an earlier one of the contact's, of the same currency and amount within my
/// offer, ends the trade at theirs. Any other completion of mine ends it at mine and waits for the contact to
/// mirror it, even one of an earlier offer. Only my own clock is read.
TradeBounds computeTradeBounds(List<TradeRoomEntry> entries, MyOffer? myOffer) {
  var cut = -1;
  int? lastDoneAtMs;
  final theirsOpen = <String, List<int>>{};
  final mineOpen = <String, int>{};
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    if (entry is! DoneRoomEntry) continue;
    final inOffer =
        myOffer != null &&
        entry.unit == myOffer.unit &&
        entry.currency == myOffer.currency &&
        entry.at.epochMs >= myOffer.createdAt.epochMs;
    final key = '${entry.unit.name}:${entry.currency.code}:${entry.amount.minor}';
    if (entry.mine) {
      lastDoneAtMs = entry.at.epochMs;
      final open = inOffer ? theirsOpen[key] : null;
      if (open != null && open.isNotEmpty) {
        final answered = open.removeAt(0);
        if (answered > cut) cut = answered;
      } else {
        mineOpen[key] = (mineOpen[key] ?? 0) + 1;
        cut = i;
      }
    } else {
      final waiting = mineOpen[key] ?? 0;
      if (waiting > 0) {
        mineOpen[key] = waiting - 1;
      } else if (inOffer) {
        (theirsOpen[key] ??= []).add(i);
      }
    }
  }
  final open = [for (final list in theirsOpen.values) ...list]..sort();
  return TradeBounds(cutIndex: cut, lastDoneAtMs: lastDoneAtMs, peerOpenDoneIndexes: open);
}

const TradeCardView _inactiveCard = TradeCardView(
  status: TradeCardStatus.inactive,
  canPay: false,
  selfCheckRecorded: false,
  selfCheckRequired: false,
);

const TradeCardView _notPayerCard = TradeCardView(
  status: TradeCardStatus.notPayer,
  canPay: false,
  selfCheckRecorded: false,
  selfCheckRequired: false,
);

/// How each of [cards] is shown, by card key. [cards] come in the order they appear in [entries].
///
/// The last card the buyer sent after the current trade started, not failed and not a request of a finished
/// trade, is the one active card; every other card is grey. Only a seller who matches the contact now may pay
/// it, and only while it is on the main network and not expired at [now]. With [requireSelfCheck], paying
/// also waits for a scam check answered for that card.
Map<String, TradeCardView> evaluateTradeCards({
  required MyOffer? myOffer,
  required bool isMatched,
  required List<TradeRoomEntry> entries,
  required List<TradeCardRef> cards,
  required Instant now,
  bool requireSelfCheck = false,
}) {
  final cut = computeTradeBounds(entries, myOffer).cutIndex;
  final settledIds = {
    for (final c in cards)
      if (c.messageIndex < cut) c.requestId,
  };
  TradeCardRef? active;
  if (myOffer != null) {
    final fromBuyer = myOffer.side == Side.buy;
    for (final c in cards) {
      if (c.messageIndex <= cut || c.fromMine != fromBuyer || c.sendFailed) continue;
      if (settledIds.contains(c.requestId)) continue;
      active = c;
    }
  }
  final views = <String, TradeCardView>{};
  for (final c in cards) {
    if (myOffer == null) {
      views[c.key] = _inactiveCard;
    } else if (myOffer.side == Side.buy && !c.fromMine) {
      views[c.key] = _notPayerCard;
    } else if (active == null || c.key != active.key) {
      views[c.key] = _inactiveCard;
    } else {
      final recorded = entries.whereType<ScamCheckRoomEntry>().any((e) => e.cardId == c.key);
      final expiresAtS = c.expiresAtS;
      final expired = expiresAtS != null && expiresAtS <= now.epochMs ~/ 1000;
      final eligible = myOffer.side == Side.sell && isMatched && c.mainnet && !expired;
      final waiting = requireSelfCheck && !recorded;
      views[c.key] = TradeCardView(
        status: TradeCardStatus.active,
        canPay: !waiting && eligible,
        selfCheckRecorded: recorded,
        selfCheckRequired: waiting,
      );
    }
  }
  return views;
}

/// Why a completion cannot be marked.
enum MarkDoneRejection {
  /// The contact is not an active contact.
  notActiveContact,

  /// I have no offer to trade against.
  noOffer,

  /// The completion is in another currency than my offer.
  currencyMismatch,

  /// The completion is larger than my offer has open.
  exceedsOpenAmount,
}

/// Whether a completion can be marked.
sealed class MarkDoneOutcome {
  /// An outcome.
  const MarkDoneOutcome();
}

/// The completion can be marked, with [deduction] applied to my offer.
final class MarkDoneAccepted extends MarkDoneOutcome {
  /// An accepted completion.
  const MarkDoneAccepted(this.deduction);

  /// What the completion does to my offer: reduced or exhausted.
  final DeductionResult deduction;

  @override
  bool operator ==(Object other) => other is MarkDoneAccepted && other.deduction == deduction;

  @override
  int get hashCode => Object.hash(MarkDoneAccepted, deduction);

  @override
  String toString() => 'MarkDoneAccepted(<redacted>)';
}

/// The completion cannot be marked, for [reason].
final class MarkDoneRejected extends MarkDoneOutcome {
  /// A refused completion.
  const MarkDoneRejected(this.reason);

  /// Why it was refused.
  final MarkDoneRejection reason;

  @override
  bool operator ==(Object other) => other is MarkDoneRejected && other.reason == reason;

  @override
  int get hashCode => Object.hash(MarkDoneRejected, reason);

  @override
  String toString() => 'MarkDoneRejected(${reason.name})';
}

/// Whether I may mark a completion of [tradedAmount] in [currency] (or [unit]) against [myOffer].
MarkDoneOutcome validateMarkDone({
  required bool isActiveContact,
  required MyOffer? myOffer,
  required Currency currency,
  required Money tradedAmount,
  OfferUnit unit = OfferUnit.fiat,
}) {
  if (!isActiveContact) return const MarkDoneRejected(MarkDoneRejection.notActiveContact);
  if (myOffer == null) return const MarkDoneRejected(MarkDoneRejection.noOffer);
  if (myOffer.unit != unit || myOffer.currency != currency) {
    return const MarkDoneRejected(MarkDoneRejection.currencyMismatch);
  }
  final deduction = myOffer.deduct(tradedAmount);
  if (deduction is DeductionExceedsOpen) return const MarkDoneRejected(MarkDoneRejection.exceedsOpenAmount);
  return MarkDoneAccepted(deduction);
}

/// The guide step to show, or null without an offer.
///
/// A step stored for another trade ([stepKey]) or not in my guide starts over at [TradeStep.agree]. A new
/// active card moves the guide on once, to the step after the card arrives. A buyer moved on that way goes
/// back to [TradeStep.receive] while the live card is of a method the trade no longer shares; a step chosen by
/// hand, [TradeStep.done] included, is never pulled back.
TradeStep? resolveTradeGuideStep({
  required MyOffer? myOffer,
  required TradeStepProgress? saved,
  required String stepKey,
  required String activeCardKey,
  required TradeReceiveStatus receiveStatus,
  required PayMethod? activeMethod,
  required List<PayMethod> sharedMethods,
}) {
  if (myOffer == null) return null;
  final side = myOffer.side;
  final steps = tradeStepsFor(side);
  final baseline = saved != null && saved.key == stepKey && isTradeStepAllowed(side, saved.step)
      ? saved
      : TradeStepProgress(key: stepKey, step: TradeStep.agree, card: '');
  final auto = side == Side.buy ? TradeStep.transfer : TradeStep.account;
  final moved =
      activeCardKey.isNotEmpty && activeCardKey != baseline.card && steps.indexOf(auto) > steps.indexOf(baseline.step);
  final step = moved ? auto : baseline.step;
  final stale =
      side == Side.buy &&
      receiveStatus == TradeReceiveStatus.live &&
      sharedMethods.isNotEmpty &&
      activeMethod != null &&
      !sharedMethods.contains(activeMethod);
  if (stale && moved && step == TradeStep.transfer) return TradeStep.receive;
  return step;
}
