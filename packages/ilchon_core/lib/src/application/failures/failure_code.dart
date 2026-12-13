/// The area of the app a failure belongs to.
enum FailureCategory {
  /// Relay connections and rooms.
  network,

  /// Device storage.
  storage,

  /// Lock, unlock and reset.
  lock,

  /// The key and the twelve words.
  identity,

  /// Connecting by QR.
  connect,

  /// Paying a lightning address.
  lnurl,

  /// Invoices and on-chain addresses.
  payment,

  /// Offers.
  offer,

  /// Trade rooms.
  trade,

  /// Settings.
  settings,

  /// The app as a whole.
  app,
}

/// How much a failure stops the person.
enum FailureSeverity {
  /// Nothing has to be done.
  info,

  /// Something needs attention; the app stays usable.
  warning,

  /// One action failed and can be done again or corrected.
  recoverable,

  /// The app cannot go on.
  blocking,
}

/// What can be done about a failure.
enum RecoveryAction {
  /// There is nothing to do.
  none,

  /// The person tries again.
  retryManual,

  /// The app tries again by itself.
  waitAutoRetry,

  /// Load the page again.
  reloadApp,

  /// Close the app and open it again.
  reopenApp,

  /// Look at the relay list.
  openRelaySettings,

  /// Paste an invoice from the wallet instead.
  pasteInvoiceManually,

  /// Lock with a PIN instead.
  switchToPinLock,

  /// Pass the lock again.
  reauthenticate,

  /// Reset the device and restore with the twelve words.
  resetAndRecoverWith12Words,

  /// Check what was entered or received.
  reviewAndConfirm,

  /// Copy the support log.
  copySupportLog,
}

/// Every failure the app can show, each with the key of its message.
enum AppFailureCode {
  /// The device is offline.
  netOffline('errNetOffline', FailureCategory.network),

  /// The profile is already open in another tab.
  netProfileOpenElsewhere('errNetProfileOpenElsewhere', FailureCategory.app),

  /// The environment cannot lock the profile.
  netLockUnsupported('errNetLockUnsupported', FailureCategory.app),

  /// The network store is full.
  netStorageFull('errNetStorageFull', FailureCategory.storage),

  /// The network store cannot be reached.
  netStorageUnavailable('errNetStorageUnavailable', FailureCategory.storage),

  /// The network store has an unreadable format.
  netStorageFormat('errNetStorageFormat', FailureCategory.storage),

  /// The network store is damaged.
  netStorageCorrupt('errNetStorageCorrupt', FailureCategory.storage),

  /// The running version does not match the stored data.
  netVersionMismatch('errNetVersionMismatch', FailureCategory.app),

  /// The room cannot be found; it is reopened in the background.
  netRoomMissing('errNetRoomMissing', FailureCategory.network),

  /// The room cannot be read; it is reopened in the background.
  netRoomUnreadable('errNetRoomUnreadable', FailureCategory.network),

  /// The room is busy with another operation.
  netRoomBusy('errNetRoomBusy', FailureCategory.network),

  /// The invite reference of the other person was not found.
  netPeerInviteRefNotFound('errNetPeerInviteRefNotFound', FailureCategory.connect),

  /// The invite reference of the other person is not valid.
  netPeerInviteRefInvalid('errNetPeerInviteRefInvalid', FailureCategory.connect),

  /// The invite has not been delivered yet.
  netInviteNotDelivered('errNetInviteNotDelivered', FailureCategory.connect),

  /// The invite has expired.
  netInviteExpired('errNetInviteExpired', FailureCategory.connect),

  /// The page must be loaded again.
  netReloadRequired('errNetReloadRequired', FailureCategory.app),

  /// A stored value cannot be read.
  storageDamaged('errStorageDamaged', FailureCategory.storage),

  /// The store cannot be reached.
  storageUnavailable('errStorageUnavailable', FailureCategory.storage),

  /// The browser refused to store more.
  storageQuota('errStorageQuota', FailureCategory.storage),

  /// The profile is locked.
  storageLocked('errStorageLocked', FailureCategory.storage),

  /// Another page changed the store, so this page must be loaded again.
  storageReloadRequired('errStorageReloadRequired', FailureCategory.storage),

  /// A damaged value stops the start.
  damageBootError('errDamageBootError', FailureCategory.storage),

  /// A damaged value is recovered from the remote contact list copy.
  damageRecoverFromRemote('errDamageRecoverFromRemote', FailureCategory.storage),

  /// A damaged value is read so that less is sent.
  damageSafeSide('errDamageSafeSide', FailureCategory.storage),

  /// A damaged value is read as its default.
  damageDefaultValue('errDamageDefaultValue', FailureCategory.storage),

  /// The text is not a lightning address that may be asked.
  lnurlBadAddress('errLnurlBadAddress', FailureCategory.lnurl),

  /// The wallet service cannot be reached.
  lnurlUnreachable('errLnurlUnreachable', FailureCategory.lnurl),

  /// The wallet service gave no invoice that can be paid.
  lnurlRefused('errLnurlRefused', FailureCategory.lnurl),

  /// The amount is outside what the receiver takes.
  lnurlRange('errLnurlRange', FailureCategory.lnurl),

