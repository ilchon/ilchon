/// The steps of connecting two people by QR and what a scan leads to.
library;

import '../shared/ids.dart';
import '../shared/instant.dart';
import 'connect.dart';
import 'contact.dart';

/// How long one connect QR is shown before a new one replaces it.
const Duration codeDisplayDuration = Duration(seconds: 30);

/// How long a shown QR can still be redeemed: the scanner may be slow.
const Duration codeRedeemDuration = Duration(seconds: 120);

/// How long a scan is trusted before the scanned person must show a new QR.
const Duration scanTrustDuration = Duration(minutes: 5);

/// How long to wait for the other side before linking is given up.
const Duration linkTimeoutDuration = Duration(seconds: 120);

/// How long a link request that was already answered is kept.
const Duration repliedLinkTtl = Duration(days: 7);

/// How many times a link request is sent again at most.
const int linkResendMax = 10;

/// How long the person who shows a QR accepts pairing.
const Duration holderPairDuration = Duration(minutes: 5);

/// How long the person who shows a QR keeps the code of a scan.
const Duration holderCodeDuration = Duration(minutes: 13);

/// Why a connect attempt stopped.
enum ConnectFailureReason {
  /// The scanned QR has run out.
  expired,

  /// The text is not a connect QR.
  invalid,

  /// The scanned QR is my own.
  selfScan,

  /// The other side did not answer in time.
  timeout,

  /// The network failed.
  network,
}

/// Where a connect attempt stands.
sealed class ConnectPhase {
  /// Subclasses only.
  const ConnectPhase();
}

/// Nothing is going on.
final class ConnectIdle extends ConnectPhase {
  /// The idle phase.
  const ConnectIdle();

  @override
  bool operator ==(Object other) => other is ConnectIdle;

  @override
  int get hashCode => (ConnectIdle).hashCode;

  @override
  String toString() => 'ConnectIdle()';
}

/// My QR is on screen.
final class ConnectShowing extends ConnectPhase {
  /// My QR text and the moment it runs out.
  const ConnectShowing({required this.myPayload, required this.myCodeExpiresAt});

  /// The text of my QR.
  final String myPayload;

  /// When my QR runs out.
  final Instant myCodeExpiresAt;

  @override
  bool operator ==(Object other) =>
      other is ConnectShowing &&
      other.myPayload == myPayload &&
      other.myCodeExpiresAt.epochMs == myCodeExpiresAt.epochMs;

  @override
  int get hashCode => Object.hash(myPayload, myCodeExpiresAt.epochMs);

  @override
  String toString() => 'ConnectShowing(<redacted>)';
}

/// I scanned a QR of someone new and have not asked them to link yet.
final class ConnectScanned extends ConnectPhase {
  /// What my QR was and what the scanned QR carried.
  const ConnectScanned({
    required this.myPayload,
    required this.myCodeExpiresAt,
    required this.peer,
    required this.peerCode,
    required this.peerKeyPackageRef,
    required this.scannedAt,
  });

  /// The text of my QR.
  final String myPayload;

  /// When my QR runs out.
  final Instant myCodeExpiresAt;

  /// The person whose QR I scanned.
  final PeerId peer;

  /// The one-use code of the scanned QR.
  final String peerCode;

  /// The KeyPackage reference of the scanned QR.
  final String peerKeyPackageRef;

  /// When I scanned, on my clock.
  final Instant scannedAt;

  @override
  bool operator ==(Object other) =>
      other is ConnectScanned &&
      other.myPayload == myPayload &&
      other.myCodeExpiresAt.epochMs == myCodeExpiresAt.epochMs &&
      other.peer.hex == peer.hex &&
      other.peerCode == peerCode &&
      other.peerKeyPackageRef == peerKeyPackageRef &&
      other.scannedAt.epochMs == scannedAt.epochMs;

  @override
  int get hashCode =>
      Object.hash(myPayload, myCodeExpiresAt.epochMs, peer.hex, peerCode, peerKeyPackageRef, scannedAt.epochMs);

  @override
  String toString() => 'ConnectScanned(<redacted>)';
}

/// A link request is on its way to [peer].
final class ConnectLinking extends ConnectPhase {
  /// A link with [peer], and whether the answer is still awaited.
  const ConnectLinking({
    required this.myPayload,
    required this.myCodeExpiresAt,
    required this.peer,
    required this.waitingPeer,
  });

