library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../contacts/contact_parts.dart';
import '../l10n/generated/app_localizations.dart';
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
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<AudienceSheetViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: IlchonSpace.space4, bottom: IlchonSpace.space20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space20),
            child: Semantics(
              header: true,
              child: Text(l10n.audienceTitle, style: theme.text.heading3.copyWith(color: colors.text)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              IlchonSpace.space20,
              IlchonSpace.space4,
              IlchonSpace.space20,
              IlchonSpace.space8,
            ),
            child: Text(
              model.viewerCount == 0
                  ? (model.contacts.isEmpty ? l10n.boardViewersAdd : l10n.boardViewersChoose)
                  : l10n.boardViewersCount(model.viewerCount),
              style: theme.text.body2.copyWith(color: colors.textDim),
            ),
          ),
          if (model.contacts.isEmpty)
            Padding(
              padding: const EdgeInsets.all(IlchonSpace.space20),
              child: Text(l10n.boardNoContacts, style: theme.text.body2.copyWith(color: colors.textDim)),
            ),
          for (final contact in model.contacts) _Row(model: model, contact: contact),
          if (model.problem == BoardProblem.audience)
            Padding(
              padding: const EdgeInsets.only(
                left: IlchonSpace.space20,
                top: IlchonSpace.space8,
                right: IlchonSpace.space20,
              ),
              child: Semantics(
                liveRegion: true,
                child: Text(l10n.audienceFailed, style: theme.text.body2.copyWith(color: colors.dangerText)),
              ),
            ),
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
    final l10n = AppLocalizations.of(context)!;
    final name = contactDisplayName(l10n, contact);
    final on = model.isOn(contact);
    return IlchonListRow(
      title: name,
      subtitle: contact.restored && !on ? l10n.audienceRestoredNote : null,
      leading: ContactAvatar(name: contact.name, peer: contact.peer),
      trailing: IlchonToggle(
        value: on,
        label: name,
        onChanged: (v) => model.set(contact, on: v),
      ),
      onTap: () => model.set(contact, on: !on),
    );
  }
}
