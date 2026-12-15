library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_controller.dart';
import '../navigation/route_table.dart';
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

final class _SheetView extends StatefulWidget {
  const _SheetView();

  @override
  State<_SheetView> createState() => _SheetViewState();
}

final class _SheetViewState extends State<_SheetView> {
  bool _closingMissing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<ContactSheetViewModel>();
    NavController? nav;
    try {
      nav = context.watch<NavController>();
    } on ProviderNotFoundException {
      nav = null;
    }
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final contact = model.contact;
    if (contact == null) {
      final readyToClose =
          nav == null || (nav.state.layers.lastOrNull == LayerKind.contactSheet && !nav.state.awaitingPop);
      if (readyToClose && !_closingMissing) {
        _closingMissing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) model.close();
        });
      }
      return const SizedBox(height: IlchonSpace.space64);
    }
    _closingMissing = false;
    final reopening = contact.channel == ChannelView.reopening;
    final receivesSubtitle =
        model.hasActiveOffer && !model.receivesOffers && model.receivesNextOffers && !contact.restored
        ? l10n.contactsReceivesCurrentExcluded
        : l10n.audienceImmediateNote;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              IlchonSpace.space20,
              IlchonSpace.space4,
              IlchonSpace.space20,
              IlchonSpace.space12,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CoconutScaleInAnimation(
                      child: ContactAvatar(name: contact.name, peer: contact.peer, size: IlchonSpace.space64),
                    ),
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
                    if (reopening || contact.restored) ...[
                      const SizedBox(width: IlchonSpace.space8),
                      ContactBadges(contact: contact),
                    ],
                  ],
                ),
                const SizedBox(height: IlchonSpace.space20),
                IlchonButtonGroup(
                  backgroundColor: colors.homeSurface,
                  children: [
                    IlchonGroupRow(
                      title: l10n.contactsChannelLabel,
                      subtitle: reopening ? l10n.contactsChannelReopening : null,
                      valueText: reopening ? l10n.contactsBadgeReopening : l10n.contactsChannelOpen,
                    ),
                    IlchonGroupRow(
                      title: l10n.contactsReceivesLabel,
                      subtitle: receivesSubtitle,
                      trailing: IlchonToggle(
                        value: model.receivesOffers,
                        label: l10n.contactsReceivesLabel,
                        onChanged: model.busy
                            ? null
                            : (value) async {
                                final saved = await model.setReceivesOffers(value);
                                if (!saved && context.mounted) {
                                  showIlchonToast(
                                    context,
                                    l10n.contactsAudienceFailed,
                                    level: CoconutToastLevel.error,
                                    showIcon: true,
                                  );
                                }
                              },
                      ),
                    ),
                  ],
                ),
                if (model.canRename) ...[
                  const SizedBox(height: IlchonSpace.space20),
                  _NameEditor(key: ValueKey(contact.peer), contact: contact, model: model),
                ],
                if (model.canDelete) ...[
                  const SizedBox(height: IlchonSpace.space12),
                  IlchonButton(
                    label: l10n.contactsDeleteAction,
                    variant: IlchonButtonVariant.text,
                    destructive: true,
                    loading: model.deleting,
                    onPressed: model.busy ? null : model.askDelete,
                  ),
                ],
              ],
            ),
          ),
        ),
        IlchonFixedBottomBar(
          backgroundColor: colors.sheet,
          child: IlchonButton(label: l10n.contactsOpenRoom, onPressed: model.deleting ? null : model.openRoom),
        ),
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
    final l10n = IlchonLocalizations.of(context)!;
    final saved = await widget.model.rename(_name.text);
    if (saved && mounted) {
      showIlchonToast(context, l10n.contactsSaved, level: CoconutToastLevel.success, showIcon: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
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
        IlchonText(l10n.contactsNameHelper, style: theme.text.body3.copyWith(color: theme.colors.textDim)),
        const SizedBox(height: IlchonSpace.space12),
        IlchonButton(
          label: l10n.contactsSave,
          variant: IlchonButtonVariant.secondary,
          loading: widget.model.saving,
          onPressed: widget.model.busy ? null : _save,
        ),
      ],
    );
  }
}
