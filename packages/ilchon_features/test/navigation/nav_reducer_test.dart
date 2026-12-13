import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart' show Instant;
import 'package:ilchon_features/ilchon_features.dart';

Instant at(int ms) => Instant(ms);

/// Feeds events to the reducer the way the web adapter does and keeps the last state and command.
final class Driver {
  Driver(this.state);

  NavState state;
  HistoryCommand command = const None();

  /// The time of the last helper call. Helpers move it forward by more than a second, so the 400 ms lock
  /// and the 8 s window are only in play where a test sets the time itself with [send].
  int clock = 0;

  void send(NavEvent event, int ms) {
    final (next, cmd) = reduce(state, event, at(ms));
    state = next;
    command = cmd;
  }

  void activate(int ms) => send(Activation(at(ms)), ms);

  /// A tap: an activation, then the open 10 ms later.
  HistoryCommand open(LayerKind kind) {
    clock += 1000;
    activate(clock);
    clock += 10;
    send(TapOpen(kind), clock);
    return command;
  }

  HistoryCommand close(LayerKind kind) {
    clock += 1000;
    send(Close(kind), clock);
    return command;
  }

  HistoryCommand pop(int serial, String? token) {
    clock += 1000;
    send(PopState(serial: serial, token: token), clock);
    return command;
  }
}

Driver started({int serial = 0, String? token, MemoPlace place = const MemoPlace(), bool identity = true}) {
  final d = Driver(const NavState());
  d.send(Boot(serial: serial, token: token, place: place, hasIdentity: identity), 0);
  return d;
}

/// A board with the given layers pushed one after another.
Driver stacked(List<LayerKind> kinds, {MemoPlace place = const MemoPlace()}) {
  final d = started(place: place);
  for (final kind in kinds) {
    expect(d.open(kind), isA<Push>(), reason: '$kind');
  }
  return d;
}

/// Models Chromium's same-document history manipulation intervention so NAV-08 verifies why an unactivated
/// push spoils back navigation for every earlier entry in the document until the next activation.
final class _FakeHistoryEntry {
  _FakeHistoryEntry(this.token);

  final String? token;
  bool shouldSkip = false;
}

final class FakeHistory {
  final List<_FakeHistoryEntry> _entries = [_FakeHistoryEntry(null)];
  int _index = 0;
  bool _hasActivation = false;

  void activate() {
    _hasActivation = true;
    for (final entry in _entries) {
      entry.shouldSkip = false;
    }
  }

  void push(String token) {
    _entries.removeRange(_index + 1, _entries.length);
    _entries.add(_FakeHistoryEntry(token));
    _index = _entries.length - 1;
    if (!_hasActivation) {
      for (final entry in _entries) {
        entry.shouldSkip = true;
      }
    }
    _hasActivation = false;
  }

  bool get allSkipped => _entries.every((entry) => entry.shouldSkip);

  bool get canGoBack {
    for (var i = _index - 1; i >= 0; i--) {
      if (!_entries[i].shouldSkip) return true;
    }
    return false;
  }
}

