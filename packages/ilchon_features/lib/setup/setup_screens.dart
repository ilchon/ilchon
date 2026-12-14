library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart' show pinProblem;
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../settings/backup_file_port.dart';
import 'setup_flow.dart';
import 'setup_frame.dart';
import 'setup_view_models.dart';

Future<bool> _toClipboard(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } on PlatformException {
    return false;
  }
}

/// The first screen: make a new key or restore one.
final class StartScreen extends StatelessWidget {
  const StartScreen({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => StartViewModel(flow: context.read<SetupFlow>(), dispatch: dispatch),
    child: const _StartView(),
  );
}

final class _StartView extends StatelessWidget {
  const _StartView();

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.read<StartViewModel>();
    final theme = IlchonTheme.of(context);
    return SetupFrame(
      backgroundColor: theme.colors.homeBg,
      children: [
        const SizedBox(height: IlchonSpace.space32),
        CoconutFadeInAnimation(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IlchonWordmark(size: IlchonWordmarkSize.hero, semanticLabel: l10n.lockAppName, header: true),
              ),
              const SizedBox(height: IlchonSpace.space16),
              IlchonText(l10n.lockSetupIntro, style: theme.text.body1.copyWith(color: theme.colors.textDim)),
              const SizedBox(height: IlchonSpace.space12),
              IlchonText(l10n.setupWalletSeparateNote, style: theme.text.body2.copyWith(color: theme.colors.textDim)),
            ],
          ),
        ),
        const SizedBox(height: IlchonSpace.space32),
        CoconutSlideUpAnimation(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PathCard(
                title: l10n.lockPathNew,
                help: l10n.lockPathNewHelp,
                icon: IlchonIconKind.key,
                onTap: model.chooseNew,
              ),
              const SizedBox(height: IlchonSpace.space12),
              _PathCard(
                title: l10n.lockPathRestore,
                help: l10n.lockPathRestoreHelp,
                icon: IlchonIconKind.refresh,
                onTap: model.chooseRestore,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class _PathCard extends StatelessWidget {
  const _PathCard({required this.title, required this.help, required this.icon, required this.onTap});

  final String title;
  final String help;
  final IlchonIconKind icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return CoconutShrinkAnimationButton(
      defaultColor: colors.homeSurface,
      borderRadius: IlchonRadius.card,
      semanticLabel: '$title. $help',
      onPressed: onTap,
      child: Padding(
        padding: const EdgeInsets.all(IlchonSpace.space20),
        child: Row(
          children: [
            _SetupIconBadge(icon: icon),
            const SizedBox(width: IlchonSpace.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.text.heading4.copyWith(color: colors.text)),
                  const SizedBox(height: IlchonSpace.space4),
                  IlchonText(help, style: theme.text.body2.copyWith(color: colors.textDim)),
                ],
              ),
            ),
            const SizedBox(width: IlchonSpace.space8),
            IlchonIcon(IlchonIconKind.chevronRight, color: colors.textFaint),
          ],
        ),
      ),
    );
  }
}

final class _SetupIconBadge extends StatelessWidget {
  const _SetupIconBadge({required this.icon});

  final IlchonIconKind icon;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(IlchonRadius.md)),
      child: Padding(
        padding: const EdgeInsets.all(IlchonSpace.space12),
        child: IlchonIcon(icon, color: colors.onPrimary),
      ),
    );
  }
}

/// Shows the new 12 words once and asks for the tick that they are written down.
final class SetupWordsScreen extends StatelessWidget {
  const SetupWordsScreen({super.key, required this.dispatch, this.copy = _toClipboard});

  final NavDispatch dispatch;
  final CopyText copy;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => SetupWordsViewModel(flow: context.read<SetupFlow>(), dispatch: dispatch, copy: copy),
    child: const _WordsView(),
  );
}

final class _WordsView extends StatelessWidget {
  const _WordsView();

