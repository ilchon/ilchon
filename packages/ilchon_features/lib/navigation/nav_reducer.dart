import 'package:ilchon_core/ilchon_core.dart' show Instant;

import 'route_table.dart';

/// Conservative margin under WebKit's 10 s recent-user-interaction window for pushState.
const int _activationWindowMs = 8000;

/// Prevents double-taps from stacking duplicate entries or tripping browser pushState rate limits.
const int _pushLockMs = 400;

/// What the encrypted memo remembers about where the user was: the tab, and whether a room was open
/// whose contact still exists. The room itself never enters the reducer.
final class MemoPlace {
  const MemoPlace({this.tab, this.hasRoom = false});

  /// Null when the memo has no tab; the board is used then.
  final NavTab? tab;
  final bool hasRoom;
}

final class NavState {
  const NavState({
    this.tab = NavTab.board,
    this.layers = const [],
    this.ownedEntries = const {},
    this.serial = 0,
    this.lastActivationAt,
    this.lastTraversalAt,
    this.lastPushAt,
    this.awaitingPop = false,
    this.hasIdentity = true,
  }) : _rememberedStacks = const {},
       _memoPlace = null;

  const NavState._({
    required this.tab,
    required this.layers,
    required this.ownedEntries,
    required this.serial,
    required this.lastActivationAt,
    required this.lastTraversalAt,
    required this.lastPushAt,
    required this.awaitingPop,
    required this.hasIdentity,
    required this._rememberedStacks,
    required this._memoPlace,
  });

  final NavTab tab;

  /// Open layers, bottom first.
  final List<LayerKind> layers;

  /// The `serialCount` values of the history entries this app pushed.
  final Set<int> ownedEntries;

  /// The `serialCount` of the current history entry.
  final int serial;
  final Instant? lastActivationAt;

  /// When the last popstate arrived.
  final Instant? lastTraversalAt;
  final Instant? lastPushAt;

  /// A `Back()` was issued and its popstate has not arrived yet.
  final bool awaitingPop;
  final bool hasIdentity;

  /// Layer stacks keyed by history serial so forward traversal can restore entries from this session.
  final Map<int, List<LayerKind>> _rememberedStacks;

  /// The last memo place received at boot (with tab kept in sync on root tab switches).
  final MemoPlace? _memoPlace;

  NavState copyWith({
    NavTab? tab,
    List<LayerKind>? layers,
    Set<int>? ownedEntries,
    int? serial,
    Instant? lastActivationAt,
    Instant? lastTraversalAt,
    Instant? lastPushAt,
    bool? awaitingPop,
    bool? hasIdentity,
  }) => NavState._(
    tab: tab ?? this.tab,
    layers: layers ?? this.layers,
    ownedEntries: ownedEntries ?? this.ownedEntries,
    serial: serial ?? this.serial,
    lastActivationAt: lastActivationAt ?? this.lastActivationAt,
    lastTraversalAt: lastTraversalAt ?? this.lastTraversalAt,
    lastPushAt: lastPushAt ?? this.lastPushAt,
    awaitingPop: awaitingPop ?? this.awaitingPop,
    hasIdentity: hasIdentity ?? this.hasIdentity,
    rememberedStacks: _rememberedStacks,
    memoPlace: _memoPlace,
  );

  NavState _withInternal({
    NavTab? tab,
    List<LayerKind>? layers,
    Set<int>? ownedEntries,
    int? serial,
    Instant? lastActivationAt,
    Instant? lastTraversalAt,
    Instant? lastPushAt,
    bool? awaitingPop,
    bool? hasIdentity,
    Map<int, List<LayerKind>>? rememberedStacks,
    MemoPlace? memoPlace,
  }) => NavState._(
    tab: tab ?? this.tab,
    layers: layers ?? this.layers,
    ownedEntries: ownedEntries ?? this.ownedEntries,
    serial: serial ?? this.serial,
    lastActivationAt: lastActivationAt ?? this.lastActivationAt,
    lastTraversalAt: lastTraversalAt ?? this.lastTraversalAt,
    lastPushAt: lastPushAt ?? this.lastPushAt,
    awaitingPop: awaitingPop ?? this.awaitingPop,
    hasIdentity: hasIdentity ?? this.hasIdentity,
    rememberedStacks: rememberedStacks ?? _rememberedStacks,
    memoPlace: memoPlace ?? _memoPlace,
  );
}