void main() {
  test('NAV-01 opening a layer by tap pushes its token', () {
    final d = started();
    expect(d.open(LayerKind.offerSheet), const Push('offer'));
    expect(d.state.layers, [LayerKind.offerSheet]);
    expect(d.state.serial, 1);
    expect(d.state.ownedEntries, {1});
    expect(d.state.lastPushAt, at(d.clock));

    final contacts = started(place: const MemoPlace(tab: NavTab.contacts));
    expect(contacts.open(LayerKind.contactSheet), const Push('contact'));
    expect(contacts.state.tab, NavTab.contacts);
    expect(contacts.state.layers, [LayerKind.contactSheet]);
  });

  test('NAV-02 layers stack, one history entry each', () {
    final d = stacked([LayerKind.offerSheet, LayerKind.audienceSheet]);
    expect(d.command, const Push('audience'));
    expect(d.state.layers, [LayerKind.offerSheet, LayerKind.audienceSheet]);
    expect(d.state.serial, 2);
    expect(d.state.ownedEntries, {1, 2});
  });

  test('NAV-03 one popstate closes one layer', () {
    final d = stacked([LayerKind.offerSheet, LayerKind.audienceSheet]);
    expect(d.pop(1, 'offer'), const None());
    expect(d.state.layers, [LayerKind.offerSheet]);
    expect(d.state.serial, 1);
    expect(d.state.awaitingPop, isFalse);
    expect(d.state.lastTraversalAt, at(d.clock));

    expect(d.pop(0, null), const None());
    expect(d.state.layers, isEmpty);
    expect(d.state.serial, 0);
    expect(d.state.tab, NavTab.board);
  });

  test('NAV-04 a dialog opens over a sheet and closes alone', () {
    final d = stacked([LayerKind.offerSheet, LayerKind.confirmDialog]);
    expect(d.command, const Push('confirm'));
    expect(d.state.layers, [LayerKind.offerSheet, LayerKind.confirmDialog]);
    expect(d.pop(1, 'offer'), const None());
    expect(d.state.layers, [LayerKind.offerSheet]);

    final root = started(place: const MemoPlace(tab: NavTab.settings));
    expect(root.open(LayerKind.confirmDialog), const Push('confirm'));
    expect(root.state.layers, [LayerKind.confirmDialog]);
    expect(root.state.tab, NavTab.settings);
  });

  test('NAV-05 a popstate with the serial we already have is ignored', () {
    final d = stacked([LayerKind.offerSheet, LayerKind.audienceSheet]);
    final before = d.state;
    expect(d.pop(2, 'audience'), const None());
    expect(d.state.layers, before.layers);
    expect(d.state.serial, 2);
    expect(d.state.ownedEntries, before.ownedEntries);
    expect(d.state.lastTraversalAt, isNull);

    expect(d.pop(2, null), const None());
    expect(d.state.layers, before.layers);
  });

  test('NAV-06 moving forward stands a remembered layer up again', () {
    final d = stacked([LayerKind.offerSheet, LayerKind.audienceSheet]);
    d.pop(1, 'offer');
    d.pop(0, null);
    expect(d.state.layers, isEmpty);

    expect(d.pop(1, 'offer'), const None());
    expect(d.state.layers, [LayerKind.offerSheet]);
    expect(d.state.serial, 1);

    expect(d.pop(2, 'audience'), const None());
    expect(d.state.layers, [LayerKind.offerSheet, LayerKind.audienceSheet]);
    expect(d.state.serial, 2);
    expect(d.state.awaitingPop, isFalse);
  });

  test('NAV-07 a tap within eight seconds of the activation pushes', () {
    final within = started();
    within.send(Activation(at(0)), 0);
    within.send(const TapOpen(LayerKind.offerSheet), 7999);
    expect(within.command, const Push('offer'));

    final edge = started();
    edge.send(Activation(at(0)), 0);
    edge.send(const TapOpen(LayerKind.offerSheet), 8000);
    expect(edge.command, const Push('offer'));
    expect(edge.state.layers, [LayerKind.offerSheet]);

    final same = started();
    same.send(Activation(at(5000)), 5000);
    same.send(const TapOpen(LayerKind.offerSheet), 5000);
    expect(same.command, const Push('offer'));
  });

  test('NAV-08 an activation older than eight seconds does not push', () {
    for (final ms in [8001, 8500, 60000]) {
      final d = started();
      d.send(Activation(at(0)), 0);
      d.send(const TapOpen(LayerKind.offerSheet), ms);
      expect(d.command, const None(), reason: '$ms ms');
      expect(d.state.layers, isEmpty);
      expect(d.state.serial, 0);
      expect(d.state.ownedEntries, isEmpty);
      expect(d.state.lastPushAt, isNull);
    }

    final never = started();
    never.send(const TapOpen(LayerKind.offerSheet), 100);
    expect(never.command, const None());
    expect(never.state.layers, isEmpty);

    // One unactivated push marks every same-document entry to be skipped until a fresh activation clears them.
    final history = FakeHistory();
    for (final token in ['offer', 'audience', 'confirm']) {
      history.activate();
      history.push(token);
    }
    expect(history.canGoBack, isTrue);
    expect(history.allSkipped, isFalse);

    history.push('room');
    expect(history.allSkipped, isTrue);
    expect(history.canGoBack, isFalse);

    history.activate();
    expect(history.allSkipped, isFalse);
    expect(history.canGoBack, isTrue);
  });

  test('NAV-09 without a new activation after a popstate nothing is pushed', () {
    final d = started();
    d.send(Activation(at(0)), 0);
    d.send(const TapOpen(LayerKind.offerSheet), 100);
    expect(d.command, const Push('offer'));

    d.send(const PopState(serial: 0, token: null), 600);
    d.send(const TapOpen(LayerKind.offerSheet), 700);
    expect(d.command, const None());
    expect(d.state.layers, isEmpty);
    expect(d.state.serial, 0);

    d.send(Activation(at(800)), 800);
    d.send(const TapOpen(LayerKind.offerSheet), 900);
    expect(d.command, const Push('offer'));
    expect(d.state.serial, 1);
    expect(d.state.ownedEntries, {1});
  });

  test('NAV-10 a result that arrives after its layer was closed does not reopen it', () {
    final d = stacked([LayerKind.offerSheet]);
    d.pop(0, null);
    d.activate(d.clock + 10);
    d.send(const ResultReady(LayerKind.offerSheet), d.clock + 20);
    expect(d.command, const None());
    expect(d.state.layers, isEmpty);
    expect(d.state.serial, 0);

    final open = stacked([LayerKind.offerSheet]);
    open.send(const ResultReady(LayerKind.offerSheet), open.clock + 20);
    expect(open.command, const None());
    expect(open.state.layers, [LayerKind.offerSheet]);
    expect(open.state.serial, 1);
  });

  test('NAV-11 a popstate is never answered with a push', () {
    final tokens = <String?>[null, 'not-in-table', ...routeTable.map((row) => row.token)];
    for (final identity in [true, false]) {
      for (final serial in [0, 1, 2, 7]) {
        for (final token in tokens) {
          final d = stacked([LayerKind.offerSheet, LayerKind.audienceSheet]);
          d.state = d.state.copyWith(hasIdentity: identity);
          d.activate(d.clock + 10);
          d.send(PopState(serial: serial, token: token), d.clock + 20);
          expect(d.command, isNot(isA<Push>()), reason: 'identity $identity serial $serial token $token');
          expect(d.state.ownedEntries, {1, 2}, reason: 'identity $identity serial $serial token $token');
        }
      }
    }
  });

  test('NAV-12 tabs change only at the root, as a replace to the root', () {
    final root = started();
    root.send(const TabSelect(NavTab.contacts), 10);
    expect(root.command, const Replace(null));
    expect(root.state.tab, NavTab.contacts);
    expect(root.state.layers, isEmpty);
    expect(root.state.serial, 0);
    expect(root.state.ownedEntries, isEmpty);

    root.send(const TabSelect(NavTab.settings), 20);
    expect(root.command, const Replace(null));
    expect(root.state.tab, NavTab.settings);

    final covered = stacked([LayerKind.confirmDialog]);
    covered.send(const TabSelect(NavTab.contacts), covered.clock + 10);
    expect(covered.command, const None());
    expect(covered.state.tab, NavTab.board);

    final waiting = stacked([LayerKind.offerSheet]);
    waiting.close(LayerKind.offerSheet);
    waiting.send(const TabSelect(NavTab.contacts), waiting.clock + 10);
    expect(waiting.command, const None());
    expect(waiting.state.tab, NavTab.board);

    waiting.pop(0, null);
    waiting.close(LayerKind.offerSheet);
    expect(waiting.state.layers, isEmpty);
    waiting.send(const TabSelect(NavTab.settings), waiting.clock + 10);
    expect(waiting.command, const Replace(null));
    expect(waiting.state.tab, NavTab.settings);

    final awaitingEmpty = started(serial: 3, token: 'confirm');
    expect(awaitingEmpty.state.awaitingPop, isTrue);
    expect(awaitingEmpty.state.layers, isEmpty);
    awaitingEmpty.send(const TabSelect(NavTab.contacts), 10);
    expect(awaitingEmpty.command, const None());
    expect(awaitingEmpty.state.tab, NavTab.board);
  });

  test('NAV-13 the same kind is dropped and two closes before the popstate make one Back', () {
    final d = stacked([LayerKind.offerSheet]);
    expect(d.open(LayerKind.offerSheet), const None());
    expect(d.state.layers, [LayerKind.offerSheet]);
    expect(d.state.serial, 1);

    expect(d.close(LayerKind.offerSheet), const Back());
    expect(d.state.awaitingPop, isTrue);
    expect(d.state.layers, [LayerKind.offerSheet]);
    expect(d.close(LayerKind.offerSheet), const None());
    expect(d.state.awaitingPop, isTrue);

    expect(d.pop(0, null), const None());
    expect(d.state.awaitingPop, isFalse);
    expect(d.state.layers, isEmpty);
  });

  test('NAV-14 a push within 400 ms of the last push is dropped, and so is any open before the popstate', () {
    final d = started();
    d.send(Activation(at(0)), 0);
    d.send(const TapOpen(LayerKind.offerSheet), 1000);
    expect(d.command, const Push('offer'));

    d.send(const TapOpen(LayerKind.audienceSheet), 1000);
    expect(d.command, const None());
    d.send(const TapOpen(LayerKind.audienceSheet), 1399);
    expect(d.command, const None());
    expect(d.state.layers, [LayerKind.offerSheet]);
    expect(d.state.serial, 1);

    d.send(const TapOpen(LayerKind.audienceSheet), 1400);
    expect(d.command, const Push('audience'));
    expect(d.state.serial, 2);

    final waiting = stacked([LayerKind.offerSheet]);
    expect(waiting.close(LayerKind.offerSheet), const Back());
    expect(waiting.open(LayerKind.audienceSheet), const None());
    expect(waiting.state.layers, [LayerKind.offerSheet]);
  });

  test('NAV-16 closing an entry we pushed goes back, one we did not push goes to its fallback', () {
    final owned = stacked([LayerKind.offerSheet]);
    expect(owned.close(LayerKind.offerSheet), const Back());
    expect(owned.state.awaitingPop, isTrue);
    expect(owned.state.layers, [LayerKind.offerSheet]);
    expect(owned.state.serial, 1);

    // Each case starts on another tab, so the tab the fallback picks can be seen.
    final cases = <(List<LayerKind>, NavTab, HistoryCommand, List<LayerKind>, NavTab)>[
      ([LayerKind.offerSheet], NavTab.settings, const Replace(null), [], NavTab.board),
      ([LayerKind.audienceSheet], NavTab.settings, const Replace(null), [], NavTab.board),
      ([LayerKind.contactSheet], NavTab.board, const Replace(null), [], NavTab.contacts),
      ([LayerKind.wordsSheet], NavTab.board, const Replace(null), [], NavTab.settings),
      ([LayerKind.lnAddressSheet], NavTab.board, const Replace(null), [], NavTab.settings),
      ([LayerKind.room, LayerKind.receiveSheet], NavTab.board, const Replace('room'), [LayerKind.room], NavTab.board),
      ([LayerKind.room, LayerKind.doneSheet], NavTab.board, const Replace('room'), [LayerKind.room], NavTab.board),
      ([LayerKind.room], NavTab.contacts, const Replace(null), [], NavTab.contacts),
      ([LayerKind.connect], NavTab.contacts, const Replace(null), [], NavTab.contacts),
    ];
    for (final (layers, tab, command, expectedLayers, expectedTab) in cases) {
      final d = Driver(NavState(tab: tab, layers: layers, serial: 5, ownedEntries: {1, 2}));
      final kind = layers.last;
      expect(d.close(kind), command, reason: '$kind');
      expect(d.state.layers, expectedLayers, reason: '$kind');
      expect(d.state.tab, expectedTab, reason: '$kind');
      expect(d.state.serial, 5, reason: '$kind');
      expect(d.state.ownedEntries, {1, 2}, reason: '$kind');
      expect(d.state.awaitingPop, isFalse, reason: '$kind');
    }
  });

  test('NAV-17 a dialog we did not push goes to the layer below, to the root, or back', () {
    final overSheet = Driver(const NavState(layers: [LayerKind.offerSheet, LayerKind.confirmDialog], serial: 5));
    expect(overSheet.close(LayerKind.confirmDialog), const Replace('offer'));
    expect(overSheet.state.layers, [LayerKind.offerSheet]);

    final overRoom = Driver(const NavState(layers: [LayerKind.room, LayerKind.confirmDialog], serial: 5));
    expect(overRoom.close(LayerKind.confirmDialog), const Replace('room'));
    expect(overRoom.state.layers, [LayerKind.room]);

    final overTab = Driver(const NavState(tab: NavTab.contacts, layers: [LayerKind.confirmDialog], serial: 5));
    expect(overTab.close(LayerKind.confirmDialog), const Replace(null));
    expect(overTab.state.layers, isEmpty);
    expect(overTab.state.tab, NavTab.contacts);

    // Started on a dialog entry: memory has nothing below, so the browser goes back and the popstate decides.
    final booted = started(serial: 3, token: 'confirm', place: const MemoPlace(hasRoom: true));
    expect(booted.command, const Back());
    expect(booted.state.awaitingPop, isTrue);
    expect(booted.state.layers, isEmpty);
    expect(booted.state.serial, 3);
    expect(booted.pop(2, 'room'), const None());
    expect(booted.state.awaitingPop, isFalse);
    expect(booted.state.layers, [LayerKind.room]);

    final arrived = Driver(const NavState(serial: 4, ownedEntries: {1, 2, 3}));
    expect(arrived.pop(3, 'confirm'), const Back());
    expect(arrived.state.awaitingPop, isTrue);
    expect(arrived.state.serial, 3);
  });

  test('NAV-18 a popstate on the first entry pushes nothing', () {
    final d = started(serial: 2);
    d.activate(100);
    d.send(const PopState(serial: 0, token: null), 200);
    expect(d.command, const None());
    expect(d.state.layers, isEmpty);
    expect(d.state.serial, 0);

    final setup = started(serial: 1, identity: false);
    expect(setup.command, const Replace('setup-start'));
    setup.activate(100);
    setup.send(const PopState(serial: 0, token: 'setup-start'), 200);
    expect(setup.command, const None());
    expect(setup.state.layers, [LayerKind.setupStart]);
    expect(setup.state.serial, 0);
    expect(setup.close(LayerKind.setupStart), const None());
  });

  test('NAV-19 starting with no state replaces to the root, or to the first setup screen without an identity', () {
    final d = started(serial: 3, place: const MemoPlace(tab: NavTab.contacts));
    expect(d.command, const Replace(null));
    expect(d.state.tab, NavTab.contacts);
    expect(d.state.layers, isEmpty);
    expect(d.state.serial, 3);
    expect(d.state.ownedEntries, {1, 2});
    expect(d.state.hasIdentity, isTrue);
    expect(d.state.awaitingPop, isFalse);

    final plain = started();
    expect(plain.command, const Replace(null));
    expect(plain.state.tab, NavTab.board);

    final fresh = started(serial: 1, identity: false);
    expect(fresh.command, const Replace('setup-start'));
    expect(fresh.state.layers, [LayerKind.setupStart]);
    expect(fresh.state.hasIdentity, isFalse);
    expect(fresh.state.serial, 1);
    expect(fresh.state.ownedEntries, isEmpty);
  });

  test('NAV-20 a token the table does not know goes to the root, or to the first setup screen', () {
    final boot = started(
      serial: 2,
      token: 'not-in-table',
      place: const MemoPlace(tab: NavTab.settings),
    );
    expect(boot.command, const Replace(null));
    expect(boot.state.layers, isEmpty);
    expect(boot.state.tab, NavTab.settings);

    final bootNew = started(serial: 2, token: 'not-in-table', identity: false);
    expect(bootNew.command, const Replace('setup-start'));
    expect(bootNew.state.layers, [LayerKind.setupStart]);

    final pop = stacked([LayerKind.offerSheet]);
    expect(pop.pop(0, 'not-in-table'), const Replace(null));
    expect(pop.state.layers, isEmpty);
    expect(pop.state.serial, 0);

    final popNew = stacked([LayerKind.offerSheet]);
    popNew.state = popNew.state.copyWith(hasIdentity: false);
    expect(popNew.pop(0, 'not-in-table'), const Replace('setup-start'));
    expect(popNew.state.layers, [LayerKind.setupStart]);
  });

  test('NAV-21 a layer that is not drawn again goes to its fallback and never pushes', () {
    // Memory is empty and the tab is contacts, so tab fallbacks and the unchanged tab can be told apart.
    final cases = <String, (HistoryCommand, NavTab, List<LayerKind>)>{
      'offer': (const Replace(null), NavTab.board, []),
      'audience': (const Replace(null), NavTab.board, []),
      'contact': (const Replace(null), NavTab.contacts, []),
      'receive': (const Replace('room'), NavTab.contacts, [LayerKind.room]),
      'done': (const Replace('room'), NavTab.contacts, [LayerKind.room]),
      'scam-check': (const Replace('room'), NavTab.contacts, [LayerKind.room]),
      'words': (const Replace(null), NavTab.settings, []),
      'lock-change': (const Replace(null), NavTab.settings, []),
      'ln-address': (const Replace(null), NavTab.settings, []),
      'words-check': (const Replace(null), NavTab.settings, []),
      'connect': (const Replace(null), NavTab.contacts, []),
    };
    for (final entry in cases.entries) {
      final d = Driver(const NavState(tab: NavTab.contacts, serial: 5, ownedEntries: {1, 2, 3, 4}));
      d.activate(10);
      d.send(PopState(serial: 4, token: entry.key), 20);
      final (command, tab, layers) = entry.value;
      expect(d.command, command, reason: entry.key);
      expect(d.state.tab, tab, reason: entry.key);
      expect(d.state.layers, layers, reason: entry.key);
      expect(d.state.serial, 4, reason: entry.key);
    }

    // A dialog has no static fallback: with nothing below in memory the browser goes back first.
    final dialog = Driver(const NavState(tab: NavTab.contacts, serial: 5, ownedEntries: {1, 2, 3, 4}));
    expect(dialog.pop(4, 'confirm'), const Back());
    expect(dialog.state.awaitingPop, isTrue);

    // Setup screens without an identity: the first screen is the fallback, and the first screen itself stays.
    for (final token in ['setup-words', 'setup-restore', 'setup-lock']) {
      final d = Driver(const NavState(hasIdentity: false, serial: 5, ownedEntries: {1, 2, 3, 4}));
      expect(d.pop(4, token), const Replace('setup-start'), reason: token);
      expect(d.state.layers, [LayerKind.setupStart], reason: token);
    }
    final first = Driver(const NavState(hasIdentity: false, serial: 5, ownedEntries: {1, 2, 3, 4}));
    expect(first.pop(4, 'setup-start'), const None());
    expect(first.state.layers, [LayerKind.setupStart]);

    // At start, a room whose contact is gone goes to the memo tab; a room that is still there is drawn again.
    final gone = started(
      serial: 3,
      token: 'room',
      place: const MemoPlace(tab: NavTab.contacts),
    );
    expect(gone.command, const Replace(null));
    expect(gone.state.tab, NavTab.contacts);
    expect(gone.state.layers, isEmpty);
    final goneNoTab = started(serial: 3, token: 'room');
    expect(goneNoTab.command, const Replace(null));
    expect(goneNoTab.state.tab, NavTab.board);
    final there = started(
      serial: 3,
      token: 'room',
      place: const MemoPlace(tab: NavTab.contacts, hasRoom: true),
    );
    expect(there.command, const None());
    expect(there.state.layers, [LayerKind.room]);
    expect(there.state.tab, NavTab.contacts);

    // Popping back to a room whose contact is gone replaces to the memo tab, or board if none.
    final poppedGone = started(serial: 3, place: const MemoPlace(tab: NavTab.contacts));
    expect(poppedGone.pop(2, 'room'), const Replace(null));
    expect(poppedGone.state.tab, NavTab.contacts);
    expect(poppedGone.state.layers, isEmpty);

    final poppedGoneNoTab = started(serial: 3);
    expect(poppedGoneNoTab.pop(2, 'room'), const Replace(null));
    expect(poppedGoneNoTab.state.tab, NavTab.board);
    expect(poppedGoneNoTab.state.layers, isEmpty);

    // A sheet that is open at start is not drawn again either.
    final sheet = started(serial: 2, token: 'contact');
    expect(sheet.command, const Replace(null));
    expect(sheet.state.tab, NavTab.contacts);
    expect(sheet.state.layers, isEmpty);
  });

  test('NAV-22 closing a room that was drawn again after a reload goes back, one entry at a time', () {
    final d = started(serial: 3, token: 'room', place: const MemoPlace(hasRoom: true));
    expect(d.state.ownedEntries, {1, 2});
    expect(d.state.serial, 3);

    expect(d.pop(2, 'room'), const None());
    expect(d.state.serial, 2);
    expect(d.state.layers, [LayerKind.room]);

    final command = d.close(LayerKind.room);
    expect(command, const Back());
    expect(command, isNot(isA<Replace>()));
    expect(d.state.awaitingPop, isTrue);

    expect(d.pop(1, null), const None());
    expect(d.state.serial, 1);
    expect(d.state.awaitingPop, isFalse);
    expect(d.state.layers, isEmpty);
  });

  test('NAV-23 moves inside setup replace one shared entry, and finishing replaces it with the root', () {
    final d = started(serial: 1, identity: false);
    expect(d.command, const Replace('setup-start'));

    expect(d.open(LayerKind.setupWords), const Replace('setup-words'));
    expect(d.state.layers, [LayerKind.setupWords]);
    expect(d.close(LayerKind.setupWords), const Replace('setup-start'));
    expect(d.state.layers, [LayerKind.setupStart]);
    expect(d.open(LayerKind.setupWords), const Replace('setup-words'));
    expect(d.open(LayerKind.setupLock), const Replace('setup-lock'));
    expect(d.state.layers, [LayerKind.setupLock]);
    expect(d.close(LayerKind.setupLock), const Replace('setup-start'));
    expect(d.state.layers, [LayerKind.setupStart]);
    expect(d.open(LayerKind.setupRestore), const Replace('setup-restore'));
    expect(d.close(LayerKind.setupRestore), const Replace('setup-start'));
    expect(d.state.layers, [LayerKind.setupStart]);
    expect(d.open(LayerKind.setupRestore), const Replace('setup-restore'));
    expect(d.open(LayerKind.setupLock), const Replace('setup-lock'));
    expect(d.open(LayerKind.setupStart), const None());
    expect(d.state.serial, 1);
    expect(d.state.ownedEntries, isEmpty);

    d.send(const SetupDone(), d.clock + 10);
    expect(d.command, const Replace(null));
    expect(d.state.hasIdentity, isTrue);
    expect(d.state.layers, isEmpty);
    expect(d.state.serial, 1);

    for (final token in ['setup-start', 'setup-words', 'setup-restore', 'setup-lock']) {
      d.state = d.state.copyWith(serial: 2);
      expect(d.pop(1, token), const Replace(null), reason: token);
      expect(d.state.layers, isEmpty, reason: token);
      final booted = started(serial: 1, token: token);
      expect(booted.command, const Replace(null), reason: token);
      expect(booted.state.layers, isEmpty, reason: token);
    }
  });

  test('NAV-24 only a start without a usable state raises the remembered room, in the same entry', () {
    const withRoom = MemoPlace(tab: NavTab.settings, hasRoom: true);
    for (final token in <String?>[null, 'not-in-table']) {
      final d = started(serial: 3, token: token, place: withRoom);
      expect(d.command, const Replace('room'), reason: '$token');
      expect(d.state.layers, [LayerKind.room], reason: '$token');
      expect(d.state.serial, 3, reason: '$token');
      expect(d.state.ownedEntries, {1, 2}, reason: '$token');
      expect(d.state.tab, NavTab.settings, reason: '$token');
    }

    final noRoom = started(serial: 3, place: const MemoPlace(tab: NavTab.contacts));
    expect(noRoom.command, const Replace(null));
    expect(noRoom.state.tab, NavTab.contacts);
    expect(noRoom.state.layers, isEmpty);

    final noPlace = started(serial: 3);
    expect(noPlace.command, const Replace(null));
    expect(noPlace.state.tab, NavTab.board);

    // A token that is in the table does not get this replace.
    final room = started(serial: 3, token: 'room', place: withRoom);
    expect(room.command, const None());
    expect(room.state.layers, [LayerKind.room]);
    final sheet = started(serial: 3, token: 'offer', place: withRoom);
    expect(sheet.command, const Replace(null));
    expect(sheet.state.layers, isEmpty);
    final setupToken = started(serial: 3, token: 'setup-lock', place: withRoom);
    expect(setupToken.command, const Replace(null));
    expect(setupToken.state.layers, isEmpty);

    final fresh = started(serial: 3, place: withRoom, identity: false);
    expect(fresh.command, const Replace('setup-start'));
    expect(fresh.state.layers, [LayerKind.setupStart]);
  });

  test('NAV-25 an open the layer below does not allow, and a close of another kind, are dropped', () {
    final board = started();
    expect(board.open(LayerKind.receiveSheet), const None());
    expect(board.open(LayerKind.contactSheet), const None());
    expect(board.open(LayerKind.wordsSheet), const None());
    expect(board.open(LayerKind.setupStart), const None());
    expect(board.state.layers, isEmpty);
    expect(board.state.serial, 0);

    final contacts = started(place: const MemoPlace(tab: NavTab.contacts));
    expect(contacts.open(LayerKind.offerSheet), const None());
    expect(contacts.open(LayerKind.connect), const Push('connect'));
    expect(contacts.open(LayerKind.offerSheet), const None());
    expect(contacts.state.layers, [LayerKind.connect]);

    final sheet = stacked([LayerKind.offerSheet]);
    expect(sheet.close(LayerKind.audienceSheet), const None());
    expect(sheet.close(LayerKind.confirmDialog), const None());
    expect(sheet.state.layers, [LayerKind.offerSheet]);
    expect(sheet.state.awaitingPop, isFalse);

    final root = started();
    expect(root.close(LayerKind.offerSheet), const None());
  });

  test('NAV-26 the audience sheet opens from the board and from the offer sheet only', () {
    final board = started();
    expect(board.open(LayerKind.audienceSheet), const Push('audience'));
    expect(board.state.layers, [LayerKind.audienceSheet]);

    final over = stacked([LayerKind.offerSheet, LayerKind.audienceSheet]);
    expect(over.command, const Push('audience'));
    expect(over.pop(1, 'offer'), const None());
    expect(over.state.layers, [LayerKind.offerSheet]);

    final contacts = started(place: const MemoPlace(tab: NavTab.contacts));
    expect(contacts.open(LayerKind.audienceSheet), const None());
    final settings = started(place: const MemoPlace(tab: NavTab.settings));
    expect(settings.open(LayerKind.audienceSheet), const None());
    final room = stacked([LayerKind.room]);
    expect(room.open(LayerKind.audienceSheet), const None());
    expect(room.state.layers, [LayerKind.room]);

    // After a reload the sheet is not drawn again; the board is.
    final reloaded = Driver(const NavState(tab: NavTab.settings, serial: 3, ownedEntries: {1, 2}));
    expect(reloaded.pop(2, 'audience'), const Replace(null));
    expect(reloaded.state.tab, NavTab.board);
    expect(reloaded.state.layers, isEmpty);
  });

  test('NAV-27 opening a trade from a received offer pushes the room, and its result does nothing', () {
    final d = started();
    expect(d.open(LayerKind.room), const Push('room'));
    expect(d.state.layers, [LayerKind.room]);
    expect(d.state.serial, 1);
    expect(d.state.ownedEntries, {1});

    final afterOpen = d.state;
    d.send(const ResultReady(LayerKind.room), d.clock + 10);
    expect(d.command, const None());
    expect(d.state.layers, afterOpen.layers);
    expect(d.state.serial, afterOpen.serial);
    expect(d.state.ownedEntries, afterOpen.ownedEntries);
    expect(d.state.awaitingPop, isFalse);
  });

  for (final tab in [NavTab.board, NavTab.contacts]) {
    test('opening a room replaces connect in history and returns to $tab', () {
      final d = started(place: MemoPlace(tab: tab));
      expect(d.open(LayerKind.connect), const Push('connect'));
      final afterConnect = d.state;

      // The connect entry can be replaced immediately, even within the push lock.
      d.send(const TapOpen(LayerKind.room), d.clock + 10);
      expect(d.command, const Replace('room'));
      expect(d.state.layers, [LayerKind.room]);
      expect(d.state.tab, tab);
      expect(d.state.serial, afterConnect.serial);
      expect(d.state.ownedEntries, afterConnect.ownedEntries);
      expect(d.state.lastPushAt, afterConnect.lastPushAt);
      expect(d.state.awaitingPop, isFalse);

      expect(d.close(LayerKind.room), const Back());
      expect(d.pop(0, null), const None());
      expect(d.state.layers, isEmpty);
      expect(d.state.tab, tab);

      expect(d.pop(1, 'room'), const None());
      expect(d.state.layers, [LayerKind.room]);
    });
  }

  test('opening a room while connect is closing waits for browser history', () {
    final d = stacked([LayerKind.connect]);
    expect(d.close(LayerKind.connect), const Back());
    expect(d.open(LayerKind.room), const None());
    expect(d.state.layers, [LayerKind.connect]);
    expect(d.pop(0, null), const None());
    expect(d.state.layers, isEmpty);
  });

  test('NAV-28 a covering overlay changes nothing: popstates close layers and never push', () {
    // The overlay itself is not an event of the reducer. Its whole effect is that the next steps are plain
    // popstates, so the walk below is what the adapter feeds while it is shown.
    final d = Driver(const NavState(layers: [LayerKind.room, LayerKind.offerSheet], serial: 2, ownedEntries: {1, 2}));
    d.activate(100);

    expect(d.pop(1, 'room'), const None());
    expect(d.state.layers, [LayerKind.room]);
    expect(d.command, isNot(isA<Push>()));

    expect(d.pop(0, null), const None());
    expect(d.state.layers, isEmpty);
    expect(d.state.tab, NavTab.board);
    expect(d.command, isNot(isA<Push>()));
    expect(d.state.ownedEntries, {1, 2});
  });

  test('NAV-29 the settings screen opens from the board and contacts tabs and closes back to them', () {
    for (final tab in [NavTab.board, NavTab.contacts]) {
      final d = started(place: MemoPlace(tab: tab));
      expect(d.open(LayerKind.settings), const Push('settings'), reason: '$tab');
      expect(d.state.layers, [LayerKind.settings], reason: '$tab');
      expect(d.state.tab, tab, reason: '$tab');

      expect(d.close(LayerKind.settings), const Back(), reason: '$tab');
      expect(d.pop(0, null), const None(), reason: '$tab');
      expect(d.state.layers, isEmpty, reason: '$tab');
      expect(d.state.tab, tab, reason: '$tab');
    }

    final popped = started(place: const MemoPlace(tab: NavTab.contacts));
    popped.open(LayerKind.settings);
    expect(popped.pop(0, null), const None());
    expect(popped.state.layers, isEmpty);
    expect(popped.state.tab, NavTab.contacts);

    expect(popped.pop(1, 'settings'), const None());
    expect(popped.state.layers, [LayerKind.settings]);

    final fromSettingsTab = started(place: const MemoPlace(tab: NavTab.settings));
    expect(fromSettingsTab.open(LayerKind.settings), const None());
    expect(fromSettingsTab.state.layers, isEmpty);
  });

  test('NAV-30 settings sheets and the confirm dialog open over the settings screen and close back to it', () {
    for (final (kind, token) in [
      (LayerKind.themeSheet, 'theme'),
      (LayerKind.legalSheet, 'legal'),
      (LayerKind.wordsSheet, 'words'),
      (LayerKind.lockChangeSheet, 'lock-change'),
      (LayerKind.lnAddressSheet, 'ln-address'),
      (LayerKind.wordsCheckSheet, 'words-check'),
      (LayerKind.confirmDialog, 'confirm'),
    ]) {
      final d = stacked([LayerKind.settings]);
      expect(d.open(kind), Push(token), reason: '$kind');
      expect(d.state.layers, [LayerKind.settings, kind], reason: '$kind');
      expect(d.close(kind), const Back(), reason: '$kind');
      expect(d.pop(1, 'settings'), const None(), reason: '$kind');
      expect(d.state.layers, [LayerKind.settings], reason: '$kind');
    }

    final theme = stacked([LayerKind.settings, LayerKind.themeSheet]);
    expect(theme.open(LayerKind.confirmDialog), const Push('confirm'));
    expect(theme.state.layers, [LayerKind.settings, LayerKind.themeSheet, LayerKind.confirmDialog]);

    expect(started().open(LayerKind.themeSheet), const None());
    final settingsTab = started(place: const MemoPlace(tab: NavTab.settings));
    expect(settingsTab.open(LayerKind.themeSheet), const Push('theme'));
  });

  test('NAV-31 a settings sheet whose entry we did not push falls back to the settings screen below it', () {
    final d = Driver(
      const NavState(layers: [LayerKind.settings, LayerKind.themeSheet], serial: 5, ownedEntries: {1, 2}),
    );
    expect(d.close(LayerKind.themeSheet), const Replace('settings'));
    expect(d.state.layers, [LayerKind.settings]);
    expect(d.state.tab, NavTab.board);
    expect(d.state.awaitingPop, isFalse);

    final reloaded = started(token: 'theme');
    expect(reloaded.command, const Replace(null));
    expect(reloaded.state.tab, NavTab.settings);
    expect(reloaded.state.layers, isEmpty);

    final reloadedSettings = started(
      token: 'settings',
      place: const MemoPlace(tab: NavTab.contacts),
    );
    expect(reloadedSettings.command, const Replace(null));
    expect(reloadedSettings.state.tab, NavTab.contacts);
    expect(reloadedSettings.state.layers, isEmpty);
  });
}
