library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../setup/setup_frame.dart';
import 'unlock_view_model.dart';

/// Asks for the PIN of a locked vault. After wrong PINs it shows the time left and takes no tries.
final class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

final class _UnlockScreenState extends State<UnlockScreen> {
  final _pin = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => UnlockViewModel(session: context.read<LockSession>(), clock: context.read<Clock>()),
    child: _UnlockView(pin: _pin),
  );
}

String _mmss(Duration d) {
  final total = d.inSeconds + (d.inMilliseconds % 1000 == 0 ? 0 : 1);
  final m = total ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

final class _UnlockView extends StatelessWidget {
  const _UnlockView({required this.pin});

  final TextEditingController pin;

  String? _error(AppLocalizations l10n, UnlockViewModel model) {
    final wait = model.waitLeft;
    if (wait != null) return l10n.lockErrPinWait(_mmss(wait));
    return switch (model.problem) {
      null => null,
      UnlockProblem.wrongPin => l10n.lockErrWrongPin,
      UnlockProblem.generic => l10n.lockErrGeneric,
      UnlockProblem.resetFailed => l10n.lockResetFailed,
    };
  }

  /// The PIN leaves the field as soon as it is sent, so a wrong try never leaves digits on screen.
  Future<void> _submit(UnlockViewModel model) async {
    final value = pin.text;
    pin.clear();
    await model.submit(value);
  }

  Future<void> _reset(BuildContext context, UnlockViewModel model) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showIlchonConfirmDialog(
      context,
      title: l10n.lockResetTitle,
      message: l10n.lockResetBody,
      confirmLabel: l10n.lockResetConfirm,
      cancelLabel: l10n.uiCancel,
      destructive: true,
    );
    if (confirmed) await model.reset();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<UnlockViewModel>();
    final theme = IlchonTheme.of(context);
    return SetupFrame(
      title: l10n.lockUnlockTitle,
      children: [
        Text(l10n.lockUnlockPinBody, style: theme.text.body1.copyWith(color: theme.colors.textDim)),
        const SizedBox(height: IlchonSpace.space16),
        Semantics(
          liveRegion: true,
          child: IlchonTextField(
            label: l10n.lockPin,
            kind: IlchonTextFieldKind.pin,
            controller: pin,
            maxLength: 6,
            autofocus: true,
            enabled: !model.blocked,
            errorText: _error(l10n, model),
            onSubmitted: (_) => _submit(model),
          ),
        ),
        const SizedBox(height: IlchonSpace.space24),
        IlchonButton(
          label: l10n.lockResetLink,
          variant: IlchonButtonVariant.text,
          destructive: true,
          onPressed: model.busy ? null : () => _reset(context, model),
        ),
      ],
      footer: [
        IlchonButton(
          label: l10n.lockUnlock,
          loading: model.busy,
          onPressed: model.blocked ? null : () => _submit(model),
        ),
      ],
    );
  }
}