sealed class NavEvent {
  const NavEvent();
}

final class TapOpen extends NavEvent {
  const TapOpen(this.kind);

  final LayerKind kind;
}

final class ResultReady extends NavEvent {
  const ResultReady(this.kind);

  final LayerKind kind;
}

final class Close extends NavEvent {
  const Close(this.kind);

  final LayerKind kind;
}

final class PopState extends NavEvent {
  const PopState({required this.serial, required this.token});

  final int serial;
  final String? token;
}

final class TabSelect extends NavEvent {
  const TabSelect(this.tab);

  final NavTab tab;
}

final class Boot extends NavEvent {
  const Boot({required this.serial, required this.token, required this.place, required this.hasIdentity});

  final int serial;
  final String? token;
  final MemoPlace place;
  final bool hasIdentity;
}

final class Activation extends NavEvent {
  const Activation(this.at);

  final Instant at;
}

final class SetupDone extends NavEvent {
  const SetupDone();
}

sealed class HistoryCommand {
  const HistoryCommand();
}

final class Push extends HistoryCommand {
  const Push(this.token);

  final String token;

  @override
  bool operator ==(Object other) => other is Push && other.token == token;

  @override
  int get hashCode => Object.hash(Push, token);

  @override
  String toString() => 'Push($token)';
}

/// A null [token] is the root.
final class Replace extends HistoryCommand {
  const Replace(this.token);

  final String? token;

  @override
  bool operator ==(Object other) => other is Replace && other.token == token;

  @override
  int get hashCode => Object.hash(Replace, token);

  @override
  String toString() => 'Replace($token)';
}

final class Back extends HistoryCommand {
  const Back();

  @override
  bool operator ==(Object other) => other is Back;

  @override
  int get hashCode => (Back).hashCode;

  @override
  String toString() => 'Back()';
}

final class None extends HistoryCommand {
  const None();

  @override
  bool operator ==(Object other) => other is None;

  @override
  int get hashCode => (None).hashCode;

  @override
  String toString() => 'None()';
}

bool _isSetupKind(LayerKind kind) => switch (kind) {
  LayerKind.setupStart || LayerKind.setupWords || LayerKind.setupRestore || LayerKind.setupLock => true,
  _ => false,
};

NavTab _memoTabOrBoard(NavState s) => s._memoPlace != null ? (s._memoPlace.tab ?? NavTab.board) : s.tab;

bool _hasMemoRoom(NavState s) => s._memoPlace?.hasRoom ?? false;

bool _canOpenFrom(NavState s, LayerSpec spec) {
  if (s.layers.isNotEmpty) {
    final top = s.layers.last;
    return spec.parents.any((parent) => parent is LayerParent && parent.kind == top);
  }
  return spec.parents.any((parent) => (parent is TabParent && parent.tab == s.tab) || parent is RootParent);
}

bool _hasValidActivation(NavState s, Instant now) {
  final activatedAt = s.lastActivationAt;
  if (activatedAt == null) return false;
  // Chromium requires a fresh activation after any same-document traversal before pushState counts again.
  final lastTraversal = s.lastTraversalAt;
  if (lastTraversal != null && activatedAt.epochMs <= lastTraversal.epochMs) return false;
  final elapsedMs = now.epochMs - activatedAt.epochMs;
  return elapsedMs >= 0 && elapsedMs <= _activationWindowMs;
}

bool _withinPushLock(NavState s, Instant now) {
  final lastPush = s.lastPushAt;
  if (lastPush == null) return false;
  return now.epochMs - lastPush.epochMs < _pushLockMs;
}

Map<int, List<LayerKind>> _withRemembered(Map<int, List<LayerKind>> existing, int serial, List<LayerKind> stack) => {
  ...existing,
  serial: List<LayerKind>.unmodifiable(stack),
};

