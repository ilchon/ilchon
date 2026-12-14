library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../setup/setup_view_models.dart' show CopyText, NavDispatch;
import 'settings_view_models.dart';
import 'view_stream_builder.dart';

/// Shows my 12 words after the PIN, with a warning. Leaving the sheet closes the words view.
final class WordsSheet extends StatefulWidget {
  const WordsSheet({super.key, required this.dispatch, this.copy = copyToClipboard});

  final NavDispatch dispatch;
  final CopyText copy;

  @override
  State<WordsSheet> createState() => _WordsSheetState();
}

final class _WordsSheetState extends State<WordsSheet> {
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => WordsViewModel(core: context.read<IlchonCore>(), dispatch: widget.dispatch),
    child: _WordsView(copy: widget.copy),
  );
}

final class _WordsView extends StatefulWidget {
  const _WordsView({required this.copy});

  final CopyText copy;

  @override
  State<_WordsView> createState() => _WordsViewState();
}

final class _WordsViewState extends State<_WordsView> {
  static const _pinLength = 6;
  String _pin = '';
  int _errorEpoch = 0;

  @override
  void dispose() {
    _pin = '';
    super.dispose();
  }

  String? _error(IlchonLocalizations l10n, WordsViewModel model) => switch (model.problem) {
    null => null,
    WordsProblem.wrongPin => l10n.lockErrWrongPin,
    WordsProblem.pinWait => l10n.settingsWordsPinWait,
    WordsProblem.generic => l10n.lockErrGeneric,
  };

  /// The PIN leaves the keypad as soon as it is sent, so a wrong try never leaves digits on screen.
  Future<void> _onDigit(WordsViewModel model, String digit) async {
    if (_pin.length >= _pinLength) return;
    final entered = _pin + digit;
    if (entered.length < _pinLength) {
      setState(() => _pin = entered);
      return;
    }
    setState(() => _pin = '');
    await model.submit(entered);
    if (mounted && model.problem != null) {
      setState(() => _errorEpoch++);
    }
  }

  Future<void> _copyWords(BuildContext context, List<String> words) async {
    final l10n = IlchonLocalizations.of(context)!;
    final copied = await widget.copy(words.join(' '));
    if (!context.mounted) return;
    showIlchonToast(
      context,
      copied ? l10n.lockWordsCopied : l10n.lockWordsCopyFailed,
      level: copied ? CoconutToastLevel.success : CoconutToastLevel.error,
      showIcon: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<WordsViewModel>();
    final theme = IlchonTheme.of(context);
    final core = context.read<IlchonCore>();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(IlchonSpace.space24),
      child: ViewStreamBuilder<List<String>?>(
        stream: core.secretWords,
        builder: (context, words) => words == null
            ? IlchonPinPad(
                title: l10n.settingsWordsSheetTitle,
                subtitle: l10n.lockUnlockPinBody,
                pin: _pin,
                length: _pinLength,
                busy: model.busy,
                errorEpoch: _errorEpoch,
                errorText: _error(l10n, model),
                deleteLabel: l10n.pinKeypadDelete,
                clearLabel: l10n.pinKeypadClear,
                onDigit: (digit) => _onDigit(model, digit),
                onDelete: () => setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)),
                onClear: () => setState(() => _pin = ''),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.settingsWordsSheetTitle,
                      style: theme.text.heading4.copyWith(color: theme.colors.text),
                    ),
                  ),
                  const SizedBox(height: IlchonSpace.space12),
                  ..._wordsPart(context, l10n, model, words),
                ],
              ),
      ),
    );
  }

  List<Widget> _wordsPart(BuildContext context, IlchonLocalizations l10n, WordsViewModel model, List<String> words) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return [
      CoconutToolTip(
        tooltipType: CoconutTooltipType.fixed,
        tooltipState: CoconutTooltipState.error,
        borderRadius: IlchonRadius.md,
        icon: IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.dangerText),
        richText: RichText(
          text: TextSpan(
            text: l10n.settingsWordsSheetWarn,
            style: theme.text.body2.copyWith(color: colors.dangerText),
          ),
        ),
      ),
      const SizedBox(height: IlchonSpace.space16),
      CoconutSlideUpAnimation(child: _WordGrid(words: words)),
      const SizedBox(height: IlchonSpace.space12),
      CoconutCopyTextContainer(
        text: l10n.lockWordsCopy,
        copyText: words.join(' '),
        textAlign: TextAlign.center,
        backgroundColor: colors.homeSurface,
        borderRadius: IlchonRadius.md,
        padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
        textStyle: theme.text.body2.copyWith(color: colors.text, fontWeight: theme.typography.weightBold),
        semanticLabel: l10n.lockWordsCopy,
        onCopy: (_) => _copyWords(context, words),
      ),
      const SizedBox(height: IlchonSpace.space24),
      IlchonButton(label: l10n.settingsClose, onPressed: model.close),
    ];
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
