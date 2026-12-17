import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

import 'session_messaging.dart';

/// Opens the committed image without writing to the vault.
/// Only the caller of the facade knows how to extract a string from a JS rejection.
Future<Uint8List?> openSessionImage({
  required SecureKv store,
  required Future<void> Function(Uint8List? saved) prepare,
  required Future<Uint8List> Function(Uint8List) decompress,
  required Future<void> Function(Uint8List? image, void Function(String) rejected) open,
}) async {
  final saved = await store.get(SessionImageStore.imageKey);
  await prepare(saved);
  final Uint8List? image;
  try {
    image = saved == null ? null : await decompress(saved);
  } on FormatException {
    throw const SessionOpenFailure(NetFailure.storageCorrupt);
  }
  String? reason;
  try {
    await open(image, (value) => reason = value);
  } on StorageException {
    rethrow;
  } on SessionMessagingFailure {
    rethrow;
  } on Object {
    throw SessionMessagingFailure.open(reason);
  }
  return saved;
}

/// The reason the unlock screen shows when opening the stored session failed with [error].
/// A failure the host's storage callback reported during the open wins over the facade's reason.
SessionOpenFailure sessionOpenFailure(Object error, {NetFailure? hostFailure}) => SessionOpenFailure(
  hostFailure ??
      switch (error) {
        SessionMessagingFailure(:final failure) => failure,
        StorageException(:final failure) => storageNetFailure(failure),
        _ => NetFailure.storageCorrupt,
      },
);

/// A vault storage failure as the messaging network reports it.
NetFailure storageNetFailure(StorageFailure reason) => switch (reason) {
  StorageFailure.quota => NetFailure.storageFull,
  StorageFailure.damaged => NetFailure.storageCorrupt,
  StorageFailure.unavailable || StorageFailure.locked => NetFailure.storageUnavailable,
  StorageFailure.reloadRequired => NetFailure.reloadRequired,
};

/// The persistence half of the BrowserSession host callback.
final class SessionImageStore {
  SessionImageStore({
    required this.store,
    required this.verifyHeld,
    required this.compress,
    required this.entropy,
    this.beforeImageWrite,
  });

  static const imageKey = 'mdk/session/image';
  static const slotKey = 'mdk/session/slot';
  static const maxBytes = 8 * 1024 * 1024;
  final SecureKv Function() store;
  final Future<bool> Function() verifyHeld;
  final Future<Uint8List> Function(Uint8List) compress;
  final Entropy entropy;
  final void Function()? beforeImageWrite;
  Uint8List? token;

  Future<String> persist(String operation, String encoded, String slot, Uint8List? expectation) async {
    final image = await compress(base64Decode(encoded));
    if (image.length > maxBytes) {
      if (operation == 'persist_or_reclaim') return jsonEncode('reclaim');
      throw const StorageException(StorageFailure.quota);
    }
    await commit(
      [Put(imageKey, image), Put(slotKey, Uint8List.fromList(utf8.encode(slot)))],
      expectation,
      imageWrite: true,
    );
    return 'null';
  }

  Future<void> commit(List<KvOp> ops, Uint8List? expectation, {bool imageWrite = false}) async {
    if (!await verifyHeld()) throw const StorageException(StorageFailure.reloadRequired);
    final next = entropy.bytes(32);
    if (imageWrite) beforeImageWrite?.call();
    await store().write([...ops, Put(wtokenKey, next)], expect: expectation);
    token = next;
  }
}
