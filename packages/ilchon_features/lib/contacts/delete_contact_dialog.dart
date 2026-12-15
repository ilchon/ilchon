library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'contact_renaming.dart';

/// Declarative confirmation dialog before removing the focused contact.
final class DeleteContactDialog extends StatefulWidget {
  const DeleteContactDialog({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  State<DeleteContactDialog> createState() => _DeleteContactDialogState();
}

final class _DeleteContactDialogState extends State<DeleteContactDialog> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _confirm() async {
    if (_busy) return;
    final core = context.read<IlchonCore>();
    final peer = context.read<PeerFocus>().peer;
    final deleting = contactDeletingOf(core);
    final l10n = IlchonLocalizations.of(context)!;
    if (deleting == null || peer == null) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _busy = true;
      _failed = false;
    });
    final deleted = await deleting.remove(peer);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!deleted) {
      setState(() => _failed = true);
      return;
    }
    showIlchonToast(context, l10n.contactsDeleteSuccess, level: CoconutToastLevel.success, showIcon: true);
    widget.dispatch(const Close(LayerKind.deleteContactDialog));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    return IlchonConfirmDialog(
      title: l10n.contactsDeleteTitle,
      message: l10n.contactsDeleteBody,
      cancelLabel: l10n.uiCancel,
      confirmLabel: l10n.contactsDeleteConfirm,
      destructive: true,
      busy: _busy,
      onCancel: () => widget.dispatch(const Close(LayerKind.deleteContactDialog)),
      onConfirm: _confirm,
      body: _failed
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space24),
              child: Semantics(
                liveRegion: true,
                child: IlchonText(
                  l10n.contactsDeleteFailed,
                  textAlign: TextAlign.center,
                  style: theme.text.body3.copyWith(color: theme.colors.dangerText),
                ),
              ),
            )
          : null,
    );
  }
}
