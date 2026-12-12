/// What happens to one stored key whose value is found damaged on read.
enum DamagePolicy {
  /// The start ends in `error(storage-damaged)`; only reset or recovery from the twelve words leaves it.
  bootError,

  /// The value is read as empty and recovered from the remote contact list copy.
  recoverFromRemote,

  /// The value is not replaced by its default: it is read so that less is sent.
  safeSide,

  /// The value is read as its default; only the key name goes to the support log.
  defaultValue,
}

/// Every key the core stores, with what a damaged value of it means.
///
/// The `meta:` keys are plain text in the lock store, next to the lock record, so they are read before
/// unlocking. Every other key is in `SecureKv`.
///
/// A key written by `<name>` placeholders stands for one key per contact, room or offer.
enum StoredKey {
  /// The old ciphertext copy kept while a stored format is being migrated, with its key count and digest.
  metaSnapshot('meta:snapshot', DamagePolicy.bootError),

  /// The stored format number, a plain ASCII number outside the encrypted store.
  metaSchema('meta:schema', DamagePolicy.bootError),

  /// The mark that this identity was replaced on another device.
  metaReplaced('meta:replaced', DamagePolicy.bootError),

  /// The identity: its twelve words and public key.
  idRecord('id:record', DamagePolicy.bootError),

  /// A contact.
  relContact('rel:c:<pk>', DamagePolicy.recoverFromRemote),

  /// A deleted contact.
  relTombstone('rel:t:<pk>', DamagePolicy.recoverFromRemote),

  /// The scan record of a contact being made.
  relScan('rel:scan:<pk>', DamagePolicy.defaultValue),

  /// The invite codes made and used.
  relCodes('rel:codes', DamagePolicy.safeSide),

  /// A confirmation `hello` still to be sent.
  relConfirm('rel:confirm:<pk>', DamagePolicy.defaultValue),

  /// The invites already joined.
  relJoined('rel:joined', DamagePolicy.safeSide),

  /// The message kinds a contact reads.
  relReads('rel:reads:<pk>', DamagePolicy.defaultValue),

  /// The message kinds this device last told its contacts it reads.
  relMyReads('rel:myreads', DamagePolicy.defaultValue),

  /// The channel fields of a contact.
  channel('ch:<pk>', DamagePolicy.safeSide),

  /// This device's own offer.
  offerMine('of:mine', DamagePolicy.safeSide),

  /// The last notice number sent.
  offerSeq('of:seq', DamagePolicy.safeSide),

  /// What an offer's audience entry for one contact holds.
  offerAudience('of:aud:<offerId>:<pk>', DamagePolicy.safeSide),

  /// The last offer notice handed to one contact's room.
  offerOut('of:out:<pk>', DamagePolicy.safeSide),

  /// The mark that a contact is left out of offers; its value is empty.
  offerExcluded('of:ex:<pk>', DamagePolicy.safeSide),

  /// The offer a contact sent.
  offerIn('of:in:<pk>', DamagePolicy.defaultValue),

  /// The messages of one trade room.
  tradeRoom('tr:room:<pk>', DamagePolicy.defaultValue),

  /// The guided step of a trade.
  tradeStep('tr:step:<pk>', DamagePolicy.defaultValue),

  /// The ids of messages already taken in.
  inboxSeen('in:seen', DamagePolicy.defaultValue),

  /// The outgoing messages of a room not yet published.
  outboxPending('ob:pending:<roomId>', DamagePolicy.safeSide),

  /// When the contact list was last published.
  recoveryListAt('rc:listAt', DamagePolicy.defaultValue),

  /// The state of the contact list copy being synchronized.
  recoveryListSync('rc:listSync', DamagePolicy.defaultValue),

  /// The mark that a newer contact list version was met.
  recoveryListNewer('rc:listNewer', DamagePolicy.defaultValue),

  /// The settings.
  settings('pf:settings', DamagePolicy.defaultValue),

  /// The screen memo.
  uiMemo('ui:memo', DamagePolicy.defaultValue);

  const StoredKey(this.pattern, this.onDamage);

  /// The key, with `<name>` where the key changes per contact, room or offer.
  final String pattern;

  /// What a damaged value of this key means.
  final DamagePolicy onDamage;

  /// Whether [key] is a key of this kind.
  bool matches(String key) {
    final want = pattern.split(':');
    final have = key.split(':');
    if (want.length != have.length) return false;
    for (var i = 0; i < want.length; i++) {
      final part = have[i];
      final matches = switch (want[i]) {
        '<pk>' => part.length == 64 && _isLowerHex(part),
        '<offerId>' => part.length == 32 && _isLowerHex(part),
        '<roomId>' => _isLowerHex(part),
        final literal => literal == part,
      };
      if (!matches) return false;
    }
    return true;
  }

  /// The kind of [key], or null when the core does not store such a key.
  static StoredKey? of(String key) {
    for (final kind in values) {
      if (kind.matches(key)) return kind;
    }
    return null;
  }
}

final _lowerHex = RegExp(r'^[0-9a-f]+$');

bool _isLowerHex(String part) => _lowerHex.matchAsPrefix(part)?.end == part.length;