(NavState, HistoryCommand) _applyFallback(NavState base, LayerSpec spec, {required bool hasBelowInMemory}) {
  switch (spec.fallbackParent) {
    case FallbackParent.board:
      final next = base._withInternal(
        tab: NavTab.board,
        layers: const [],
        awaitingPop: false,
        rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, const []),
      );
      return (next, const Replace(null));
    case FallbackParent.contacts:
      final next = base._withInternal(
        tab: NavTab.contacts,
        layers: const [],
        awaitingPop: false,
        rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, const []),
      );
      return (next, const Replace(null));
    case FallbackParent.settings:
      final layers = base.layers;
      if (hasBelowInMemory && layers.length >= 2 && layers[layers.length - 2] == LayerKind.settings) {
        final below = List<LayerKind>.unmodifiable(layers.sublist(0, layers.length - 1));
        final next = base._withInternal(
          layers: below,
          awaitingPop: false,
          rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, below),
        );
        return (next, Replace(specOfKind(LayerKind.settings).token));
      }
      final next = base._withInternal(
        tab: NavTab.settings,
        layers: const [],
        awaitingPop: false,
        rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, const []),
      );
      return (next, const Replace(null));
    case FallbackParent.memoTabOrBoard:
      final next = base._withInternal(
        tab: _memoTabOrBoard(base),
        layers: const [],
        awaitingPop: false,
        rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, const []),
      );
      return (next, const Replace(null));
    case FallbackParent.room:
      const layers = [LayerKind.room];
      final next = base._withInternal(
        layers: layers,
        awaitingPop: false,
        rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, layers),
      );
      return (next, const Replace('room'));
    case FallbackParent.setupStart:
      const layers = [LayerKind.setupStart];
      final next = base._withInternal(
        layers: layers,
        awaitingPop: false,
        rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, layers),
      );
      return (next, const Replace('setup-start'));
    case FallbackParent.none:
      return (base._withInternal(awaitingPop: false), const None());
    case FallbackParent.belowOrRoot:
      if (!hasBelowInMemory) {
        // Without a known lower layer in memory, step back and let the arriving popstate decide.
        return (base._withInternal(layers: const [], awaitingPop: true), const Back());
      }
      final below = List<LayerKind>.unmodifiable(base.layers.sublist(0, base.layers.length - 1));
      final token = below.isEmpty ? null : specOfKind(below.last).token;
      final next = base._withInternal(
        layers: below,
        awaitingPop: false,
        rememberedStacks: _withRemembered(base._rememberedStacks, base.serial, below),
      );
      return (next, Replace(token));
  }
}

(NavState, HistoryCommand) _reduceTapOpen(NavState s, TapOpen e, Instant now) {
  if (s.awaitingPop) return (s, const None());
  if (s.layers.isNotEmpty && s.layers.last == e.kind) return (s, const None());

  final spec = specOfKind(e.kind);
  if (s.layers.isNotEmpty && s.layers.last == spec.replaces) {
    final layers = List<LayerKind>.unmodifiable([...s.layers.take(s.layers.length - 1), e.kind]);
    final next = s._withInternal(
      layers: layers,
      rememberedStacks: _withRemembered(s._rememberedStacks, s.serial, layers),
    );
    return (next, Replace(spec.token));
  }
  if (!_canOpenFrom(s, spec)) return (s, const None());

  // Setup screens share one history entry so completing setup leaves nothing to step back into.
  if (_isSetupKind(e.kind)) {
    final layers = List<LayerKind>.unmodifiable([e.kind]);
    final next = s._withInternal(
      layers: layers,
      rememberedStacks: _withRemembered(s._rememberedStacks, s.serial, layers),
    );
    return (next, Replace(spec.token));
  }

  if (_withinPushLock(s, now)) return (s, const None());
  if (!_hasValidActivation(s, now)) return (s, const None());

  final nextSerial = s.serial + 1;
  final nextLayers = List<LayerKind>.unmodifiable([...s.layers, e.kind]);
  // Pushing truncates browser forward history beyond the new entry.
  final nextOwned = Set<int>.unmodifiable({...s.ownedEntries.where((n) => n < nextSerial), nextSerial});
  final nextRemembered = <int, List<LayerKind>>{
    for (final entry in s._rememberedStacks.entries)
      if (entry.key < nextSerial) entry.key: entry.value,
    s.serial: List<LayerKind>.unmodifiable(s.layers),
    nextSerial: nextLayers,
  };
  final next = s._withInternal(
    layers: nextLayers,
    ownedEntries: nextOwned,
    serial: nextSerial,
    lastPushAt: now,
    rememberedStacks: nextRemembered,
  );
  return (next, Push(spec.token));
}

