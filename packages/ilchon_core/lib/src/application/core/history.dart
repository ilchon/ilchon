import '../../domain/payments/payments.dart';

/// Bounds a room while retaining its current basis, each side's last payment card and recent trade records.
List<Map<String, Object?>> capHistory(Map<String, Object?> profile, String peer, List<Map<String, Object?>> entries) {
  if (entries.length <= 200) return entries;
  var basis = -1;
  for (var i = entries.length - 1; i >= 0; i--) {
    final e = entries[i];
    if (e['kind'] != 'offerRef') continue;
    final mine = profile['of:mine'] as Map<String, Object?>?;
    final incoming = profile['of:in:$peer'] as Map<String, Object?>?;
    final notice = (incoming?['notice'] ?? incoming?['lastNotice']) as Map<String, Object?>?;
    final audience = profile['of:aud:${e['offerId']}:$peer'] as Map<String, Object?>?;
    if (e['owner'] == 'me' && mine?['id'] == e['offerId'] && audience?['state'] == 'active' ||
        e['owner'] == 'peer' && notice?['id'] == e['offerId']) {
      basis = i;
      break;
    }
  }
  bool card(Map<String, Object?> entry) => entry['kind'] == 'text' && hasPaymentRequest(entry['text']! as String);
  final pinned = <int>{if (basis >= 0) basis};
  for (final mine in [false, true]) {
    for (var i = entries.length - 1; i >= (basis < 0 ? 0 : basis); i--) {
      if (entries[i]['mine'] == mine && card(entries[i])) {
        pinned.add(i);
        break;
      }
    }
  }
  var keptTrade = 0;
  for (var i = entries.length - 1; i >= (basis < 0 ? entries.length : basis); i--) {
    if (pinned.contains(i)) continue;
    final e = entries[i];
    if (e['kind'] != 'text' || card(e) || e['basisOfferId'] != null) {
      if (keptTrade++ < 50) pinned.add(i);
    }
  }
  final floor = <int>{};
  for (var i = entries.length - 1; i >= 0 && floor.length < 50; i--) {
    final e = entries[i];
    if (e['mine'] == false && e['kind'] == 'text' && !card(e) && !pinned.contains(i)) floor.add(i);
  }
  final removed = <int>{};
  var excess = entries.length - pinned.length - 200;
  for (var i = 0; i < entries.length && excess > 0; i++) {
    final e = entries[i];
    if (!pinned.contains(i) && !floor.contains(i) && e['mine'] == false && e['kind'] == 'text' && !card(e)) {
      removed.add(i);
      excess--;
    }
  }
  for (var i = 0; i < entries.length && excess > 0; i++) {
    if (!pinned.contains(i) && !floor.contains(i) && removed.add(i)) excess--;
  }
  return [
    for (var i = 0; i < entries.length; i++)
      if (!removed.contains(i)) entries[i],
  ];
}
