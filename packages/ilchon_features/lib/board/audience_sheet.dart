library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../contacts/contact_parts.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'board_view_models.dart';

/// The sheet that picks which contacts receive my offer.
final class AudienceSheet extends StatelessWidget {
  const AudienceSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => AudienceSheetViewModel(core: context.read<IlchonCore>()),
    child: const _SheetView(),
  );
}

final class _SheetView extends StatelessWidget {
  const _SheetView();

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<AudienceSheetViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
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
          Semantics(
            header: true,
            child: Text(l10n.audienceTitle, style: theme.text.heading3.copyWith(color: colors.text)),
          ),
          const SizedBox(height: IlchonSpace.space4),
          if (model.contacts.isEmpty)
            Text(l10n.boardNoContacts, style: theme.text.body2.copyWith(color: colors.textDim))
          else ...[
            Text(
              model.viewerCount == 0 ? l10n.boardChooseViewers : l10n.boardViewersCount(model.viewerCount),
              style: theme.text.body2.copyWith(color: colors.textDim),
            ),
            const SizedBox(height: IlchonSpace.space8),
            Text(l10n.audienceImmediateNote, style: theme.text.body2.copyWith(color: colors.text)),
            const SizedBox(height: IlchonSpace.space12),
            IlchonButtonGroup(
              backgroundColor: colors.homeSurface,
              children: [for (final contact in model.contacts) _Row(model: model, contact: contact)],
            ),
          ],
        ],
      ),
    );
  }
}

final class _Row extends StatelessWidget {
  const _Row({required this.model, required this.contact});

  final AudienceSheetViewModel model;
  final ContactView contact;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final name = contactDisplayName(l10n, contact);
    final on = model.isOn(contact);
    final pending = model.pending(contact.peer);
    return IlchonListRow(
      title: name,
      subtitle: model.failed(contact.peer)
          ? l10n.audienceFailed
          : contact.restored && !on
          ? l10n.audienceRestoredNote
          : model.hasActiveOffer && !on && model.isDefaultOn(contact)
          ? l10n.audienceExcludedCurrentNote
          : null,
      leading: ContactAvatar(name: contact.name, peer: contact.peer),
      trailing: IlchonToggle(
        value: on,
        label: name,
        onChanged: pending ? null : (v) => model.set(contact, on: v),
      ),
      onTap: pending ? null : () => model.set(contact, on: !on),
    );
  }
}