(NavState, HistoryCommand) _reduceClose(NavState s, Close e) {
  if (s.awaitingPop) return (s, const None());
  if (s.layers.isEmpty || s.layers.last != e.kind) return (s, const None());

  final spec = specOfKind(e.kind);
  if (spec.kind == LayerKind.setupStart || spec.fallbackParent == FallbackParent.none) {
    return (s, const None());
  }
  if (_isSetupKind(spec.kind)) {
    return _applyFallback(s, spec, hasBelowInMemory: false);
  }
  if (s.ownedEntries.contains(s.serial)) {
    return (s._withInternal(awaitingPop: true), const Back());
  }
  return _applyFallback(s, spec, hasBelowInMemory: true);
}

(NavState, HistoryCommand) _reduceTabSelect(NavState s, TabSelect e) {
  if (s.awaitingPop || s.layers.isNotEmpty) return (s, const None());
  final updatedMemo = s._memoPlace == null ? null : MemoPlace(tab: e.tab, hasRoom: s._memoPlace.hasRoom);
  final next = s._withInternal(tab: e.tab, memoPlace: updatedMemo);
  return (next, const Replace(null));
}

(NavState, HistoryCommand) _reduceBoot(NavState s, Boot e) {
  // Entries 1..serial-1 belong to the same same-URL document before reload; entry 0 and the boot entry itself do not.
  final owned = Set<int>.unmodifiable({for (var i = 1; i < e.serial; i++) i});
  final tab = e.place.tab ?? NavTab.board;
  final base = NavState._(
    tab: tab,
    layers: const [],
    ownedEntries: owned,
    serial: e.serial,
    lastActivationAt: s.lastActivationAt,
    lastTraversalAt: s.lastTraversalAt,
    lastPushAt: s.lastPushAt,
    awaitingPop: false,
    hasIdentity: e.hasIdentity,
    rememberedStacks: const {},
    memoPlace: e.place,
  );

  if (!e.hasIdentity) {
    const layers = [LayerKind.setupStart];
    return (
      base._withInternal(layers: layers, rememberedStacks: _withRemembered(const {}, e.serial, layers)),
      const Replace('setup-start'),
    );
  }

  final spec = specOfToken(e.token);
  if (spec == null) {
    if (e.place.hasRoom) {
      const layers = [LayerKind.room];
      return (
        base._withInternal(layers: layers, rememberedStacks: _withRemembered(const {}, e.serial, layers)),
        const Replace('room'),
      );
    }
    return (base._withInternal(rememberedStacks: _withRemembered(const {}, e.serial, const [])), const Replace(null));
  }

  if (_isSetupKind(spec.kind)) {
    return (base._withInternal(rememberedStacks: _withRemembered(const {}, e.serial, const [])), const Replace(null));
  }

  if (spec.restoreFrom == RestoreSource.memoPlace) {
    if (e.place.hasRoom) {
      final layers = List<LayerKind>.unmodifiable([spec.kind]);
      return (
        base._withInternal(layers: layers, rememberedStacks: _withRemembered(const {}, e.serial, layers)),
        const None(),
      );
    }
    return _applyFallback(base, spec, hasBelowInMemory: false);
  }

  return _applyFallback(base, spec, hasBelowInMemory: false);
}

