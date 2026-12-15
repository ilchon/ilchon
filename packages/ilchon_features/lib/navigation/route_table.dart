/// The root tabs. A tab never reaches the browser history: it lives in memory only.
///
/// Named `NavTab` so that a screen can import this library next to the Material `Tab` widget.
enum NavTab { board, contacts, chats, settings }

enum Presentation { screen, sheet, dialog }

/// Where a layer is read back from when it is drawn again after a reload.
enum RestoreSource { none, memoPlace }

/// Where a layer goes when it is closed but its history entry is not one this app pushed.
enum FallbackParent { board, contacts, settings, room, memoTabOrBoard, belowOrRoot, setupStart, none }

enum LayerKind {
  room,
  connect,
  offerSheet,
  audienceSheet,
  contactSheet,
  receiveSheet,
  doneSheet,
  withdrawDialog,
  deleteContactDialog,
  wordsSheet,
  lockChangeSheet,
  lnAddressSheet,
  confirmDialog,
  setupStart,
  setupWords,
  setupRestore,
  setupLock,
  wordsCheckSheet,
  scamCheckDialog,
  settings,
  themeSheet,
  legalSheet,
}

/// What a layer may be opened on: another layer, a tab, or the bare root.
sealed class Parent {
  const Parent();
}

final class LayerParent extends Parent {
  const LayerParent(this.kind);

  final LayerKind kind;

  @override
  bool operator ==(Object other) => other is LayerParent && other.kind == kind;

  @override
  int get hashCode => Object.hash(LayerParent, kind);
}

final class TabParent extends Parent {
  const TabParent(this.tab);

  final NavTab tab;

  @override
  bool operator ==(Object other) => other is TabParent && other.tab == tab;

  @override
  int get hashCode => Object.hash(TabParent, tab);
}

final class RootParent extends Parent {
  const RootParent();

  @override
  bool operator ==(Object other) => other is RootParent;

  @override
  int get hashCode => (RootParent).hashCode;
}

/// One layer of the history. [token] is the only value that is ever written to `history.state`.
final class LayerSpec {
  const LayerSpec({
    required this.kind,
    required this.token,
    required this.presentation,
    required this.parents,
    required this.restoreFrom,
    required this.fallbackParent,
    this.replaces,
  });

  final LayerKind kind;
  final String token;
  final Presentation presentation;
  final List<Parent> parents;
  final RestoreSource restoreFrom;
  final FallbackParent fallbackParent;

  /// The top layer this route may replace in its current history entry.
  final LayerKind? replaces;
}

const List<Parent> _allTabs = [
  TabParent(NavTab.board),
  TabParent(NavTab.contacts),
  TabParent(NavTab.chats),
  TabParent(NavTab.settings),
];

/// Settings rows open on the settings screen layer, or on the settings tab that older roots still show.
const List<Parent> _settingsParents = [LayerParent(LayerKind.settings), TabParent(NavTab.settings)];

