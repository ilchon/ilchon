import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/ilchon_features.dart';

final _tokenShape = RegExp(r'^[a-z][a-z0-9-]{1,15}$');

LayerSpec _row(LayerKind kind) => routeTable.singleWhere((row) => row.kind == kind);

void main() {
  test('ROUTE-01 every layer kind has exactly one row', () {
    for (final kind in LayerKind.values) {
      expect(routeTable.where((row) => row.kind == kind), hasLength(1), reason: '$kind');
    }
    expect(routeTable, hasLength(LayerKind.values.length));
  });

  test('ROUTE-02 tokens match the token shape and are all different', () {
    final tokens = routeTable.map((row) => row.token).toList();
    for (final token in tokens) {
      expect(_tokenShape.hasMatch(token), isTrue, reason: token);
    }
    expect(tokens.toSet(), hasLength(tokens.length));
    expect(routeTable, isNotEmpty);
  });

  test('opening a room replaces connect while keeping a valid parent', () {
    expect(routeTable.where((row) => row.replaces != null).map((row) => row.kind), [LayerKind.room]);
    final room = _row(LayerKind.room);
    expect(room.replaces, LayerKind.connect);
    expect(room.parents, containsAll(_row(LayerKind.connect).parents));
    expect(room.parents, isNot(contains(const LayerParent(LayerKind.connect))));
  });

  test('ROUTE-03 parents and fallbacks are valid and the rows are the agreed ones', () {
    expect(routeTable, isNotEmpty);
    final kindsInTable = routeTable.map((row) => row.kind).toSet();
    for (final row in routeTable) {
      for (final parent in row.parents) {
        switch (parent) {
          case LayerParent(:final kind):
            expect(kindsInTable, contains(kind), reason: '${row.kind} parent $kind');
          case TabParent():
          case RootParent():
        }
      }
      expect(FallbackParent.values, contains(row.fallbackParent));
    }

    // Rows that are not a layer's direct parents may still be a fallback target.
    expect(_row(LayerKind.setupStart).fallbackParent, FallbackParent.none);
    expect(_row(LayerKind.setupStart).parents, isEmpty);
    expect(_row(LayerKind.setupLock).fallbackParent, FallbackParent.setupStart);

    final expected = <LayerKind, (String, Presentation, RestoreSource, FallbackParent)>{
      LayerKind.room: ('room', Presentation.screen, RestoreSource.memoPlace, FallbackParent.memoTabOrBoard),
      LayerKind.connect: ('connect', Presentation.screen, RestoreSource.none, FallbackParent.memoTabOrBoard),
      LayerKind.offerSheet: ('offer', Presentation.sheet, RestoreSource.none, FallbackParent.board),
      LayerKind.audienceSheet: ('audience', Presentation.sheet, RestoreSource.none, FallbackParent.board),
      LayerKind.contactSheet: ('contact', Presentation.sheet, RestoreSource.none, FallbackParent.contacts),
      LayerKind.receiveSheet: ('receive', Presentation.sheet, RestoreSource.none, FallbackParent.room),
      LayerKind.doneSheet: ('done', Presentation.sheet, RestoreSource.none, FallbackParent.room),
      LayerKind.withdrawDialog: ('withdraw', Presentation.dialog, RestoreSource.none, FallbackParent.board),
      LayerKind.deleteContactDialog: (
        'delete-contact',
        Presentation.dialog,
        RestoreSource.none,
        FallbackParent.contacts,
      ),
      LayerKind.wordsSheet: ('words', Presentation.sheet, RestoreSource.none, FallbackParent.settings),
      LayerKind.lockChangeSheet: ('lock-change', Presentation.sheet, RestoreSource.none, FallbackParent.settings),
      LayerKind.lnAddressSheet: ('ln-address', Presentation.sheet, RestoreSource.none, FallbackParent.settings),
      LayerKind.wordsCheckSheet: ('words-check', Presentation.sheet, RestoreSource.none, FallbackParent.settings),
      LayerKind.confirmDialog: ('confirm', Presentation.dialog, RestoreSource.none, FallbackParent.belowOrRoot),
      LayerKind.scamCheckDialog: ('scam-check', Presentation.dialog, RestoreSource.none, FallbackParent.room),
      LayerKind.setupStart: ('setup-start', Presentation.screen, RestoreSource.none, FallbackParent.none),
      LayerKind.setupWords: ('setup-words', Presentation.screen, RestoreSource.none, FallbackParent.setupStart),
      LayerKind.setupRestore: ('setup-restore', Presentation.screen, RestoreSource.none, FallbackParent.setupStart),
      LayerKind.setupLock: ('setup-lock', Presentation.screen, RestoreSource.none, FallbackParent.setupStart),
      LayerKind.settings: ('settings', Presentation.screen, RestoreSource.none, FallbackParent.memoTabOrBoard),
      LayerKind.themeSheet: ('theme', Presentation.sheet, RestoreSource.none, FallbackParent.settings),
      LayerKind.legalSheet: ('legal', Presentation.sheet, RestoreSource.none, FallbackParent.settings),
    };
    for (final entry in expected.entries) {
      final row = _row(entry.key);
      expect((row.token, row.presentation, row.restoreFrom, row.fallbackParent), entry.value, reason: '${entry.key}');
    }

    // Who a layer may be opened on.
    Set<Object> parentsOf(LayerKind kind) => {
      for (final parent in _row(kind).parents)
        switch (parent) {
          LayerParent(:final kind) => kind,
          TabParent(:final tab) => tab,
          RootParent() => 'root',
        },
    };
    const allTabs = {NavTab.board, NavTab.contacts, NavTab.chats, NavTab.settings};
    expect(parentsOf(LayerKind.room), {...allTabs, LayerKind.contactSheet});
    expect(parentsOf(LayerKind.connect), {NavTab.board, NavTab.contacts, NavTab.chats});
    expect(parentsOf(LayerKind.offerSheet), {NavTab.board});
    expect(parentsOf(LayerKind.audienceSheet), {LayerKind.offerSheet, NavTab.board});
    expect(parentsOf(LayerKind.contactSheet), {NavTab.contacts});
    expect(parentsOf(LayerKind.receiveSheet), {LayerKind.room});
    expect(parentsOf(LayerKind.doneSheet), {LayerKind.room});
    expect(parentsOf(LayerKind.withdrawDialog), {NavTab.board, LayerKind.offerSheet});
    expect(parentsOf(LayerKind.deleteContactDialog), {LayerKind.contactSheet, NavTab.contacts});
    for (final kind in [
      LayerKind.wordsSheet,
      LayerKind.lockChangeSheet,
      LayerKind.lnAddressSheet,
      LayerKind.wordsCheckSheet,
      LayerKind.themeSheet,
      LayerKind.legalSheet,
    ]) {
      expect(parentsOf(kind), {LayerKind.settings, NavTab.settings}, reason: '$kind');
    }
    expect(parentsOf(LayerKind.settings), {NavTab.board, NavTab.contacts, NavTab.chats});
    expect(parentsOf(LayerKind.scamCheckDialog), {LayerKind.room});
    expect(parentsOf(LayerKind.setupWords), {LayerKind.setupStart});
    expect(parentsOf(LayerKind.setupRestore), {LayerKind.setupStart});
    expect(parentsOf(LayerKind.setupLock), {LayerKind.setupWords, LayerKind.setupRestore});
    final underConfirm = parentsOf(LayerKind.confirmDialog);
    expect(underConfirm, containsAll([...allTabs, 'root']));
    for (final kind in LayerKind.values.where((kind) => kind != LayerKind.confirmDialog)) {
      expect(underConfirm, contains(kind), reason: '$kind');
    }
  });
}