(NavState, HistoryCommand) _reducePopState(NavState s, PopState e, Instant now) {
  if (e.serial == s.serial) return (s, const None());

  // Save the stack we are leaving when settled so a subsequent forward move can restore it.
  final remembered = (!s.awaitingPop && s.layers.isNotEmpty)
      ? _withRemembered(s._rememberedStacks, s.serial, s.layers)
      : s._rememberedStacks;
  final base = s._withInternal(
    serial: e.serial,
    lastTraversalAt: now,
    awaitingPop: false,
    rememberedStacks: remembered,
  );

  final token = e.token;
  if (token == null) {
    if (!s.hasIdentity) {
      const layers = [LayerKind.setupStart];
      return (
        base._withInternal(layers: layers, rememberedStacks: _withRemembered(remembered, e.serial, layers)),
        const Replace('setup-start'),
      );
    }
    return (
      base._withInternal(layers: const [], rememberedStacks: _withRemembered(remembered, e.serial, const [])),
      const None(),
    );
  }

  final spec = specOfToken(token);
  if (spec == null) {
    if (!s.hasIdentity) {
      const layers = [LayerKind.setupStart];
      return (
        base._withInternal(layers: layers, rememberedStacks: _withRemembered(remembered, e.serial, layers)),
        const Replace('setup-start'),
      );
    }
    return (
      base._withInternal(layers: const [], rememberedStacks: _withRemembered(remembered, e.serial, const [])),
      const Replace(null),
    );
  }

  if (_isSetupKind(spec.kind)) {
    if (s.hasIdentity) {
      return (
        base._withInternal(layers: const [], rememberedStacks: _withRemembered(remembered, e.serial, const [])),
        const Replace(null),
      );
    }
    if (spec.kind == LayerKind.setupStart) {
      const layers = [LayerKind.setupStart];
      return (
        base._withInternal(layers: layers, rememberedStacks: _withRemembered(remembered, e.serial, layers)),
        const None(),
      );
    }
    return _applyFallback(base, spec, hasBelowInMemory: false);
  }

  if (!s.hasIdentity) {
    const layers = [LayerKind.setupStart];
    return (
      base._withInternal(layers: layers, rememberedStacks: _withRemembered(remembered, e.serial, layers)),
      const Replace('setup-start'),
    );
  }

  // First check whether this session already remembers a stack at this serial matching the token.
  final knownStack = remembered[e.serial];
  if (knownStack != null && knownStack.isNotEmpty && knownStack.last == spec.kind) {
    return (base._withInternal(layers: knownStack), const None());
  }

  // If moving backward within the current in-memory stack, trim it to the matching layer.
  if (e.serial < s.serial) {
    final delta = s.serial - e.serial;
    if (delta < s.layers.length) {
      final trimmed = List<LayerKind>.unmodifiable(s.layers.sublist(0, s.layers.length - delta));
      if (trimmed.last == spec.kind) {
        return (
          base._withInternal(layers: trimmed, rememberedStacks: _withRemembered(remembered, e.serial, trimmed)),
          const None(),
        );
      }
    }
  }

  if (spec.restoreFrom == RestoreSource.memoPlace) {
    if (_hasMemoRoom(s)) {
      final layers = List<LayerKind>.unmodifiable([spec.kind]);
      return (
        base._withInternal(layers: layers, rememberedStacks: _withRemembered(remembered, e.serial, layers)),
        const None(),
      );
    }
    return _applyFallback(base, spec, hasBelowInMemory: false);
  }

  return _applyFallback(base, spec, hasBelowInMemory: false);
}

(NavState, HistoryCommand) reduce(NavState s, NavEvent e, Instant now) => switch (e) {
  TapOpen() => _reduceTapOpen(s, e, now),
  ResultReady() => (s, const None()),
  Close() => _reduceClose(s, e),
  PopState() => _reducePopState(s, e, now),
  TabSelect() => _reduceTabSelect(s, e),
  Boot() => _reduceBoot(s, e),
  Activation(:final at) => (s._withInternal(lastActivationAt: at), const None()),
  SetupDone() => (
    s._withInternal(
      hasIdentity: true,
      layers: const [],
      awaitingPop: false,
      rememberedStacks: _withRemembered(s._rememberedStacks, s.serial, const []),
    ),
    const Replace(null),
  ),
};