  /// The text of my QR.
  final String myPayload;

  /// When my QR runs out.
  final Instant myCodeExpiresAt;

  /// The person I link with.
  final PeerId peer;

  /// Whether I wait for the other side to answer.
  final bool waitingPeer;

  @override
  bool operator ==(Object other) =>
      other is ConnectLinking &&
      other.myPayload == myPayload &&
      other.myCodeExpiresAt.epochMs == myCodeExpiresAt.epochMs &&
      other.peer.hex == peer.hex &&
      other.waitingPeer == waitingPeer;

  @override
  int get hashCode => Object.hash(myPayload, myCodeExpiresAt.epochMs, peer.hex, waitingPeer);

  @override
  String toString() => 'ConnectLinking(<redacted>)';
}

/// The link worked and [contactId] is a contact now.
final class ConnectDone extends ConnectPhase {
  /// The new contact.
  const ConnectDone({required this.contactId});

  /// The public key of the new contact.
  final PeerId contactId;

  @override
  bool operator ==(Object other) => other is ConnectDone && other.contactId.hex == contactId.hex;

  @override
  int get hashCode => Object.hash('ConnectDone', contactId.hex);

  @override
  String toString() => 'ConnectDone(<redacted>)';
}

/// The attempt stopped for [reason].
final class ConnectFailed extends ConnectPhase {
  /// A failure for [reason], with the person it concerned when known.
  const ConnectFailed({required this.reason, this.peer});

  /// Why the attempt stopped.
  final ConnectFailureReason reason;

  /// The person the attempt concerned, or null when there is none.
  final PeerId? peer;

  @override
  bool operator ==(Object other) => other is ConnectFailed && other.reason == reason && other.peer?.hex == peer?.hex;

  @override
  int get hashCode => Object.hash(reason, peer?.hex);

  @override
  String toString() => 'ConnectFailed(${reason.name}, <redacted>)';
}

/// The scanned person is a contact already.
final class ConnectAlreadyLinked extends ConnectPhase {
  /// My QR and the person I am already linked with.
  const ConnectAlreadyLinked({required this.myPayload, required this.myCodeExpiresAt, required this.peer});

  /// The text of my QR.
  final String myPayload;

  /// When my QR runs out.
  final Instant myCodeExpiresAt;

  /// The scanned person.
  final PeerId peer;

  @override
  bool operator ==(Object other) =>
      other is ConnectAlreadyLinked &&
      other.myPayload == myPayload &&
      other.myCodeExpiresAt.epochMs == myCodeExpiresAt.epochMs &&
      other.peer.hex == peer.hex;

  @override
  int get hashCode => Object.hash(myPayload, myCodeExpiresAt.epochMs, peer.hex);

  @override
  String toString() => 'ConnectAlreadyLinked(<redacted>)';
}

/// What a scan of [payload] leads to.
///
/// A missing payload, my own QR and a QR that has run out stop the attempt. A person who is a contact
/// already is reported as linked. A stranger and a deleted person look the same: either one can be
/// linked, so the scan does not show whether I once knew them.
ConnectPhase evaluateConnectScan({
  required PeerId me,
  required ConnectPayload? payload,
  required Instant now,
  required PeerRelation existingRelation,
  required String myPayload,
  required Instant myCodeExpiresAt,
}) {
  if (payload == null) return const ConnectFailed(reason: ConnectFailureReason.invalid);
  if (payload.pk == me.hex) return ConnectFailed(reason: ConnectFailureReason.selfScan, peer: me);
  final peer = PeerId(payload.pk);
  if (payload.exp <= now.epochMs) return ConnectFailed(reason: ConnectFailureReason.expired, peer: peer);
  if (existingRelation is ActiveContact) {
    return ConnectAlreadyLinked(myPayload: myPayload, myCodeExpiresAt: myCodeExpiresAt, peer: peer);
  }
  return ConnectScanned(
    myPayload: myPayload,
    myCodeExpiresAt: myCodeExpiresAt,
    peer: peer,
    peerCode: payload.code,
    peerKeyPackageRef: payload.kp,
    scannedAt: now,
  );
}
