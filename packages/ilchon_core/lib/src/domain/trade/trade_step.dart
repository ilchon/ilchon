import '../wire/messages.dart';

/// A step of the trade guide.
enum TradeStep {
  /// Agree on the trade.
  agree,

  /// The buyer sends where they receive bitcoin.
  receive,

  /// The buyer sends the fiat.
  transfer,

  /// The seller shares the account to be paid into.
  account,

  /// The seller checks the fiat arrived.
  verify,

  /// The seller pays the bitcoin.
  pay,

  /// The trade is finished.
  done,
}

/// The guide of a buyer, in order.
const List<TradeStep> buyTradeSteps = [TradeStep.agree, TradeStep.receive, TradeStep.transfer, TradeStep.done];

/// The guide of a seller, in order.
const List<TradeStep> sellTradeSteps = [
  TradeStep.agree,
  TradeStep.account,
  TradeStep.verify,
  TradeStep.pay,
  TradeStep.done,
];

/// The guide of whoever trades on [side], in order.
List<TradeStep> tradeStepsFor(Side side) => switch (side) {
  Side.buy => buyTradeSteps,
  Side.sell => sellTradeSteps,
};

/// Whether [step] is part of the guide of [side].
bool isTradeStepAllowed(Side side, TradeStep step) => tradeStepsFor(side).contains(step);

/// The guide step stored for one contact under `tr:step:<pk>`.
final class TradeStepProgress {
  /// [step], stored for the trade [key] while [card] was the active card.
  const TradeStepProgress({required this.key, required this.step, required this.card});

  /// Which trade the step belongs to: a new trade does not inherit it.
  final String key;

  /// The step reached.
  final TradeStep step;

  /// The key of the active card when the step was stored, empty when there was none.
  final String card;

  @override
  bool operator ==(Object other) =>
      other is TradeStepProgress && other.key == key && other.step == step && other.card == card;

  @override
  int get hashCode => Object.hash(key, step, card);

  @override
  String toString() => 'TradeStepProgress(step: ${step.name})';
}
