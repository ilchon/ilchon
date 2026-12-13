import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../shared/ids.dart';
import '../shared/instant.dart';
import '../shared/web_text.dart';

/// A contact as the list holds it.
final class ListedContact {
  /// A contact with these fields.
  const ListedContact(this.pubkey, this.name, this.createdAt);

  /// Their public key: 64 lowercase hex characters.
  final String pubkey;

  /// My name for them.
  final String name;

  /// When the contact was made, in milliseconds since 1970-01-01 UTC. A copy may carry a fraction.
  final num createdAt;
}

/// A deleted contact as the list holds it.
final class ListedDeletion {
  /// A deletion with these fields.
  const ListedDeletion(this.pubkey, this.deletedAt);

  /// The public key of the deleted contact: 64 lowercase hex characters.
  final String pubkey;

  /// When the contact was deleted, in milliseconds since 1970-01-01 UTC. A copy may carry a fraction.
  final num deletedAt;
}

/// What one copy of my contact list holds.
final class ContactList {
  /// A list with these entries.
  const ContactList({required this.contacts, required this.deleted});

  /// My contacts.
  final List<ListedContact> contacts;

  /// My deleted contacts.
  final List<ListedDeletion> deleted;
}

/// The changes that merging one copy makes to my list.
final class MergePlan {
  /// A plan with these changes.
  const MergePlan({required this.add, required this.revive, required this.remove, required this.tombstones});

  /// Contacts new to my list.
  final List<ListedContact> add;

  /// Deleted contacts that become contacts again.
  final List<ListedContact> revive;

  /// Contacts that the copy deleted at or after the time they were made.
  final List<ListedDeletion> remove;

  /// Deletions to record, or whose time becomes later.
  final List<ListedDeletion> tombstones;
}

/// The digest of a list with no entries.
const String emptyDigest = 'f0516b7dad2fbef711c7e4e74d63664f120214f494ba5889dab847d10c34c674';

/// A contact list that is too big to be written.
final class ListTooBig implements Exception {
  /// A list that does not fit.
  const ListTooBig();

  @override
  String toString() => 'list-too-big';
}

/// The text of [list], padded with spaces to exactly 32,768 UTF-8 bytes, entries sorted by public key.
/// Throws [ListTooBig] when the list does not fit even without padding: no entry is ever left out.
String encodeList(ContactList list) {
  final c = _sortedByPubkey(list.contacts, (entry) => entry.pubkey);
  final d = _sortedByPubkey(list.deleted, (entry) => entry.pubkey);
  final head = '{"v":1,"c":${_encodeContacts(c)},"d":${_encodeDeletions(d)},"p":""}';
  final size = webUtf8Encode(head).length;
  if (size > _listBytes) throw const ListTooBig();
  // The pad is the last value: open its closing `"}` and fill with one-byte spaces.
  return '${head.substring(0, head.length - 2)}${' ' * (_listBytes - size)}"}';
}

/// Reads one decrypted copy, entries sorted by public key and names trimmed. Null, and the copy is dropped
/// whole, when anything in it is off: among others a wrong size, an entry of the wrong shape, an entry for
/// [myPubkey] or a time more than 10 minutes after [now].
ContactList? decodeList(String payload, String myPubkey, Instant now) {
  if (webUtf8Encode(payload).length != _listBytes) return null;
  final Object? raw;
  try {
    raw = jsonDecode(payload);
  } on FormatException {
    return null;
  }
  if (raw is! Map<String, Object?>) return null;
  final v = raw['v'];
  final c = raw['c'];
  final d = raw['d'];
  final p = raw['p'];
  if (v is! num || v != 1) return null;
  if (p is! String || !_isSpaces(p)) return null;
  if (c is! List<Object?> || d is! List<Object?>) return null;
  if (c.length > _listEntriesMax || d.length > _listEntriesMax) return null;

  final latest = now.epochMs + _listFutureMs;
  final contacts = <String, ListedContact>{};
  for (final entry in c) {
    if (entry case [final String pk, final String name, final num createdAt]) {
      if (!isHex64(pk) || pk == myPubkey || !_isTime(createdAt, latest)) return null;
      final clean = trimJsWhitespace(name);
      if (clean.length > _nameMax) return null;
      contacts.putIfAbsent(pk, () => ListedContact(pk, clean, createdAt));
    } else {
      return null;
    }
  }

  final deleted = <String, ListedDeletion>{};
  for (final entry in d) {
    if (entry case [final String pk, final num deletedAt]) {
      if (!isHex64(pk) || pk == myPubkey || !_isTime(deletedAt, latest)) return null;
      deleted.putIfAbsent(pk, () => ListedDeletion(pk, deletedAt));
    } else {
      return null;
    }
  }

  for (final entry in deleted.entries.toList()) {
    final pk = entry.key;
    final contact = contacts[pk];
    if (contact == null) continue;
    if (entry.value.deletedAt >= contact.createdAt) {
      contacts.remove(pk);
    } else {
      deleted.remove(pk);
    }
  }

  return ContactList(
    contacts: _sortedByPubkey(contacts.values.toList(), (entry) => entry.pubkey),
    deleted: _sortedByPubkey(deleted.values.toList(), (entry) => entry.pubkey),
  );
}

