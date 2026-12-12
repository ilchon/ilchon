library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../l10n/generated/app_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'contact_parts.dart';
import 'contacts_view_models.dart';

/// The contacts tab: everyone I met in person, newest first, and the way to connect with someone new.
final class ContactsTab extends StatelessWidget {
  const ContactsTab({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        ContactsViewModel(core: context.read<IlchonCore>(), focus: context.read<PeerFocus>(), dispatch: dispatch),
    child: const _ContactsView(),
  );
}

final class _ContactsView extends StatelessWidget {
  const _ContactsView();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<ContactsViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final contacts = model.contacts;
    final visible = model.visible;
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    IlchonSpace.page,
                    IlchonSpace.space20,
                    IlchonSpace.page,
                    IlchonSpace.space8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(l10n.contactsTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                      ),
                      const SizedBox(height: IlchonSpace.space4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(l10n.contactsIntro, style: theme.text.body2.copyWith(color: colors.textDim)),
                          ),
                          if (contacts.isNotEmpty) ...[
                            const SizedBox(width: IlchonSpace.space8),
                            ContactBadge(label: l10n.contactsCount(contacts.length)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: IlchonSpace.space12),
                if (contacts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: IlchonSpace.page,
                      right: IlchonSpace.page,
                      bottom: IlchonSpace.space8,
                    ),
                    child: IlchonTextField(label: l10n.contactsSearchLabel, onChanged: model.search),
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
                            IlchonButtonGroup(
                              backgroundColor: colors.homeSurface,
                              children: [
                                for (final contact in visible)
                                  _ContactRow(contact: contact, onTap: () => model.open(contact)),
                              ],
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

final class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.onTap});

  final ContactView contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return IlchonCard(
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
          Text(
            l10n.contactsEmptyBody,
            textAlign: TextAlign.center,
            style: theme.text.body1.copyWith(color: colors.textDim),
          ),
          const SizedBox(height: IlchonSpace.space24),
          IlchonButton(label: l10n.contactsConnect, onPressed: onConnect),
        ],
      ),
    );
  }
}
