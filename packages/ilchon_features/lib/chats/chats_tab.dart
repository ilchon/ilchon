library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../board/board_parts.dart';
import '../contacts/contact_parts.dart';
import '../contacts/contacts_view_models.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;

/// The chats tab: 1:1 conversations sorted by latest activity with unread indicators.
final class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    if (context.read<ContactsViewModel?>() != null) return const _ChatsView();
    return ChangeNotifierProvider(
      create: (context) =>
          ContactsViewModel(core: context.read<IlchonCore>(), focus: context.read<PeerFocus>(), dispatch: dispatch),
      child: const _ChatsView(),
    );
  }
}

final class _ChatsView extends StatelessWidget {
  const _ChatsView();

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<ContactsViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final rooms = model.allActiveRooms;
    late final dateFormat = DateFormat.yMd(l10n.localeName).add_Hm();
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: rooms.isEmpty
                ? ListView(
                    padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page, vertical: IlchonSpace.space16),
                    children: const [_Empty()],
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page, vertical: IlchonSpace.space12),
                    children: [
                      CoconutFadeInAnimation(
                        child: IlchonButtonGroup(
                          backgroundColor: colors.homeSurface,
                          children: [
                            for (final contact in rooms)
                              _RoomRow(
                                contact: contact,
                                preview: _previewText(l10n, model.lastLine(contact.peer)),
                                time: dateFormat.format(
                                  DateTime.fromMillisecondsSinceEpoch(model.lastActivity(contact.peer).epochMs),
                                ),
                                unread: model.hasUnread(contact.peer),
                                onTap: () => model.openRoom(contact),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  static String _previewText(IlchonLocalizations l10n, RoomLine? line) => switch (line) {
    ChatLine(:final text) when text.trim().isNotEmpty => text.trim().replaceAll(RegExp(r'\s+'), ' '),
    DoneLine() => l10n.chatsDonePreview(formatOfferAmount(line.amount, line.currency, line.unit)),
    _ => l10n.chatsEmptyPreview,
  };
}

final class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.contact,
    required this.preview,
    required this.time,
    required this.unread,
    required this.onTap,
  });

  final ContactView contact;
  final String preview;
  final String time;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final name = contactDisplayName(l10n, contact);
    final subtitle = '$preview · $time';
    return IlchonGroupRow(
      title: name,
      subtitle: subtitle,
      semanticLabel: [name, preview, time, if (unread) l10n.contactsUnreadBadge, l10n.contactsOpenRoom].join(', '),
      leading: ContactAvatar(name: contact.name, peer: contact.peer),
      trailing: unread ? ContactBadge(label: l10n.contactsUnreadBadge) : null,
      showChevron: true,
      onTap: onTap,
    );
  }
}

final class _Empty extends StatelessWidget {
  const _Empty();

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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.chatsEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.text.heading4.copyWith(color: colors.text),
            ),
            const SizedBox(height: IlchonSpace.space8),
            IlchonText(
              l10n.chatsEmptyBody,
              textAlign: TextAlign.center,
              style: theme.text.body2.copyWith(color: colors.textDim),
            ),
          ],
        ),
      ),
    );
  }
}
