import '../../domain/lnaddress/lnaddress.dart';
import '../../domain/payments/payments.dart';
import '../../domain/protection/protection.dart';
import '../ports/net_types.dart';
import '../ports/secure_kv.dart';
import '../storage/stored_key.dart';
import 'failure_code.dart';
import 'failure_policy.dart';

/// The recovery and retry policy of [code].
FailurePolicy policyFor(AppFailureCode code) => switch (code) {
  AppFailureCode.netOffline => const FailurePolicy(
    severity: FailureSeverity.warning,
    actions: [RecoveryAction.waitAutoRetry, RecoveryAction.copySupportLog],
    retryPolicy: WaitForReconnect(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netProfileOpenElsewhere => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reopenApp, RecoveryAction.copySupportLog],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netLockUnsupported => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reopenApp, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netStorageFull => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.retryManual, RecoveryAction.copySupportLog],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netStorageUnavailable => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reopenApp, RecoveryAction.copySupportLog],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netStorageFormat => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reloadApp, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netStorageCorrupt => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.resetAndRecoverWith12Words, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netVersionMismatch => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reloadApp, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.netRoomMissing => const FailurePolicy(
    severity: FailureSeverity.warning,
    actions: [RecoveryAction.waitAutoRetry],
    retryPolicy: AutoBackoffRetry(initialDelay: Duration(minutes: 1), maxDelay: Duration(hours: 24)),
    showSupportLogAction: false,
  ),
  AppFailureCode.netRoomUnreadable => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.waitAutoRetry],
    retryPolicy: AutoBackoffRetry(initialDelay: Duration(minutes: 1), maxDelay: Duration(hours: 24)),
    showSupportLogAction: false,
  ),
  AppFailureCode.netRoomBusy => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.waitAutoRetry],
    retryPolicy: AutoBackoffRetry(initialDelay: Duration(seconds: 1), maxDelay: Duration(seconds: 30)),
    showSupportLogAction: false,
  ),
  AppFailureCode.netPeerInviteRefNotFound => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.netPeerInviteRefInvalid => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.netInviteNotDelivered => const FailurePolicy(
    severity: FailureSeverity.warning,
    actions: [RecoveryAction.waitAutoRetry, RecoveryAction.openRelaySettings],
    retryPolicy: AutoBackoffRetry(initialDelay: Duration(minutes: 1), maxDelay: Duration(hours: 24)),
    showSupportLogAction: false,
  ),
  AppFailureCode.netInviteExpired => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.netReloadRequired => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reloadApp, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.storageDamaged => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.resetAndRecoverWith12Words, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.storageUnavailable => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reopenApp, RecoveryAction.copySupportLog],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: true,
  ),
  AppFailureCode.storageQuota => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.retryManual, RecoveryAction.copySupportLog],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: true,
  ),
  AppFailureCode.storageLocked => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reauthenticate],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.storageReloadRequired => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reloadApp, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.damageBootError => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.resetAndRecoverWith12Words, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.damageRecoverFromRemote => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.waitAutoRetry],
    retryPolicy: WaitForReconnect(),
    showSupportLogAction: false,
  ),
  AppFailureCode.damageSafeSide => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.none],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.damageDefaultValue => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.none],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.lnurlBadAddress => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm, RecoveryAction.pasteInvoiceManually],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.lnurlUnreachable => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual, RecoveryAction.pasteInvoiceManually],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.lnurlRefused => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual, RecoveryAction.pasteInvoiceManually],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.lnurlRange => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm, RecoveryAction.pasteInvoiceManually],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.lnurlMismatch => const FailurePolicy(
    severity: FailureSeverity.warning,
    actions: [RecoveryAction.retryManual, RecoveryAction.pasteInvoiceManually],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.addressLightning => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.addressTestnet => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.addressTypo => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.addressUnsupported => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.addressInvalid => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.invoiceExpired => const FailurePolicy(
    severity: FailureSeverity.warning,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.invoiceNotMainnet => const FailurePolicy(
    severity: FailureSeverity.warning,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.invoiceNoAmount => const FailurePolicy(
    severity: FailureSeverity.warning,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.invoiceExpiringSoon => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.pinWeak => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.profileReplaced => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.resetAndRecoverWith12Words, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.resetFailed => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.retryManual, RecoveryAction.copySupportLog],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: true,
  ),
  AppFailureCode.wrongPin => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.pinWait => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.none],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.passkeyCancelled => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual, RecoveryAction.switchToPinLock],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.passkeyConfirm => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.prfUnsupported => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.switchToPinLock],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.lockCorrupt => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.resetAndRecoverWith12Words, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.reauthRequired => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reauthenticate],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.identityExists => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reloadApp],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.invalidMnemonic => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.notPrepared => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.notChecked => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.connectExpired => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.connectInvalid => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.connectSelfScan => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.connectTimeout => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.connectNetwork => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual, RecoveryAction.openRelaySettings],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.chatTooLong => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.chatSendFailed => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.onchainReused => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.noLightningAddress => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.reviewAndConfirm, RecoveryAction.pasteInvoiceManually],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.noRate => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual, RecoveryAction.pasteInvoiceManually],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.offerChanged => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.offerAmountTooMuch => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.offerInvalid => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.tradeDoneTooMuch => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.tradeDoneNotSaved => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.tradeDoneSendPending => const FailurePolicy(
    severity: FailureSeverity.info,
    actions: [RecoveryAction.waitAutoRetry],
    retryPolicy: AutoBackoffRetry(initialDelay: Duration(minutes: 1), maxDelay: Duration(minutes: 10)),
    showSupportLogAction: false,
  ),
  AppFailureCode.tooFewRelays => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.tooManyRelays => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.reviewAndConfirm],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: false,
  ),
  AppFailureCode.settingsSaveFailed => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: false,
  ),
  AppFailureCode.screenCrash => const FailurePolicy(
    severity: FailureSeverity.blocking,
    actions: [RecoveryAction.reloadApp, RecoveryAction.copySupportLog],
    retryPolicy: NoAutoRetry(),
    showSupportLogAction: true,
  ),
  AppFailureCode.unknown => const FailurePolicy(
    severity: FailureSeverity.recoverable,
    actions: [RecoveryAction.retryManual, RecoveryAction.copySupportLog],
    retryPolicy: ManualRetryOnly(),
    showSupportLogAction: true,
  ),
};