const List<LayerSpec> routeTable = [
  LayerSpec(
    kind: LayerKind.room,
    token: 'room',
    presentation: Presentation.screen,
    parents: [..._allTabs, LayerParent(LayerKind.contactSheet)],
    restoreFrom: RestoreSource.memoPlace,
    fallbackParent: FallbackParent.memoTabOrBoard,
    replaces: LayerKind.connect,
  ),
  LayerSpec(
    kind: LayerKind.connect,
    token: 'connect',
    presentation: Presentation.screen,
    parents: [TabParent(NavTab.board), TabParent(NavTab.contacts), TabParent(NavTab.chats)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.memoTabOrBoard,
  ),
  LayerSpec(
    kind: LayerKind.offerSheet,
    token: 'offer',
    presentation: Presentation.sheet,
    parents: [TabParent(NavTab.board)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.board,
  ),
  LayerSpec(
    kind: LayerKind.audienceSheet,
    token: 'audience',
    presentation: Presentation.sheet,
    parents: [LayerParent(LayerKind.offerSheet), TabParent(NavTab.board)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.board,
  ),
  LayerSpec(
    kind: LayerKind.contactSheet,
    token: 'contact',
    presentation: Presentation.sheet,
    parents: [TabParent(NavTab.contacts)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.contacts,
  ),
  LayerSpec(
    kind: LayerKind.receiveSheet,
    token: 'receive',
    presentation: Presentation.sheet,
    parents: [LayerParent(LayerKind.room)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.room,
  ),
  LayerSpec(
    kind: LayerKind.doneSheet,
    token: 'done',
    presentation: Presentation.sheet,
    parents: [LayerParent(LayerKind.room)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.room,
  ),
  LayerSpec(
    kind: LayerKind.withdrawDialog,
    token: 'withdraw',
    presentation: Presentation.dialog,
    parents: [TabParent(NavTab.board), LayerParent(LayerKind.offerSheet)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.board,
  ),
  LayerSpec(
    kind: LayerKind.deleteContactDialog,
    token: 'delete-contact',
    presentation: Presentation.dialog,
    parents: [LayerParent(LayerKind.contactSheet), TabParent(NavTab.contacts)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.contacts,
  ),
  LayerSpec(
    kind: LayerKind.wordsSheet,
    token: 'words',
    presentation: Presentation.sheet,
    parents: _settingsParents,
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.settings,
  ),
  LayerSpec(
    kind: LayerKind.lockChangeSheet,
    token: 'lock-change',
    presentation: Presentation.sheet,
    parents: _settingsParents,
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.settings,
  ),
  LayerSpec(
    kind: LayerKind.lnAddressSheet,
    token: 'ln-address',
    presentation: Presentation.sheet,
    parents: _settingsParents,
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.settings,
  ),
  LayerSpec(
    kind: LayerKind.wordsCheckSheet,
    token: 'words-check',
    presentation: Presentation.sheet,
    parents: _settingsParents,
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.settings,
  ),
  LayerSpec(
    kind: LayerKind.confirmDialog,
    token: 'confirm',
    presentation: Presentation.dialog,
    parents: [
      LayerParent(LayerKind.room),
      LayerParent(LayerKind.connect),
      LayerParent(LayerKind.offerSheet),
      LayerParent(LayerKind.audienceSheet),
      LayerParent(LayerKind.contactSheet),
      LayerParent(LayerKind.receiveSheet),
      LayerParent(LayerKind.doneSheet),
      LayerParent(LayerKind.withdrawDialog),
      LayerParent(LayerKind.deleteContactDialog),
      LayerParent(LayerKind.wordsSheet),
      LayerParent(LayerKind.lockChangeSheet),
      LayerParent(LayerKind.lnAddressSheet),
      LayerParent(LayerKind.setupStart),
      LayerParent(LayerKind.setupWords),
      LayerParent(LayerKind.setupRestore),
      LayerParent(LayerKind.setupLock),
      LayerParent(LayerKind.wordsCheckSheet),
      LayerParent(LayerKind.scamCheckDialog),
      LayerParent(LayerKind.settings),
      LayerParent(LayerKind.themeSheet),
      LayerParent(LayerKind.legalSheet),
      ..._allTabs,
      RootParent(),
    ],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.belowOrRoot,
  ),
  LayerSpec(
    kind: LayerKind.scamCheckDialog,
    token: 'scam-check',
    presentation: Presentation.dialog,
    parents: [LayerParent(LayerKind.room)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.room,
  ),
  LayerSpec(
    kind: LayerKind.settings,
    token: 'settings',
    presentation: Presentation.screen,
    parents: [TabParent(NavTab.board), TabParent(NavTab.contacts), TabParent(NavTab.chats)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.memoTabOrBoard,
  ),
  LayerSpec(
    kind: LayerKind.themeSheet,
    token: 'theme',
    presentation: Presentation.sheet,
    parents: _settingsParents,
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.settings,
  ),
  LayerSpec(
    kind: LayerKind.legalSheet,
    token: 'legal',
    presentation: Presentation.sheet,
    parents: _settingsParents,
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.settings,
  ),
  LayerSpec(
    kind: LayerKind.setupStart,
    token: 'setup-start',
    presentation: Presentation.screen,
    parents: [],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.none,
  ),
  LayerSpec(
    kind: LayerKind.setupWords,
    token: 'setup-words',
    presentation: Presentation.screen,
    parents: [LayerParent(LayerKind.setupStart)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.setupStart,
  ),
  LayerSpec(
    kind: LayerKind.setupRestore,
    token: 'setup-restore',
    presentation: Presentation.screen,
    parents: [LayerParent(LayerKind.setupStart)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.setupStart,
  ),
  LayerSpec(
    kind: LayerKind.setupLock,
    token: 'setup-lock',
    presentation: Presentation.screen,
    parents: [LayerParent(LayerKind.setupWords), LayerParent(LayerKind.setupRestore)],
    restoreFrom: RestoreSource.none,
    fallbackParent: FallbackParent.setupStart,
  ),
];

/// The row of [kind]. Throws if the table has none, which the route table tests rule out.
LayerSpec specOfKind(LayerKind kind) => routeTable.firstWhere((row) => row.kind == kind);

/// The row whose token is [token], or null for null and for a token the table does not know.
LayerSpec? specOfToken(String? token) {
  if (token == null) return null;
  for (final row in routeTable) {
    if (row.token == token) return row;
  }
  return null;
}
