/// The 6-digit PIN: which ones are allowed and what a wrong one costs.
library;

/// Why a PIN cannot be used.
enum PinProblem {
  /// Not 6 ASCII digits, or 6 equal digits, or a run that goes up or down by one at every step.
  weak,
}

/// What is wrong with [pin] as a new PIN, or null when it is allowed. Full-width digits are not ASCII
/// digits. A run does not wrap around: `012345` and `987654` are runs, `890123` is not.
PinProblem? pinProblem(String pin) {
  if (pin.length != 6) return PinProblem.weak;
  for (var i = 0; i < 6; i++) {
    final code = pin.codeUnitAt(i);
    if (code < 0x30 || code > 0x39) return PinProblem.weak;
  }
  final step = pin.codeUnitAt(1) - pin.codeUnitAt(0);
  if (step == 0 || step == 1 || step == -1) {
    var uniform = true;
    for (var i = 2; i < 6; i++) {
      if (pin.codeUnitAt(i) - pin.codeUnitAt(i - 1) != step) {
        uniform = false;
        break;
      }
    }
    if (uniform) return PinProblem.weak;
  }
  return null;
}

/// How long the next PIN try waits after [failures] wrong ones: nothing up to 4, then 30 seconds,
/// 1 minute, 5 minutes, 15 minutes, and 60 minutes from the ninth on.
Duration pinWaitAfter(int failures) => switch (failures) {
  <= 4 => Duration.zero,
  5 => const Duration(seconds: 30),
  6 => const Duration(minutes: 1),
  7 => const Duration(minutes: 5),
  8 => const Duration(minutes: 15),
  _ => const Duration(minutes: 60),
};
