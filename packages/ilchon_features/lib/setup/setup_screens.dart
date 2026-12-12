library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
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
    final l10n = AppLocalizations.of(context)!;
    final model = context.read<StartViewModel>();
    final theme = IlchonTheme.of(context);
    return SetupFrame(
      children: [
        const SizedBox(height: IlchonSpace.space32),
        Semantics(
          header: true,
          child: Text(l10n.lockAppName, style: theme.text.heading2.copyWith(color: theme.colors.text)),
        ),
        const SizedBox(height: IlchonSpace.space12),
        Text(l10n.lockSetupIntro, style: theme.text.body1.copyWith(color: theme.colors.textDim)),
        const SizedBox(height: IlchonSpace.space32),
        _PathCard(title: l10n.lockPathNew, help: l10n.lockPathNewHelp, onTap: model.chooseNew),
        const SizedBox(height: IlchonSpace.space12),
        _PathCard(title: l10n.lockPathRestore, help: l10n.lockPathRestoreHelp, onTap: model.chooseRestore),
      ],
    );
  }
}

final class _PathCard extends StatelessWidget {
  const _PathCard({required this.title, required this.help, required this.onTap});

  final String title;
  final String help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return IlchonCard(
      onTap: onTap,
      semanticLabel: '$title. $help',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.text.heading4.copyWith(color: theme.colors.text)),
          const SizedBox(height: IlchonSpace.space4),
          Text(help, style: theme.text.body2.copyWith(color: theme.colors.textDim)),
        ],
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
    final l10n = AppLocalizations.of(context)!;
    await model.copy();
    final outcome = model.takeCopyOutcome();
    if (!context.mounted || outcome == null) return;
    showIlchonToast(context, outcome == CopyOutcome.copied ? l10n.lockWordsCopied : l10n.lockWordsCopyFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<SetupWordsViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return SetupFrame(
      title: l10n.lockWordsTitle,
      onBack: model.back,
      backLabel: l10n.lockBack,
      children: [
        Text(l10n.lockWordsBody, style: theme.text.body1.copyWith(color: colors.textDim)),
        const SizedBox(height: IlchonSpace.space20),
        _WordGrid(words: model.words),
        const SizedBox(height: IlchonSpace.space12),
        IlchonButton(
          label: l10n.lockWordsCopy,
          variant: IlchonButtonVariant.secondary,
          onPressed: () => _copy(context, model),
        ),
        const SizedBox(height: IlchonSpace.space20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.dangerText),
            const SizedBox(width: IlchonSpace.space8),
            Expanded(
              child: Text(l10n.lockWordsPhishing, style: theme.text.body2.copyWith(color: colors.dangerText)),
            ),
          ],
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
      ],
      footer: [IlchonButton(label: l10n.lockNext, onPressed: model.next)],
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
                    child: Text(words[i], style: theme.text.body1.copyWith(color: theme.colors.text)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return IlchonCard(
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

  String? _error(AppLocalizations l10n, SetupRestoreViewModel model) => switch (model.problem) {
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
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<SetupRestoreViewModel>();
    final theme = IlchonTheme.of(context);
    final backup = model.backup;
    return SetupFrame(
      title: l10n.lockRestoreTitle,
      onBack: () {
        controller.clear();
        model.back();
      },
      backLabel: l10n.lockBack,
      children: backup == null
          ? [
              Text(l10n.lockRestoreHelp, style: theme.text.body1.copyWith(color: theme.colors.textDim)),
              const SizedBox(height: IlchonSpace.space16),
              IlchonTextField(
                label: l10n.lockRestoreField,
                kind: IlchonTextFieldKind.words,
                controller: controller,
                minLines: 3,
                maxLines: 5,
                errorText: _error(l10n, model),
                onChanged: model.edited,
              ),
            ]
          : [_BackupResult(state: backup)],
      footer: switch (backup) {
        null => [IlchonButton(label: l10n.lockNext, onPressed: () => _submit(model))],
        BackupSearching() => const [],
        BackupSearched(outcome: BackupOutcome.newer || BackupOutcome.damaged) => [
          IlchonButton(label: l10n.setupRestoreRetry, onPressed: model.searchBackup),
        ],
        BackupSearched(outcome: BackupOutcome.unreachable) => [
          IlchonButton(label: l10n.setupRestoreRetry, onPressed: model.searchBackup),
          const SizedBox(height: IlchonSpace.space8),
          IlchonButton(
            label: l10n.setupRestoreContinueUnchecked,
            variant: IlchonButtonVariant.secondary,
            onPressed: model.continueToLock,
          ),
        ],
        BackupSearched() => [IlchonButton(label: l10n.setupRestoreContinue, onPressed: model.continueToLock)],
      },
    );
  }
}

final class _BackupResult extends StatelessWidget {
  const _BackupResult({required this.state});

  final BackupSearchState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: IlchonSpace.space32),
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
        Text(
          body,
          textAlign: TextAlign.center,
          style: theme.text.body1.copyWith(color: theme.colors.textDim),
        ),
      ],
    );
  }
}

/// Chooses the PIN that locks the new key on this device.
final class SetupLockScreen extends StatefulWidget {
  const SetupLockScreen({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  State<SetupLockScreen> createState() => _SetupLockScreenState();
}

final class _SetupLockScreenState extends State<SetupLockScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => SetupLockViewModel(flow: context.read<SetupFlow>(), dispatch: widget.dispatch),
    child: _LockView(pin: _pin, confirm: _confirm),
  );
}

final class _LockView extends StatelessWidget {
  const _LockView({required this.pin, required this.confirm});

  final TextEditingController pin;
  final TextEditingController confirm;

  String? _error(AppLocalizations l10n, SetupLockViewModel model) => switch (model.problem) {
    null => null,
    SetupLockProblem.mismatch => l10n.lockErrPinMismatch,
    SetupLockProblem.weakPin => l10n.lockErrWeakPin,
    SetupLockProblem.vaultExists => l10n.lockErrIdentityExists,
    SetupLockProblem.generic => l10n.lockErrGeneric,
  };

  /// The PIN leaves the fields whatever the result, so a wrong try never leaves digits on screen.
  Future<void> _submit(SetupLockViewModel model) async {
    final first = pin.text;
    final second = confirm.text;
    pin.clear();
    confirm.clear();
    await model.submit(first, second);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<SetupLockViewModel>();
    final theme = IlchonTheme.of(context);
    return SetupFrame(
      title: l10n.lockChoosePin,
      onBack: model.busy
          ? null
          : () {
              pin.clear();
              confirm.clear();
              model.back();
            },
      backLabel: l10n.lockBack,
      children: [
        Text(l10n.lockLockScope, style: theme.text.body1.copyWith(color: theme.colors.textDim)),
        const SizedBox(height: IlchonSpace.space16),
        IlchonTextField(
          label: l10n.lockPin,
          kind: IlchonTextFieldKind.pin,
          controller: pin,
          maxLength: 6,
          enabled: !model.busy,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: IlchonSpace.space12),
        IlchonTextField(
          label: l10n.lockPinConfirm,
          kind: IlchonTextFieldKind.pin,
          controller: confirm,
          maxLength: 6,
          enabled: !model.busy,
          errorText: _error(l10n, model),
          onSubmitted: (_) => _submit(model),
        ),
      ],
      footer: [IlchonButton(label: l10n.lockLockAction, loading: model.busy, onPressed: () => _submit(model))],
    );
  }
}
