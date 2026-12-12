library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/app_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'settings_view_models.dart';
import 'view_stream_builder.dart';

/// Shows my 12 words after the PIN, with a warning. Leaving the sheet closes the words view.
final class WordsSheet extends StatefulWidget {
  const WordsSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  State<WordsSheet> createState() => _WordsSheetState();
}

final class _WordsSheetState extends State<WordsSheet> {
  final _pin = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => WordsViewModel(core: context.read<IlchonCore>(), dispatch: widget.dispatch),
    child: _WordsView(pin: _pin),
  );
}

final class _WordsView extends StatelessWidget {
  const _WordsView({required this.pin});

  final TextEditingController pin;

  String? _error(AppLocalizations l10n, WordsViewModel model) => switch (model.problem) {
    null => null,
    WordsProblem.wrongPin => l10n.lockErrWrongPin,
    WordsProblem.pinWait => l10n.settingsWordsPinWait,
    WordsProblem.generic => l10n.lockErrGeneric,
  };

  /// The PIN leaves the field as soon as it is sent, so a wrong try never leaves digits on screen.
  Future<void> _submit(WordsViewModel model) async {
    final value = pin.text;
    pin.clear();
    await model.submit(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<WordsViewModel>();
    final theme = IlchonTheme.of(context);
    final core = context.read<IlchonCore>();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(IlchonSpace.space24),
      child: ViewStreamBuilder<List<String>?>(
        stream: core.secretWords,
        builder: (context, words) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.settingsWordsSheetTitle, style: theme.text.heading4.copyWith(color: theme.colors.text)),
            ),
            const SizedBox(height: IlchonSpace.space12),
            if (words == null) ..._pinPart(context, l10n, model, theme) else ..._wordsPart(context, l10n, model, words),
          ],
        ),
      ),
    );
  }

  List<Widget> _pinPart(BuildContext context, AppLocalizations l10n, WordsViewModel model, IlchonTheme theme) => [
    Text(l10n.lockUnlockPinBody, style: theme.text.body2.copyWith(color: theme.colors.textDim)),
    const SizedBox(height: IlchonSpace.space16),
    Semantics(
      liveRegion: true,
      child: IlchonTextField(
        label: l10n.lockPin,
        kind: IlchonTextFieldKind.pin,
        controller: pin,
        maxLength: 6,
        autofocus: true,
        enabled: !model.busy,
        errorText: _error(l10n, model),
        onSubmitted: (_) => _submit(model),
      ),
    ),
    const SizedBox(height: IlchonSpace.space24),
    IlchonButton(
      label: l10n.settingsSecretWords,
      loading: model.busy,
      onPressed: model.busy ? null : () => _submit(model),
    ),
  ];

  List<Widget> _wordsPart(BuildContext context, AppLocalizations l10n, WordsViewModel model, List<String> words) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.dangerText),
          const SizedBox(width: IlchonSpace.space8),
          Expanded(
            child: Text(l10n.settingsWordsSheetWarn, style: theme.text.body2.copyWith(color: colors.dangerText)),
          ),
        ],
      ),
      const SizedBox(height: IlchonSpace.space16),
      _WordGrid(words: words),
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