/// The SHA-256 hex of the entries: equal for two lists with the same content, whatever their order.
String digest(List<ListedContact> contacts, List<ListedDeletion> deleted) {
  final c = _sortedByPubkey(contacts, (entry) => entry.pubkey);
  final d = _sortedByPubkey(deleted, (entry) => entry.pubkey);
  final view = '{"c":${_encodeContacts(c)},"d":${_encodeDeletions(d)}}';
  return sha256.convert(webUtf8Encode(view)).toString();
}

/// What merging [copy] into [local] changes. Per public key the later fact wins, and at the same time the
/// deletion wins; a contact on both sides keeps my name.
MergePlan mergeInto(ContactList local, ContactList copy) {
  final add = <ListedContact>[];
  final revive = <ListedContact>[];
  final remove = <ListedDeletion>[];
  final tombstones = <ListedDeletion>[];
  final myC = {for (final entry in local.contacts) entry.pubkey: entry};
  final myD = {for (final entry in local.deleted) entry.pubkey: entry};

  for (final entry in copy.contacts) {
    if (myC.containsKey(entry.pubkey)) continue;
    final tomb = myD[entry.pubkey];
    if (tomb != null) {
      if (entry.createdAt > tomb.deletedAt) revive.add(entry);
      continue;
    }
    add.add(entry);
  }

  for (final entry in copy.deleted) {
    final contact = myC[entry.pubkey];
    if (contact != null) {
      if (entry.deletedAt >= contact.createdAt) remove.add(entry);
      continue;
    }
    final tomb = myD[entry.pubkey];
    if (tomb != null) {
      if (entry.deletedAt > tomb.deletedAt) tombstones.add(entry);
      continue;
    }
    tombstones.add(entry);
  }

  return MergePlan(add: add, revive: revive, remove: remove, tombstones: tombstones);
}

/// [local] after the changes of [plan], entries sorted by public key.
ContactList applyPlanTo(ContactList local, MergePlan plan) {
  final c = {for (final entry in local.contacts) entry.pubkey: entry};
  final d = {for (final entry in local.deleted) entry.pubkey: entry};
  for (final entry in [...plan.add, ...plan.revive]) {
    d.remove(entry.pubkey);
    c[entry.pubkey] = entry;
  }
  for (final entry in plan.remove) {
    c.remove(entry.pubkey);
    d[entry.pubkey] = entry;
  }
  for (final entry in plan.tombstones) {
    final current = d[entry.pubkey]?.deletedAt ?? 0;
    d[entry.pubkey] = ListedDeletion(entry.pubkey, math.max(entry.deletedAt, current));
  }
  return ContactList(
    contacts: _sortedByPubkey(c.values.toList(), (entry) => entry.pubkey),
    deleted: _sortedByPubkey(d.values.toList(), (entry) => entry.pubkey),
  );
}

const int _listBytes = 32768;
const int _listEntriesMax = 2000;
const int _listFutureMs = 10 * 60000;
const int _nameMax = 40;

/// Sorts a copy of [items] by UTF-16 pubkey order, keeping equal keys in input order across all targets.
List<T> _sortedByPubkey<T>(List<T> items, String Function(T) pubkeyOf) {
  if (items.length < 2) return items.toList();
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((a, b) {
    final order = pubkeyOf(a.$2).compareTo(pubkeyOf(b.$2));
    return order != 0 ? order : a.$1.compareTo(b.$1);
  });
  return [for (final (_, item) in indexed) item];
}

/// Serializes contact tuples exactly as `JSON.stringify` does so bytes and digests match the web client.
String _encodeContacts(List<ListedContact> contacts) {
  final out = StringBuffer('[');
  for (var i = 0; i < contacts.length; i++) {
    if (i > 0) out.write(',');
    final entry = contacts[i];
    out
      ..write('[')
      ..write(jsJsonString(entry.pubkey))
      ..write(',')
      ..write(jsJsonString(entry.name))
      ..write(',')
      ..write(_jsJsonNumber(entry.createdAt))
      ..write(']');
  }
  out.write(']');
  return out.toString();
}

/// Serializes deletion tuples exactly as `JSON.stringify` does so bytes and digests match the web client.
String _encodeDeletions(List<ListedDeletion> deleted) {
  final out = StringBuffer('[');
  for (var i = 0; i < deleted.length; i++) {
    if (i > 0) out.write(',');
    final entry = deleted[i];
    out
      ..write('[')
      ..write(jsJsonString(entry.pubkey))
      ..write(',')
      ..write(_jsJsonNumber(entry.deletedAt))
      ..write(']');
  }
  out.write(']');
  return out.toString();
}

/// Formats [value] as `JSON.stringify` writes a number (`null` for non-finite values).
String _jsJsonNumber(num value) {
  final number = value.toDouble();
  return number.isFinite ? jsNumberText(number) : 'null';
}

/// Whether [value] is a finite millisecond timestamp between 0 and [latest].
bool _isTime(num value, num latest) => value.isFinite && value >= 0 && value <= latest;

/// Whether [text] consists only of ASCII spaces (U+0020).
bool _isSpaces(String text) {
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) != 0x20) return false;
  }
  return true;
}