  Future<void> _copy(BuildContext context, SetupWordsViewModel model) async {
    final l10n = IlchonLocalizations.of(context)!;
    await model.copy();
    final outcome = model.takeCopyOutcome();
    if (!context.mounted || outcome == null) return;
    showIlchonToast(
      context,
      outcome == CopyOutcome.copied ? l10n.lockWordsCopied : l10n.lockWordsCopyFailed,
      level: outcome == CopyOutcome.copied ? CoconutToastLevel.success : CoconutToastLevel.error,
      showIcon: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<SetupWordsViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return SetupFrame(
      title: l10n.lockWordsTitle,
      onBack: model.back,
      backLabel: l10n.lockBack,
      backgroundColor: colors.homeBg,
      children: [
        IlchonText(l10n.lockWordsBody, style: theme.text.body1.copyWith(color: colors.textDim)),
        const SizedBox(height: IlchonSpace.space20),
        CoconutSlideUpAnimation(child: _WordGrid(words: model.words)),
        const SizedBox(height: IlchonSpace.space20),
        CoconutToolTip(
          tooltipType: CoconutTooltipType.fixed,
          tooltipState: CoconutTooltipState.error,
          borderRadius: IlchonRadius.md,
          icon: IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.dangerText),
          richText: RichText(
            text: TextSpan(
              text: l10n.lockWordsPhishing,
              style: theme.text.body2.copyWith(color: colors.dangerText),
            ),
          ),
        ),
        const SizedBox(height: IlchonSpace.space16),
        SetupCheckRow(label: l10n.lockWordsSaved, checked: model.acknowledged, onChanged: model.setAcknowledged),
        if (model.checkRequired)
          Padding(
            padding: const EdgeInsets.only(top: IlchonSpace.space4),
            child: Semantics(
              liveRegion: true,
              child: Text(l10n.lockWordsCheckRequired, style: theme.text.body3.copyWith(color: colors.dangerText)),
            ),
          ),
        const SizedBox(height: IlchonSpace.space8),
        CoconutCopyTextContainer(
          text: l10n.lockWordsCopy,
          copyText: model.words.join(' '),
          textAlign: TextAlign.center,
          backgroundColor: colors.homeSurface,
          borderRadius: IlchonRadius.md,
          padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
          textStyle: theme.text.body2.copyWith(color: colors.text, fontWeight: theme.typography.weightBold),
          semanticLabel: l10n.lockWordsCopy,
          onCopy: (_) => _copy(context, model),
        ),
      ],
      footer: [IlchonButton(label: l10n.lockNext, onPressed: model.acknowledged ? model.next : null)],
    );
  }
}

final class _WordGrid extends StatelessWidget {
  const _WordGrid({required this.words});

