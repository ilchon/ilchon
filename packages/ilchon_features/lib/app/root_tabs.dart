import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../board/board_tab.dart';
import '../contacts/contacts_tab.dart';
import '../contacts/contacts_view_models.dart';
import '../l10n/generated/app_localizations.dart';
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
      child:
          child ??
          IndexedStack(
            sizing: StackFit.expand,
            index: tab == NavTab.board ? 0 : 1,
            children: [
              _panel(NavTab.board, BoardTab(dispatch: dispatch)),
              _panel(NavTab.contacts, ContactsTab(dispatch: dispatch)),
            ],
          ),
    );
  }

  Widget _panel(NavTab panel, Widget content) {
    final active = tab == panel;
    return TickerMode(
      enabled: active,
      child: ExcludeSemantics(
        excluding: !active,
        child: IgnorePointer(ignoring: !active, child: content),
      ),
    );
  }

  Widget _content(BuildContext context, Widget body) {
    final unread = context.select<ContactsViewModel?, bool>((model) => model?.hasUnreadRooms ?? false);
    final l10n = AppLocalizations.of(context)!;
    final colors = IlchonTheme.of(context).colors;
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HomeAppBar(dispatch: dispatch),
                if (tab != NavTab.settings)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      IlchonSpace.page,
                      IlchonSpace.space4,
                      IlchonSpace.page,
                      IlchonSpace.space8,
                    ),
                    child: IlchonSegmentedControl<NavTab>(
                      segments: [
                        IlchonSegment(value: NavTab.board, label: l10n.homeTabOffers),
                        IlchonSegment(
                          value: NavTab.contacts,
                          label: unread
                              ? '${l10n.homeTabContacts} · ${l10n.contactsUnreadBadge}'
                              : l10n.homeTabContacts,
                        ),
                      ],
                      selected: tab,
                      onChanged: (next) => dispatch(TabSelect(next)),
                    ),
                  ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _HomeAppBar extends StatelessWidget {
  const _HomeAppBar({required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
            IlchonWordmark(size: IlchonWordmarkSize.compact, semanticLabel: l10n.lockAppName, header: true),
            if (core != null) ...[
              const SizedBox(width: IlchonSpace.space12),
              ViewStreamBuilder<int>(
                stream: core.openRelays,
                builder: (context, count) => _RelayDot(open: count > 0),
              ),
            ],
            const Spacer(),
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

/// A small dot: the success color while a relay is open, the warning color while none is.
final class _RelayDot extends StatelessWidget {
  const _RelayDot({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = IlchonTheme.of(context).colors;
    return Semantics(
      label: open ? l10n.settingsRelayStatusConnected : l10n.settingsRelayStatusConnecting,
      child: SizedBox.square(
        dimension: IlchonSize.statusDot,
        child: DecoratedBox(
          decoration: BoxDecoration(color: open ? colors.success : colors.warning, shape: BoxShape.circle),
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
