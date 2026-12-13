@Tags(['web'])
library;

import 'package:ilchon_core/src/application/failures/failures.dart';
import 'package:ilchon_core/src/application/ports/net_types.dart';
import 'package:ilchon_core/src/application/ports/secure_kv.dart';
import 'package:ilchon_core/src/application/storage/stored_key.dart';
import 'package:ilchon_core/src/domain/lnaddress/lnaddress.dart';
import 'package:ilchon_core/src/domain/payments/payments.dart';
import 'package:ilchon_core/src/domain/protection/protection.dart';
import 'package:test/test.dart';

void main() {
  test('every code has a policy, an action and its own message key', () {
    final keys = <String>{};
    for (final code in AppFailureCode.values) {
      final policy = policyFor(code);
      expect(code.arbKey, isNotEmpty, reason: code.name);
      expect(keys.add(code.arbKey), isTrue, reason: code.name);
      expect(policy.actions, isNotEmpty, reason: code.name);
      // A PIN wait is the one failure the person can only sit out.
      if (policy.severity != FailureSeverity.info && code != AppFailureCode.pinWait) {
        expect(policy.actions.first, isNot(RecoveryAction.none), reason: code.name);
      }
    }
  });

  test('the support log button and its action go together', () {
    for (final code in AppFailureCode.values) {
      final policy = policyFor(code);
      expect(policy.actions.contains(RecoveryAction.copySupportLog), policy.showSupportLogAction, reason: code.name);
      if (policy.severity == FailureSeverity.blocking) {
        expect(policy.showSupportLogAction, isTrue, reason: code.name);
      }
    }
  });

  test('every source enum maps to its own code', () {
    final mapped = [
      ...NetFailure.values.map(failureCodeFromNet),
      ...StorageFailure.values.map(failureCodeFromStorage),
      ...DamagePolicy.values.map(failureCodeFromDamage),
      ...LnurlFailureCode.values.map(failureCodeFromLnurl),
      ...AddressProblem.values.map(failureCodeFromAddressProblem),
      ...InvoiceIssue.values.map(failureCodeFromInvoiceIssue),
      ...PinProblem.values.map(failureCodeFromPinProblem),
    ];
    expect(mapped.toSet(), hasLength(mapped.length));
  });

  test('sending, invoice lookup, lock and reset are never retried by the app', () {
    final manual = [
      AppFailureCode.chatSendFailed,
      ...LnurlFailureCode.values.map(failureCodeFromLnurl),
      for (final code in AppFailureCode.values)
        if (code.category == FailureCategory.lock) code,
      AppFailureCode.storageLocked,
    ];
    for (final code in manual) {
      expect(policyFor(code).retryPolicy, anyOf(isA<ManualRetryOnly>(), isA<NoAutoRetry>()), reason: code.name);
    }
  });

  test('connection and delivery failures are retried by the app', () {
    for (final code in [
      AppFailureCode.netOffline,
      AppFailureCode.netRoomMissing,
      AppFailureCode.netRoomBusy,
      AppFailureCode.netInviteNotDelivered,
      AppFailureCode.tradeDoneSendPending,
    ]) {
      expect(policyFor(code).retryPolicy, anyOf(isA<AutoBackoffRetry>(), isA<WaitForReconnect>()), reason: code.name);
    }
  });

  test('damage and replacement offer reset and restore', () {
    for (final code in [
      AppFailureCode.storageDamaged,
      AppFailureCode.damageBootError,
      AppFailureCode.profileReplaced,
      AppFailureCode.lockCorrupt,
    ]) {
      expect(policyFor(code).actions, contains(RecoveryAction.resetAndRecoverWith12Words), reason: code.name);
    }
  });

  test('a required reload offers the reload', () {
    for (final code in [AppFailureCode.netReloadRequired, AppFailureCode.storageReloadRequired]) {
      expect(policyFor(code).actions, contains(RecoveryAction.reloadApp), reason: code.name);
    }
  });

  test('an amount outside the range keeps the limits of the receiver', () {
    final descriptor = describeLnurlFailure(const LnurlFailure(LnurlFailureCode.range, minSats: 10, maxSats: 500));
    expect(descriptor.code, AppFailureCode.lnurlRange);
    expect(descriptor.minSats, 10);
    expect(descriptor.maxSats, 500);
    expect(descriptor.policy, policyFor(AppFailureCode.lnurlRange));
  });

  test('a descriptor prints only its code', () {
    final descriptor = describeLnurlFailure(const LnurlFailure(LnurlFailureCode.range, minSats: 10, maxSats: 500));
    expect(descriptor.toString(), 'FailureDescriptor(lnurlRange)');
  });
}
