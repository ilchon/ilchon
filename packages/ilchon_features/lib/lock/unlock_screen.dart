library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import 'unlock_view_model.dart';

/// Asks for the PIN of a locked vault. After wrong PINs it shows the time left and takes no tries.
final class UnlockScreen extends StatelessWidget {
  const UnlockScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => UnlockViewModel(session: context.read<LockSession>(), clock: context.read<Clock>()),
    child: const _UnlockView(),
  );
}

String _mmss(Duration d) {
  final total = d.inSeconds + (d.inMilliseconds % 1000 == 0 ? 0 : 1);
  final m = total ~/ 60;
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

final class _UnlockView extends StatefulWidget {
  const _UnlockView();

  @override
  State<_UnlockView> createState() => _UnlockViewState();
}

final class _UnlockViewState extends State<_UnlockView> {
  static const _pinLength = 6;
  String _pin = '';
  bool _submitting = false;
  bool _confirmingReset = false;
  int _errorEpoch = 0;

  @override
  void dispose() {
    _pin = '';
    super.dispose();
  }

  String? _error(IlchonLocalizations l10n, UnlockViewModel model) {
    final wait = model.waitLeft;
    if (wait != null) return l10n.lockErrPinWait(_mmss(wait));
    return switch (model.problem) {
      null => null,
      UnlockProblem.wrongPin => l10n.lockErrWrongPin,
      UnlockProblem.generic => l10n.lockErrGeneric,
      UnlockProblem.resetFailed => l10n.lockResetFailed,
    };
  }

  Future<void> _enterDigit(String digit, UnlockViewModel model) async {
    if (model.blocked || _submitting || _pin.length >= _pinLength) return;
    final entered = _pin + digit;
    if (entered.length < _pinLength) {
      setState(() => _pin = entered);
      return;
    }
    setState(() {
      _pin = '';
      _submitting = true;
    });
    var ok = false;
    try {
      ok = await model.submit(entered);
    } finally {
      if (mounted && !ok) {
        setState(() {
          _submitting = false;
          _pin = '';
          _errorEpoch++;
        });
      }
    }
  }

  void _askReset() => setState(() => _confirmingReset = true);

  void _cancelReset() => setState(() => _confirmingReset = false);

  Future<void> _confirmReset(UnlockViewModel model) async {
    setState(() {
      _confirmingReset = false;
      _pin = '';
    });
    await model.reset();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<UnlockViewModel>();
    final colors = IlchonTheme.of(context).colors;
    return Stack(
      children: [
        ColoredBox(
          color: colors.bg,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    IlchonSpace.page,
                    IlchonSpace.space32,
                    IlchonSpace.page,
                    IlchonSpace.space8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: CoconutScaleInAnimation(child: IlchonBrandMark(size: IlchonBrandMarkSize.md)),
                      ),
                      const SizedBox(height: IlchonSpace.space16),
                      Expanded(
                        child: IlchonPinPad(
                          title: l10n.lockUnlockTitle,
                          subtitle: l10n.pinUnlockPrompt,
                          pin: _pin,
                          length: _pinLength,
                          enabled: model.waitLeft == null,
                          filledCount: _submitting ? _pinLength : null,
                          busy: model.busy || _submitting,
                          busyLabel: _submitting ? l10n.pinUnlockChecking : null,
                          errorEpoch: _errorEpoch,
                          errorText: _error(l10n, model),
                          deleteLabel: l10n.pinKeypadDelete,
                          clearLabel: l10n.pinKeypadClear,
                          onDigit: (digit) => _enterDigit(digit, model),
                          onClear: () {
                            if (!model.blocked && _pin.isNotEmpty) setState(() => _pin = '');
                          },
                          onDelete: () {
                            if (_pin.isNotEmpty) setState(() => _pin = _pin.substring(0, _pin.length - 1));
                          },
                          footer: IlchonButton(
                            label: l10n.pinForgotLink,
                            variant: IlchonButtonVariant.text,
                            destructive: true,
                            expand: false,
                            onPressed: model.busy || _submitting ? null : _askReset,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_confirmingReset)
          IlchonConfirmOverlay(
            onDismiss: _cancelReset,
            dialog: IlchonConfirmDialog(
              title: l10n.lockResetTitle,
              message: l10n.lockResetBody,
              confirmLabel: l10n.lockResetConfirm,
              cancelLabel: l10n.uiCancel,
              destructive: true,
              onCancel: _cancelReset,
              onConfirm: () => _confirmReset(model),
            ),
          ),
      ],
    );
  }
}