/// The code of a network port failure.
AppFailureCode failureCodeFromNet(NetFailure failure) => switch (failure) {
  NetFailure.offline => AppFailureCode.netOffline,
  NetFailure.profileOpenElsewhere => AppFailureCode.netProfileOpenElsewhere,
  NetFailure.lockUnsupported => AppFailureCode.netLockUnsupported,
  NetFailure.storageFull => AppFailureCode.netStorageFull,
  NetFailure.storageUnavailable => AppFailureCode.netStorageUnavailable,
  NetFailure.storageFormat => AppFailureCode.netStorageFormat,
  NetFailure.storageCorrupt => AppFailureCode.netStorageCorrupt,
  NetFailure.versionMismatch => AppFailureCode.netVersionMismatch,
  NetFailure.roomMissing => AppFailureCode.netRoomMissing,
  NetFailure.roomUnreadable => AppFailureCode.netRoomUnreadable,
  NetFailure.roomBusy => AppFailureCode.netRoomBusy,
  NetFailure.peerInviteRefNotFound => AppFailureCode.netPeerInviteRefNotFound,
  NetFailure.peerInviteRefInvalid => AppFailureCode.netPeerInviteRefInvalid,
  NetFailure.inviteNotDelivered => AppFailureCode.netInviteNotDelivered,
  NetFailure.inviteExpired => AppFailureCode.netInviteExpired,
  NetFailure.reloadRequired => AppFailureCode.netReloadRequired,
};

/// The code of a storage failure.
AppFailureCode failureCodeFromStorage(StorageFailure failure) => switch (failure) {
  StorageFailure.damaged => AppFailureCode.storageDamaged,
  StorageFailure.unavailable => AppFailureCode.storageUnavailable,
  StorageFailure.quota => AppFailureCode.storageQuota,
  StorageFailure.locked => AppFailureCode.storageLocked,
  StorageFailure.reloadRequired => AppFailureCode.storageReloadRequired,
};

/// The code of a damaged stored value handled by a damage policy.
AppFailureCode failureCodeFromDamage(DamagePolicy policy) => switch (policy) {
  DamagePolicy.bootError => AppFailureCode.damageBootError,
  DamagePolicy.recoverFromRemote => AppFailureCode.damageRecoverFromRemote,
  DamagePolicy.safeSide => AppFailureCode.damageSafeSide,
  DamagePolicy.defaultValue => AppFailureCode.damageDefaultValue,
};

/// The code of a lightning address failure.
AppFailureCode failureCodeFromLnurl(LnurlFailureCode failure) => switch (failure) {
  LnurlFailureCode.badAddress => AppFailureCode.lnurlBadAddress,
  LnurlFailureCode.unreachable => AppFailureCode.lnurlUnreachable,
  LnurlFailureCode.refused => AppFailureCode.lnurlRefused,
  LnurlFailureCode.range => AppFailureCode.lnurlRange,
  LnurlFailureCode.mismatch => AppFailureCode.lnurlMismatch,
};

/// The code of an on-chain address problem.
AppFailureCode failureCodeFromAddressProblem(AddressProblem problem) => switch (problem) {
  AddressProblem.lightning => AppFailureCode.addressLightning,
  AddressProblem.testnet => AppFailureCode.addressTestnet,
  AddressProblem.typo => AppFailureCode.addressTypo,
  AddressProblem.unsupported => AppFailureCode.addressUnsupported,
  AddressProblem.invalid => AppFailureCode.addressInvalid,
};

/// The code of an invoice issue.
AppFailureCode failureCodeFromInvoiceIssue(InvoiceIssue issue) => switch (issue) {
  InvoiceIssue.expired => AppFailureCode.invoiceExpired,
  InvoiceIssue.notMainnet => AppFailureCode.invoiceNotMainnet,
  InvoiceIssue.noAmount => AppFailureCode.invoiceNoAmount,
  InvoiceIssue.expiringSoon => AppFailureCode.invoiceExpiringSoon,
};

/// The code of a PIN problem.
AppFailureCode failureCodeFromPinProblem(PinProblem problem) => switch (problem) {
  PinProblem.weak => AppFailureCode.pinWeak,
};

/// The descriptor of [failure], keeping the amounts the receiver takes.
FailureDescriptor describeLnurlFailure(LnurlFailure failure) {
  final code = failureCodeFromLnurl(failure.code);
  return FailureDescriptor(code: code, policy: policyFor(code), minSats: failure.minSats, maxSats: failure.maxSats);
}