  final List<String> words;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final half = (words.length + 1) ~/ 2;
    Widget column(int from, int to) => Expanded(
      child: Column(
        children: [
          for (var i = from; i < to; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: IlchonSpace.space4),
              child: Row(
                children: [
                  SizedBox(
                    width: IlchonSpace.space32,
                    child: Text('${i + 1}', style: theme.text.body2Numeric.copyWith(color: theme.colors.textFaint)),
                  ),
                  Expanded(
                    child: Text(
                      words[i],
                      style: theme.text.body1.copyWith(
                        color: theme.colors.text,
                        fontWeight: theme.typography.weightBold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return IlchonCard(
      color: theme.colors.homeSurface,
      borderRadius: IlchonRadius.card,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [column(0, half), column(half, words.length)]),
    );
  }
}

/// Takes the 12 words of an earlier key.
final class SetupRestoreScreen extends StatefulWidget {
  const SetupRestoreScreen({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  State<SetupRestoreScreen> createState() => _SetupRestoreScreenState();
}

final class _SetupRestoreScreenState extends State<SetupRestoreScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => SetupRestoreViewModel(flow: context.read<SetupFlow>(), dispatch: widget.dispatch),
    child: _RestoreView(controller: _controller),
  );
}

final class _RestoreView extends StatelessWidget {
  const _RestoreView({required this.controller});

  final TextEditingController controller;

  String? _error(IlchonLocalizations l10n, SetupRestoreViewModel model) => switch (model.problem) {
    null => null,
    UnknownWords(:final places) =>
      places.length == 1
          ? l10n.lockRestoreNotInList(places.join(', '))
          : l10n.lockRestoreNotInListMany(places.join(', ')),
    WrongCount(:final count) => l10n.lockRestoreCount(count),
    BadChecksum() => l10n.lockErrMnemonic,
  };

  void _submit(SetupRestoreViewModel model) {
    if (model.submit(controller.text)) controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<SetupRestoreViewModel>();
    final theme = IlchonTheme.of(context);
    final backup = model.backup;
    final transfer = Provider.of<BackupFileTransfer?>(context, listen: false);
    List<Widget> fileButtons() => [
      if (transfer case final fileTransfer? when model.supportsBackupFile) ...[
        const SizedBox(height: IlchonSpace.space8),
        IlchonButton(
          label: l10n.setupRestoreFromFile,
          variant: IlchonButtonVariant.secondary,
          onPressed: () => _restoreFromFile(context, model, fileTransfer),
        ),
      ],
    ];
    return SetupFrame(
      title: l10n.lockRestoreTitle,
      onBack: () {
        controller.clear();
        model.back();
      },
      backLabel: l10n.lockBack,
      backgroundColor: theme.colors.homeBg,
      children: backup == null
          ? [
              Text(l10n.lockRestoreHelp, style: theme.text.body1.copyWith(color: theme.colors.textDim)),
              const SizedBox(height: IlchonSpace.space16),
              CoconutFadeInAnimation(
                child: IlchonCard(
                  color: theme.colors.homeSurface,
                  child: IlchonTextField(
                    label: l10n.lockRestoreField,
                    kind: IlchonTextFieldKind.words,
                    controller: controller,
                    minLines: 3,
                    maxLines: 5,
                    errorText: _error(l10n, model),
                    onChanged: model.edited,
                  ),
                ),
              ),
            ]
          : [_BackupResult(state: backup)],
      footer: switch (backup) {
        null => [IlchonButton(label: l10n.lockNext, onPressed: () => _submit(model))],
        BackupSearching() => const [],
        BackupSearched(outcome: BackupOutcome.newer || BackupOutcome.damaged) => [
          IlchonButton(label: l10n.setupRestoreRetry, onPressed: model.searchBackup),
          ...fileButtons(),
        ],
        BackupSearched(outcome: BackupOutcome.unreachable) => [
          IlchonButton(label: l10n.setupRestoreRetry, onPressed: model.searchBackup),
          const SizedBox(height: IlchonSpace.space8),
          IlchonButton(
            label: l10n.setupRestoreContinueUnchecked,
            variant: IlchonButtonVariant.secondary,
            onPressed: model.continueToLock,
          ),
          ...fileButtons(),
        ],
        BackupSearched(outcome: BackupOutcome.nothing) => [
          IlchonButton(label: l10n.setupRestoreContinue, onPressed: model.continueToLock),
          ...fileButtons(),
        ],
        BackupSearched() => [IlchonButton(label: l10n.setupRestoreContinue, onPressed: model.continueToLock)],
      },
    );
  }

  Future<void> _restoreFromFile(BuildContext context, SetupRestoreViewModel model, BackupFileTransfer transfer) async {
    final fileText = await transfer.pickTextFile();
    if (fileText == null || !context.mounted) return;
    await model.searchBackupFile(fileText);
  }
}

final class _BackupResult extends StatelessWidget {
  const _BackupResult({required this.state});

  final BackupSearchState state;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final (title, body, danger) = switch (state) {
      BackupSearching() => (l10n.setupRestoreSearching, l10n.setupRestoreSearchingBody, false),
      BackupSearched(outcome: BackupOutcome.found) => (l10n.setupRestoreFoundTitle, l10n.setupRestoreFoundBody, false),
      BackupSearched(outcome: BackupOutcome.nothing) => (
        l10n.setupRestoreNothingTitle,
        l10n.setupRestoreNothingBody,
        false,
      ),
      BackupSearched(outcome: BackupOutcome.unreachable) => (
        l10n.setupRestoreNetworkTitle,
        l10n.setupRestoreNetworkBody,
        true,
      ),
      BackupSearched(outcome: BackupOutcome.newer) => (l10n.setupRestoreNewerTitle, l10n.setupRestoreNewerBody, true),
      BackupSearched(outcome: BackupOutcome.damaged) => (
        l10n.setupRestoreDamagedTitle,
        l10n.setupRestoreDamagedBody,
        true,
      ),
    };
    return CoconutSlideUpAnimation(
      child: IlchonCard(
        color: theme.colors.homeSurface,
        borderRadius: IlchonRadius.card,
        padding: const EdgeInsets.all(IlchonSpace.space20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state is BackupSearching) ...[
              const Center(child: IlchonSpinner(size: IlchonSpace.space32)),
              const SizedBox(height: IlchonSpace.space16),
            ],
            Semantics(
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: theme.text.heading3.copyWith(color: danger ? theme.colors.dangerText : theme.colors.text),
              ),
            ),
            const SizedBox(height: IlchonSpace.space8),
            IlchonText(
              body,
              textAlign: TextAlign.center,
              style: theme.text.body1.copyWith(color: theme.colors.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chooses the PIN that locks the new key on this device.
final class SetupLockScreen extends StatelessWidget {
  const SetupLockScreen({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => SetupLockViewModel(flow: context.read<SetupFlow>(), dispatch: dispatch),
    child: const _LockView(),
  );
}

final class _LockView extends StatefulWidget {
  const _LockView();

  @override
  State<_LockView> createState() => _LockViewState();
}

final class _LockViewState extends State<_LockView> {
  static const _pinLength = 6;
  int _step = 1;
  String _firstPin = '';
  String _pin = '';
  SetupLockProblem? _lastReportedProblem;
  bool _confirmingLeave = false;
  bool _submitting = false;
  int _errorEpoch = 0;

  @override
  void dispose() {
    _firstPin = '';
    _pin = '';
    super.dispose();
  }

  String? _error(IlchonLocalizations l10n) => switch (_lastReportedProblem) {
    null => null,
    SetupLockProblem.mismatch => l10n.lockErrPinMismatch,
    SetupLockProblem.weakPin => l10n.lockErrWeakPin,
    SetupLockProblem.vaultExists => l10n.lockErrIdentityExists,
    SetupLockProblem.generic => l10n.lockErrGeneric,
  };

  /// On the first step going back drops the words, so the person confirms first; on the second step
  /// it only restarts the PIN.
  void _handleBack(SetupLockViewModel model) {
    if (model.busy || _submitting) return;
    if (_step == 1) {
      setState(() => _confirmingLeave = true);
      return;
    }
    setState(() {
      _step = 1;
      _firstPin = '';
      _pin = '';
    });
  }

  void _leave(SetupLockViewModel model) {
    setState(() {
      _confirmingLeave = false;
      _pin = '';
    });
    model.back();
  }

  Future<void> _enterDigit(String digit, SetupLockViewModel model) async {
    if (model.busy || _submitting || _confirmingLeave || _pin.length >= _pinLength) return;
    final entered = _pin + digit;
    if (entered.length < _pinLength) {
      setState(() => _pin = entered);
      return;
    }
    if (_step == 1) {
      if (pinProblem(entered) != null) {
        setState(() {
          _pin = '';
          _lastReportedProblem = SetupLockProblem.weakPin;
          _errorEpoch++;
        });
        return;
      }
      setState(() {
        _firstPin = entered;
        _pin = '';
        _step = 2;
        _lastReportedProblem = null;
      });
      return;
    }

    final first = _firstPin;
    setState(() {
      _firstPin = '';
      _pin = '';
      _submitting = true;
    });
    var saved = false;
    try {
      saved = await model.submit(first, entered);
    } finally {
      // Keep confirmation visible until navigation removes this screen.
      if (mounted && !saved) {
        setState(() {
          _submitting = false;
          _step = 1;
          _pin = '';
          _firstPin = '';
          _lastReportedProblem = model.problem ?? SetupLockProblem.generic;
          _errorEpoch++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<SetupLockViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return Stack(
      children: [
        ColoredBox(
          color: colors.bg,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: IlchonSize.appbar,
                      child: IlchonAppBar(
                        title: l10n.lockChoosePin,
                        backLabel: l10n.lockBack,
                        onBack: model.busy || _submitting ? null : () => _handleBack(model),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page, vertical: IlchonSpace.space8),
                        child: IlchonPinPad(
                          title: _step == 1 ? l10n.pinSetupStep1Title : l10n.pinSetupStep2Title,
                          subtitle: _step == 1 && _lastReportedProblem == null ? l10n.lockLockScope : null,
                          pin: _pin,
                          length: _pinLength,
                          filledCount: _submitting ? _pinLength : null,
                          busy: model.busy || _submitting,
                          busyLabel: _submitting ? l10n.pinSetupSaving : null,
                          errorEpoch: _errorEpoch,
                          errorText: _step == 1 ? _error(l10n) : null,
                          headerExtra: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.surfaceMuted,
                              borderRadius: BorderRadius.circular(IlchonRadius.pill),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: IlchonSpace.space12,
                                vertical: IlchonSpace.space4,
                              ),
                              child: Text(
                                l10n.pinStepProgress(_step),
                                style: theme.text.body3Numeric.copyWith(color: colors.textDim),
                              ),
                            ),
                          ),
                          deleteLabel: l10n.pinKeypadDelete,
                          clearLabel: l10n.pinKeypadClear,
                          onDigit: (digit) => _enterDigit(digit, model),
                          onClear: () {
                            if (_pin.isNotEmpty) setState(() => _pin = '');
                          },
                          onDelete: () {
                            if (_pin.isNotEmpty) setState(() => _pin = _pin.substring(0, _pin.length - 1));
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_confirmingLeave)
          _LeaveConfirm(
            title: l10n.setupLeaveDiscardTitle,
            message: model.restoring ? l10n.setupLeaveDiscardRestoreBody : l10n.setupLeaveDiscardWordsBody,
            cancelLabel: l10n.uiCancel,
            confirmLabel: l10n.uiBack,
            onCancel: () => setState(() => _confirmingLeave = false),
            onConfirm: () => _leave(model),
          ),
      ],
    );
  }
}

/// A confirm card over the lock screen. The router allows only page routes, so this is drawn in place
/// instead of pushed as a dialog route.
final class _LeaveConfirm extends StatelessWidget {
  const _LeaveConfirm({
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
  });

  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              button: true,
              label: cancelLabel,
              child: GestureDetector(
                onTap: onCancel,
                child: ColoredBox(color: colors.backdrop),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(IlchonSpace.page),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: IlchonSize.dialog),
                child: CoconutScaleInAnimation(
                  child: Semantics(
                    scopesRoute: true,
                    namesRoute: true,
                    explicitChildNodes: true,
                    label: title,
                    child: CoconutPopup(
                      backgroundColor: colors.sheet,
                      title: title,
                      description: message,
                      leftButtonText: cancelLabel,
                      rightButtonText: confirmLabel,
                      rightButtonColor: colors.dangerText,
                      onTapLeft: onCancel,
                      onTapRight: onConfirm,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
