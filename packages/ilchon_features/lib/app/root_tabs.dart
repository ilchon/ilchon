import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../board/board_tab.dart';
import '../chats/chats_tab.dart';
import '../contacts/contacts_tab.dart';
import '../contacts/contacts_view_models.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../settings/view_stream_builder.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'peer_focus.dart';

/// The home hub: the app name with the relay status, connect and settings actions,
/// the offers and contacts switch, and the content of [tab] below.
final class RootTabs extends StatelessWidget {
  const RootTabs({super.key, required this.tab, required this.dispatch, this.child});

  final NavTab tab;
  final NavDispatch dispatch;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final core = context.read<IlchonCore?>();
    final focus = context.read<PeerFocus?>();
    if (core == null || focus == null || tab == NavTab.settings) {
      return _content(context, child ?? const SizedBox.shrink());
    }
    return ChangeNotifierProvider(
      create: (_) => ContactsViewModel(core: core, focus: focus, dispatch: dispatch),
      builder: (context, body) => _content(context, body!),
      child: child ?? _TabStack(tab: tab, dispatch: dispatch),
    );
  }

  Widget _content(BuildContext context, Widget body) {
    final unreadCount = context.select<ContactsViewModel?, int>((model) => model?.unreadRoomCount ?? 0);
    final l10n = IlchonLocalizations.of(context)!;
    final colors = IlchonTheme.of(context).colors;
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        bottom: tab != NavTab.settings,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HomeAppBar(dispatch: dispatch),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    removeBottom: tab != NavTab.settings,
                    child: body,
                  ),
                ),
                if (tab != NavTab.settings)
                  IlchonTabBar(
                    items: [
                      IlchonTabItem(icon: IlchonIconKind.person, label: l10n.homeTabContacts),
                      IlchonTabItem(icon: IlchonIconKind.swap, label: l10n.homeTabOffers),
                      IlchonTabItem(icon: IlchonIconKind.chat, label: l10n.homeTabChats, badgeCount: unreadCount),
                    ],
                    selectedIndex: switch (tab) {
                      NavTab.contacts => 0,
                      NavTab.board => 1,
                      NavTab.chats => 2,
                      NavTab.settings => 1,
                    },
                    onSelected: (index) {
                      final next = switch (index) {
                        0 => NavTab.contacts,
                        1 => NavTab.board,
                        _ => NavTab.chats,
                      };
                      dispatch(TabSelect(next));
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The offers, contacts, and chats panels. Contacts and chats mount on first visit and stay alive.
final class _TabStack extends StatefulWidget {
  const _TabStack({required this.tab, required this.dispatch});

  final NavTab tab;
  final NavDispatch dispatch;

  @override
  State<_TabStack> createState() => _TabStackState();
}

final class _TabStackState extends State<_TabStack> {
  late bool _contactsMounted = widget.tab == NavTab.contacts;
  late bool _chatsMounted = widget.tab == NavTab.chats;

  @override
  void didUpdateWidget(_TabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tab == NavTab.contacts) _contactsMounted = true;
    if (widget.tab == NavTab.chats) _chatsMounted = true;
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      sizing: StackFit.expand,
      index: switch (widget.tab) {
        NavTab.board => 0,
        NavTab.contacts => 1,
        NavTab.chats => 2,
        NavTab.settings => 0,
      },
      children: [
        _panel(NavTab.board, BoardTab(dispatch: widget.dispatch)),
        _panel(NavTab.contacts, _contactsMounted ? ContactsTab(dispatch: widget.dispatch) : const SizedBox.shrink()),
        _panel(NavTab.chats, _chatsMounted ? ChatsTab(dispatch: widget.dispatch) : const SizedBox.shrink()),
      ],
    );
  }

  Widget _panel(NavTab panel, Widget content) {
    final active = widget.tab == panel;
    return TickerMode(
      enabled: active,
      child: ExcludeSemantics(
        excluding: !active,
        child: IgnorePointer(ignoring: !active, child: content),
      ),
    );
  }
}

final class _HomeAppBar extends StatelessWidget {
  const _HomeAppBar({required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    IlchonCore? core;
    try {
      core = Provider.of<IlchonCore>(context, listen: false);
    } on ProviderNotFoundException {
      core = null;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: IlchonSize.appbar),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  IlchonWordmark(size: IlchonWordmarkSize.compact, semanticLabel: l10n.lockAppName, header: true),
                  if (core != null)
                    Flexible(
                      child: ViewStreamBuilder<int>(
                        stream: core.openRelays,
                        builder: (context, count) => count > 0
                            ? const SizedBox.shrink()
                            : const Padding(
                                padding: EdgeInsets.only(left: IlchonSpace.space8),
                                child: _RelayConnectingBadge(),
                              ),
                      ),
                    ),
                ],
              ),
            ),
            _HomeAction(
              label: l10n.homeActionConnect,
              icon: IlchonIconKind.personAdd,
              onPressed: () => dispatch(const TapOpen(LayerKind.connect)),
            ),
            _HomeAction(
              label: l10n.homeActionSettings,
              icon: IlchonIconKind.settings,
              onPressed: () => dispatch(const TapOpen(LayerKind.settings)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown beside the wordmark only while no relay is connected, so normal operation stays uncluttered.
final class _RelayConnectingBadge extends StatelessWidget {
  const _RelayConnectingBadge();

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return Semantics(
      liveRegion: true,
      label: l10n.settingsRelayStatusConnecting,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(color: colors.warningSoft, borderRadius: BorderRadius.circular(IlchonRadius.pill)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space8, vertical: IlchonSpace.space4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: IlchonSize.statusDot,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: colors.warning, shape: BoxShape.circle),
                  ),
                ),
                const SizedBox(width: IlchonSpace.space6),
                Flexible(
                  child: Text(
                    l10n.settingsRelayStatusConnecting,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: theme.text.caption.copyWith(color: colors.warning, fontWeight: theme.typography.weightBold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _HomeAction extends StatelessWidget {
  const _HomeAction({required this.label, required this.icon, required this.onPressed});

  final String label;
  final IlchonIconKind icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    return SizedBox.square(
      dimension: IlchonSize.touch,
      child: IlchonShrinkButton(
        semanticLabel: label,
        onPressed: onPressed,
        child: Center(
          child: IlchonIcon(icon, size: IlchonSpace.space24, color: colors.text),
        ),
      ),
    );
  }
}
