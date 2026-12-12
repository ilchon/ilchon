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

/// The sheet about the contact chosen in [PeerFocus]: since when, the channel, my offers, and the room.
final class ContactSheet extends StatelessWidget {
  const ContactSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        ContactSheetViewModel(core: context.read<IlchonCore>(), focus: context.read<PeerFocus>(), dispatch: dispatch),
    child: const _SheetView(),
  );
}

final class _SheetView extends StatelessWidget {
  const _SheetView();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<ContactSheetViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final contact = model.contact;
    if (contact == null) return const SizedBox(height: IlchonSpace.space64);
    final reopening = contact.channel == ChannelView.reopening;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        IlchonSpace.space20,
        IlchonSpace.space4,
        IlchonSpace.space20,
        IlchonSpace.space20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ContactAvatar(name: contact.name, peer: contact.peer, size: IlchonSpace.space48),
              const SizedBox(width: IlchonSpace.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        contactDisplayName(l10n, contact),
                        style: theme.text.heading3.copyWith(color: colors.text),
                      ),
                    ),
                    Text(
                      l10n.contactsSince(contactSinceDate(contact.since)),
                      style: theme.text.body2.copyWith(color: colors.textDim),
                    ),
                  ],
                ),
              ),
              if (contact.restored) ContactBadge(label: l10n.contactsBadgeRestored),
            ],
          ),
          const SizedBox(height: IlchonSpace.space20),
          IlchonCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Line(
                  label: l10n.contactsChannelLabel,
                  value: reopening ? l10n.contactsBadgeReopening : l10n.contactsChannelOpen,
                ),
                if (reopening)
                  Padding(
                    padding: const EdgeInsets.only(top: IlchonSpace.space4),
                    child: Text(l10n.contactsChannelReopening, style: theme.text.body3.copyWith(color: colors.textDim)),
                  ),
                const SizedBox(height: IlchonSpace.space12),
                _Line(
                  label: l10n.contactsReceivesLabel,
                  value: model.receivesOffers ? l10n.contactsReceivesYes : l10n.contactsReceivesNo,
                ),
              ],
            ),
          ),
          if (model.canRename) ...[
            const SizedBox(height: IlchonSpace.space20),
            _NameEditor(key: ValueKey(contact.peer), contact: contact, model: model),
          ],
          const SizedBox(height: IlchonSpace.space20),
          IlchonButton(label: l10n.contactsOpenRoom, onPressed: model.openRoom),
        ],
      ),
    );
  }
}

final class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(label, style: theme.text.body1.copyWith(color: theme.colors.textDim)),
        ),
        Text(value, style: theme.text.body1.copyWith(color: theme.colors.text)),
      ],
    );
  }
}

final class _NameEditor extends StatefulWidget {
  const _NameEditor({super.key, required this.contact, required this.model});

  final ContactView contact;
  final ContactSheetViewModel model;

  @override
  State<_NameEditor> createState() => _NameEditorState();
}

final class _NameEditorState extends State<_NameEditor> {
  late final TextEditingController _name = TextEditingController(text: widget.contact.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final saved = await widget.model.rename(_name.text);
    if (saved && mounted) showIlchonToast(context, l10n.contactsSaved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IlchonTextField(
          label: l10n.contactsNameLabel,
          controller: _name,
          hintText: l10n.contactsNamePlaceholder,
          errorText: widget.model.saveFailed ? l10n.contactsSaveFailed : null,
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: IlchonSpace.space4),
        Text(l10n.contactsNameHelper, style: theme.text.body3.copyWith(color: theme.colors.textDim)),
        const SizedBox(height: IlchonSpace.space12),
        IlchonButton(
          label: l10n.contactsSave,
          variant: IlchonButtonVariant.secondary,
          loading: widget.model.saving,
          onPressed: _save,
        ),
      ],
    );
  }
}
