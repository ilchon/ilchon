library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'contact_parts.dart';
import 'contacts_view_models.dart';

/// The contacts tab: everyone I met in person, newest first, and the way to connect with someone new.
final class ContactsTab extends StatelessWidget {
  const ContactsTab({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    // The home hub shares these subscriptions with the unread indicator on the tab.
    if (context.read<ContactsViewModel?>() != null) return const _ContactsView();
    return ChangeNotifierProvider(
      create: (context) =>
          ContactsViewModel(core: context.read<IlchonCore>(), focus: context.read<PeerFocus>(), dispatch: dispatch),
      child: const _ContactsView(),
    );
  }
}

final class _ContactsView extends StatefulWidget {
  const _ContactsView();

  @override
  State<_ContactsView> createState() => _ContactsViewState();
}

final class _ContactsViewState extends State<_ContactsView> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: context.read<ContactsViewModel>().query);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<ContactsViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final contacts = model.contacts;
    final visible = model.visible;
    final rooms = model.activeRooms;
    late final dateFormat = DateFormat.yMd(l10n.localeName).add_Hm();
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: IlchonSpace.space12),
                if (contacts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: IlchonSpace.page,
                      right: IlchonSpace.page,
                      bottom: IlchonSpace.space8,
                    ),
                    child: IlchonTextField(
                      controller: _search,
                      label: l10n.contactsSearchLabel,
                      onChanged: model.search,
                    ),
                  ),
                Expanded(
                  child: contacts.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page),
                          children: [_Empty(onConnect: model.connect)],
                        )
                      : visible.isEmpty
                      ? Center(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              l10n.contactsSearchEmpty,
                              style: theme.text.body1.copyWith(color: colors.textDim),
                            ),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page),
                          children: [
                            if (rooms.isNotEmpty) ...[
                              _Heading(title: l10n.contactsActiveTradesTitle),
                              CoconutFadeInAnimation(
                                child: IlchonButtonGroup(
                                  backgroundColor: colors.homeSurface,
                                  children: [
                                    for (final contact in rooms)
                                      _RoomRow(
                                        contact: contact,
                                        time: dateFormat.format(
                                          DateTime.fromMillisecondsSinceEpoch(model.lastActivity(contact.peer).epochMs),
                                        ),
                                        unread: model.hasUnread(contact.peer),
                                        onTap: () => model.openRoom(contact),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: IlchonSpace.space16),
                            ],
                            _Heading(title: l10n.contactsTitle, count: l10n.contactsCount(contacts.length)),
                            CoconutFadeInAnimation(
                              child: IlchonButtonGroup(
                                backgroundColor: colors.homeSurface,
                                children: [
                                  for (final contact in visible)
                                    _ContactRow(contact: contact, onTap: () => model.open(contact)),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
                if (contacts.isNotEmpty)
                  IlchonFixedBottomBar(
                    backgroundColor: colors.homeBg,
                    child: IlchonButton(label: l10n.contactsConnect, onPressed: model.connect),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _Heading extends StatelessWidget {
  const _Heading({required this.title, this.count});

  final String title;
  final String? count;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: IlchonSpace.space8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: theme.text.heading4.copyWith(color: theme.colors.text)),
            ),
          ),
          if (count case final count?) ContactBadge(label: count),
        ],
      ),
    );
  }
}

final class _RoomRow extends StatelessWidget {
  const _RoomRow({required this.contact, required this.time, required this.unread, required this.onTap});

  final ContactView contact;
  final String time;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final name = contactDisplayName(l10n, contact);
    return IlchonGroupRow(
      title: name,
      subtitle: time,
      semanticLabel: [name, time, if (unread) l10n.contactsUnreadBadge, l10n.contactsOpenRoom].join(', '),
      leading: ContactAvatar(name: contact.name, peer: contact.peer),
      trailing: unread ? ContactBadge(label: l10n.contactsUnreadBadge) : null,
      showChevron: true,
      onTap: onTap,
    );
  }
}

final class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.onTap});

  final ContactView contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final name = contactDisplayName(l10n, contact);
    return IlchonGroupRow(
      title: name,
      subtitle: l10n.contactsSince(contactSinceDate(contact.since)),
      leading: ContactAvatar(name: contact.name, peer: contact.peer),
      trailing: ContactBadges(contact: contact),
      showChevron: true,
      onTap: onTap,
    );
  }
}

final class _Empty extends StatelessWidget {
  const _Empty({required this.onConnect});

  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return CoconutSlideUpAnimation(
      child: IlchonCard(
        color: colors.homeSurface,
        padding: const EdgeInsets.all(IlchonSpace.space20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.contactsEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.text.heading3.copyWith(color: colors.text),
            ),
            const SizedBox(height: IlchonSpace.space8),
            IlchonText(
              l10n.contactsEmptyBody,
              textAlign: TextAlign.center,
              style: theme.text.body1.copyWith(color: colors.textDim),
            ),
            const SizedBox(height: IlchonSpace.space24),
            IlchonButton(label: l10n.contactsConnect, onPressed: onConnect),
          ],
        ),
      ),
    );
  }
}
