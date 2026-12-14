library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

/// The page shape the first-run screens share: an optional top bar, a scrolling body and a footer
/// that stays at the bottom, centered and at most the app width. The host supplies the Material
/// ancestor (a scaffold) that the design components need.
final class SetupFrame extends StatelessWidget {
  const SetupFrame({
    super.key,
    this.title = '',
    this.onBack,
    this.backLabel,
    this.backgroundColor,
    required this.children,
    this.footer = const [],
  });

  final String title;
  final VoidCallback? onBack;
  final String? backLabel;
  final Color? backgroundColor;
  final List<Widget> children;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final background = backgroundColor ?? colors.bg;
    final hasBar = onBack != null || title.isNotEmpty;
    return ColoredBox(
      color: background,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasBar)
                  SizedBox(
                    height: IlchonSize.appbar,
                    child: IlchonAppBar(
                      title: title,
                      onBack: onBack,
                      backLabel: backLabel,
                      backgroundColor: background,
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(IlchonSpace.page),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                  ),
                ),
                if (footer.isNotEmpty)
                  IlchonFixedBottomBar(
                    backgroundColor: background,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: footer,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A check box with its text, as one control for the screen reader.
final class SetupCheckRow extends StatelessWidget {
  const SetupCheckRow({super.key, required this.label, required this.checked, required this.onChanged});

  final String label;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    return Semantics(
      container: true,
      checked: checked,
      label: label,
      onTap: () => onChanged(!checked),
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(!checked),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: IlchonSize.touch),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : IlchonMotion.durationPress,
                  decoration: BoxDecoration(
                    color: checked ? colors.primary : colors.bg,
                    borderRadius: BorderRadius.circular(IlchonRadius.sm),
                    border: Border.all(
                      color: checked ? colors.primary : colors.borderStrong,
                      width: IlchonStroke.regular,
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: IlchonSpace.space24,
                    child: checked
                        ? IlchonIcon(IlchonIconKind.check, size: IlchonSpace.space16, color: colors.onPrimary)
                        : null,
                  ),
                ),
                const SizedBox(width: IlchonSpace.space12),
                Expanded(
                  child: Text(label, style: theme.text.body1.copyWith(color: colors.text)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