  /// The invoice is not the one that was asked for.
  lnurlMismatch('errLnurlMismatch', FailureCategory.lnurl),

  /// A lightning invoice was given where an on-chain address is needed.
  addressLightning('errAddressLightning', FailureCategory.payment),

  /// The address belongs to a test network.
  addressTestnet('errAddressTestnet', FailureCategory.payment),

  /// The address has a typing error.
  addressTypo('errAddressTypo', FailureCategory.payment),

  /// The kind of address is not supported.
  addressUnsupported('errAddressUnsupported', FailureCategory.payment),

  /// The text is not a mainnet bitcoin address.
  addressInvalid('errAddressInvalid', FailureCategory.payment),

  /// The invoice has expired.
  invoiceExpired('errInvoiceExpired', FailureCategory.payment),

  /// The invoice is not for bitcoin mainnet.
  invoiceNotMainnet('errInvoiceNotMainnet', FailureCategory.payment),

  /// The invoice carries no amount.
  invoiceNoAmount('errInvoiceNoAmount', FailureCategory.payment),

  /// The invoice expires soon.
  invoiceExpiringSoon('errInvoiceExpiringSoon', FailureCategory.payment),

  /// The PIN is too easy to guess.
  pinWeak('errPinWeak', FailureCategory.lock),

  /// The key was restored on another device.
  profileReplaced('errProfileReplaced', FailureCategory.identity),

  /// Reset left some data on the device.
  resetFailed('errResetFailed', FailureCategory.lock),

  /// The PIN is wrong.
  wrongPin('errWrongPin', FailureCategory.lock),

  /// The PIN may only be entered again later.
  pinWait('errPinWait', FailureCategory.lock),

  /// The passkey prompt was cancelled.
  passkeyCancelled('errPasskeyCancelled', FailureCategory.lock),

  /// The new passkey needs one more confirmation.
  passkeyConfirm('errPasskeyConfirm', FailureCategory.lock),

  /// The device cannot unlock with face or fingerprint.
  prfUnsupported('errPrfUnsupported', FailureCategory.lock),

  /// The stored key is damaged.
  lockCorrupt('errLockCorrupt', FailureCategory.lock),

  /// The earlier unlock check is too old.
  reauthRequired('errReauthRequired', FailureCategory.lock),

  /// Another tab already created a key.
  identityExists('errIdentityExists', FailureCategory.identity),

  /// The twelve words are not valid.
  invalidMnemonic('errInvalidMnemonic', FailureCategory.identity),

  /// A key was requested before it was prepared.
  notPrepared('errNotPrepared', FailureCategory.identity),

  /// Restore was requested before the words were checked.
  notChecked('errNotChecked', FailureCategory.identity),

  /// The scanned code has expired.
  connectExpired('errConnectExpired', FailureCategory.connect),

  /// The scanned code is not an ilchon code.
  connectInvalid('errConnectInvalid', FailureCategory.connect),

  /// The scanned code is the own code.
  connectSelfScan('errConnectSelfScan', FailureCategory.connect),

  /// Connecting took too long.
  connectTimeout('errConnectTimeout', FailureCategory.connect),

  /// Connecting failed because of the network.
  connectNetwork('errConnectNetwork', FailureCategory.connect),

  /// The chat message is too long.
  chatTooLong('errChatTooLong', FailureCategory.trade),

  /// The chat message was not sent.
  chatSendFailed('errChatSendFailed', FailureCategory.trade),

  /// The on-chain address was already sent in this room.
  onchainReused('errOnchainReused', FailureCategory.payment),

  /// No lightning address is set.
  noLightningAddress('errNoLightningAddress', FailureCategory.payment),

  /// There is no price to compute the amount with.
  noRate('errNoRate', FailureCategory.payment),

  /// The offer changed, so nothing was sent.
  offerChanged('errOfferChanged', FailureCategory.offer),

  /// The amount is above what can be traded.
  offerAmountTooMuch('errOfferAmountTooMuch', FailureCategory.offer),

  /// The offer terms are not valid.
  offerInvalid('errOfferInvalid', FailureCategory.offer),

  /// The done amount is above the open amount.
  tradeDoneTooMuch('errTradeDoneTooMuch', FailureCategory.trade),

  /// Marking the trade done was not saved.
  tradeDoneNotSaved('errTradeDoneNotSaved', FailureCategory.trade),

  /// The done record is saved and still has to be sent.
  tradeDoneSendPending('errTradeDoneSendPending', FailureCategory.trade),

  /// The relay list would be too short.
  tooFewRelays('errTooFewRelays', FailureCategory.settings),

  /// The relay list would be too long.
  tooManyRelays('errTooManyRelays', FailureCategory.settings),

  /// A setting was not saved.
  settingsSaveFailed('errSettingsSaveFailed', FailureCategory.settings),

  /// A screen stopped with an error.
  screenCrash('errScreenCrash', FailureCategory.app),

  /// Something failed without a known cause.
  unknown('errUnknown', FailureCategory.app);

  const AppFailureCode(this.arbKey, this.category);

  /// The key of the message in the localization files.
  final String arbKey;

  /// The area the failure belongs to.
  final FailureCategory category;
}
