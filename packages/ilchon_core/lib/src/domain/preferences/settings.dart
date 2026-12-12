import '../shared/currency.dart';
import '../shared/lang.dart';
import '../shared/web_text.dart';

/// The ordering used for preference lists.
enum PreferenceSort {
  /// Sort by amount.
  amount,

  /// Sort by fee.
  fee,
}

/// An automatic relock delay in minutes.
enum RelockMinutes {
  /// Relock after one minute.
  one(1),

  /// Relock after five minutes.
  five(5),

  /// Relock after fifteen minutes.
  fifteen(15),

  /// Relock after thirty minutes.
  thirty(30);

  /// Creates a relock delay.
  const RelockMinutes(this.minutes);

  /// The delay in minutes.
  final int minutes;

  /// Finds the matching delay, or returns null when [value] is unsupported.
  static RelockMinutes? tryFromInt(int value) {
    for (final relock in values) {
      if (relock.minutes == value) return relock;
    }
    return null;
  }
}

/// User settings, with sensitive Lightning address values hidden from string output.
final class AppSettings {
  /// Creates settings with defaults for fields not supplied.
  const AppSettings.defaults({
    this.lang,
    this.sort = PreferenceSort.amount,
    this.relockMin = RelockMinutes.five,
    this.relays,
    this.relayAuto = true,
    this.currency,
    this.push = false,
  }) : lnAddress = null;

  const AppSettings._({
    required this.lang,
    required this.sort,
    required this.relockMin,
    required this.relays,
    required this.relayAuto,
    required this.lnAddress,
    required this.currency,
    required this.push,
  });

  /// The selected interface language, or null to follow the app's language choice.
  final Lang? lang;

  /// How preferences are sorted.
  final PreferenceSort sort;

  /// The inactivity delay before relocking.
  final RelockMinutes relockMin;

  /// A custom relay list, or null to use the configured default relays.
  final List<String>? relays;

  /// Whether default relays may be used when chosen relays are unreachable.
  final bool relayAuto;

  /// The Lightning address saved after successful verification.
  final String? lnAddress;

  /// The selected fiat currency, or null to use the language-based default.
  final Currency? currency;

  /// Whether push notifications are enabled.
  final bool push;

  /// Returns a copy updated with the provided patch.
  AppSettings applyPatch(SettingsPatch patch) => AppSettings._(
    lang: patch.lang ?? lang,
    sort: patch.sort ?? sort,
    relockMin: patch.relockMin ?? relockMin,
    relays: patch.clearRelays ? null : patch.relays ?? relays,
    relayAuto: patch.relayAuto ?? relayAuto,
    lnAddress: lnAddress,
    currency: patch.currency ?? currency,
    push: patch.push ?? push,
  );

  /// Returns a copy with a verified Lightning address, trimmed or cleared.
  AppSettings withVerifiedLnAddress(String? verifiedAddress) {
    final trimmed = verifiedAddress == null ? null : trimJsWhitespace(verifiedAddress);
    return AppSettings._(
      lang: lang,
      sort: sort,
      relockMin: relockMin,
      relays: relays,
      relayAuto: relayAuto,
      lnAddress: trimmed == null || trimmed.isEmpty ? null : trimmed,
      currency: currency,
      push: push,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      lang == other.lang &&
      sort == other.sort &&
      relockMin == other.relockMin &&
      _listEquals(relays, other.relays) &&
      relayAuto == other.relayAuto &&
      lnAddress == other.lnAddress &&
      currency == other.currency &&
      push == other.push;

  @override
  int get hashCode => Object.hash(
    lang,
    sort,
    relockMin,
    relays == null ? null : Object.hashAll(relays!),
    relayAuto,
    lnAddress,
    currency,
    push,
  );

  @override
  String toString() => 'AppSettings(<redacted>)';
}

/// An update to settings that cannot modify the verified Lightning address.
final class SettingsPatch {
  /// Creates a settings patch; [clearRelays] restores the default relay list.
  const SettingsPatch({
    this.lang,
    this.sort,
    this.relockMin,
    this.relays,
    this.clearRelays = false,
    this.relayAuto,
    this.currency,
    this.push,
  });

  /// A replacement interface language.
  final Lang? lang;

  /// A replacement preference ordering.
  final PreferenceSort? sort;

  /// A replacement relock delay.
  final RelockMinutes? relockMin;

  /// A replacement custom relay list.
  final List<String>? relays;

  /// Whether to restore the default relay list.
  final bool clearRelays;

  /// A replacement relay fallback policy.
  final bool? relayAuto;

  /// A replacement currency.
  final Currency? currency;

  /// A replacement push-notification setting.
  final bool? push;
}

bool _listEquals(List<String>? left, List<String>? right) {
  if (identical(left, right)) return true;
  if (left == null || right == null || left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
