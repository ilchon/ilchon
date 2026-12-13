library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// The bar under the root content: one text tab per label, the tab at [selectedIndex] marked.
final class IlchonTabBar extends StatelessWidget {
  const IlchonTabBar({super.key, required this.labels, required this.selectedIndex, required this.onSelected});

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.bg,
        border: Border(
          top: BorderSide(color: colors.border, width: IlchonStroke.regular),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: IlchonSize.bottomNav,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    label: labels[i],
                    selected: i == selectedIndex,
                    child: InkWell(
                      onTap: () => onSelected(i),
                      splashFactory: NoSplash.splashFactory,
                      overlayColor: WidgetStatePropertyAll(colors.pressedOverlay),
                      child: Center(
                        child: ExcludeSemantics(
                          child: Text(
                            labels[i],
                            style: theme.text.body1.copyWith(
                              color: i == selectedIndex ? colors.text : colors.textFaint,
                              fontWeight: i == selectedIndex ? theme.typography.weightBold : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
