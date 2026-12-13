/// The failures the app can show, and how each is recovered from and retried. Pure: nothing here
/// retries, shows or logs anything; callers read the policy and act on it.
///
/// ```dart
/// final code = failureCodeFromStorage(error.failure);
/// final policy = policyFor(code);
/// show(code.arbKey, policy.actions);
/// ```
library;

export 'failure_code.dart';
export 'failure_mappers.dart';
export 'failure_policy.dart';
