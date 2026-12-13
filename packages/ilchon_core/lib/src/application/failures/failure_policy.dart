import '../../domain/shared/instant.dart';
import 'failure_code.dart';

/// Whether and when an operation is tried again after a failure.
sealed class RetryPolicy {
  /// A retry policy.
  const RetryPolicy();
}

/// The operation is not tried again as it is.
final class NoAutoRetry extends RetryPolicy {
  /// No automatic retry.
  const NoAutoRetry();

  @override
  bool operator ==(Object other) => other is NoAutoRetry;

  @override
  int get hashCode => (NoAutoRetry).hashCode;
}

/// The operation is tried again only when the person asks.
final class ManualRetryOnly extends RetryPolicy {
  /// Retry on request only.
  const ManualRetryOnly();

  @override
  bool operator ==(Object other) => other is ManualRetryOnly;

  @override
  int get hashCode => (ManualRetryOnly).hashCode;
}

/// The app tries again by itself, waiting longer each time.
final class AutoBackoffRetry extends RetryPolicy {
  /// Retries starting after [initialDelay], never waiting longer than [maxDelay].
  const AutoBackoffRetry({required this.initialDelay, required this.maxDelay, this.maxAttempts});

  /// The wait before the first retry.
  final Duration initialDelay;

  /// The longest wait between two retries.
  final Duration maxDelay;

  /// The most retries made, or null for no limit.
  final int? maxAttempts;

  @override
  bool operator ==(Object other) =>
      other is AutoBackoffRetry &&
      other.initialDelay == initialDelay &&
      other.maxDelay == maxDelay &&
      other.maxAttempts == maxAttempts;

  @override
  int get hashCode => Object.hash(initialDelay, maxDelay, maxAttempts);
}

/// The operation may be tried again from the time in [FailureDescriptor.waitUntil].
final class WaitUntilTime extends RetryPolicy {
  /// Wait for a time.
  const WaitUntilTime();

  @override
  bool operator ==(Object other) => other is WaitUntilTime;

  @override
  int get hashCode => (WaitUntilTime).hashCode;
}

/// The app tries again when the connection is back.
final class WaitForReconnect extends RetryPolicy {
  /// Wait for the connection.
  const WaitForReconnect();

  @override
  bool operator ==(Object other) => other is WaitForReconnect;

  @override
  int get hashCode => (WaitForReconnect).hashCode;
}

/// How a failure is shown and recovered from.
final class FailurePolicy {
  /// A policy of [severity] offering [actions] and retrying by [retryPolicy].
  const FailurePolicy({
    required this.severity,
    required this.actions,
    required this.retryPolicy,
    required this.showSupportLogAction,
  });

  /// How much the failure stops the person.
  final FailureSeverity severity;

  /// What can be done, the main action first.
  final List<RecoveryAction> actions;

  /// Whether and when the operation is tried again.
  final RetryPolicy retryPolicy;

  /// Whether the button that copies the support log is shown.
  final bool showSupportLogAction;

  @override
  bool operator ==(Object other) =>
      other is FailurePolicy &&
      other.severity == severity &&
      other.retryPolicy == retryPolicy &&
      other.showSupportLogAction == showSupportLogAction &&
      other.actions.length == actions.length &&
      Iterable<int>.generate(actions.length).every((i) => other.actions[i] == actions[i]);

  @override
  int get hashCode => Object.hash(severity, Object.hashAll(actions), retryPolicy, showSupportLogAction);
}

/// One failure as it happened: its code, its policy and the values its message needs.
final class FailureDescriptor {
  /// A failure of [code] handled by [policy].
  const FailureDescriptor({
    required this.code,
    required this.policy,
    this.minSats,
    this.maxSats,
    this.maxLength,
    this.waitUntil,
  });

  /// What failed.
  final AppFailureCode code;

  /// How it is shown and recovered from.
  final FailurePolicy policy;

  /// The least amount accepted, in sats.
  final int? minSats;

  /// The most amount accepted, in sats.
  final int? maxSats;

  /// The longest text accepted, in characters.
  final int? maxLength;

  /// The time from which the operation may be tried again.
  final Instant? waitUntil;

  @override
  bool operator ==(Object other) =>
      other is FailureDescriptor &&
      other.code == code &&
      other.policy == policy &&
      other.minSats == minSats &&
      other.maxSats == maxSats &&
      other.maxLength == maxLength &&
      other.waitUntil == waitUntil;

  @override
  int get hashCode => Object.hash(code, policy, minSats, maxSats, maxLength, waitUntil);

  // Amounts and times stay out so that a logged descriptor names only the kind of failure.
  @override
  String toString() => 'FailureDescriptor(${code.name})';
}
