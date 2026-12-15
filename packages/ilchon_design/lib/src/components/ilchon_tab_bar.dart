library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_icon.dart';

/// One tab destination shown in [IlchonTabBar].
final class IlchonTabItem {
  /// Creates a tab destination with [label], [icon], and optional unread indicators.
  const IlchonTabItem({required this.label, required this.icon, this.badgeCount = 0, this.badgeDot = false});

  /// Visible tab label.
  final String label;

  /// Leading icon shown above [label].
  final IlchonIconKind icon;

  /// Number of unread items to show in a small pill badge; zero hides the count.
  final int badgeCount;

  /// Whether to show an unread dot when [badgeCount] is zero.
  final bool badgeDot;
}

/// The bottom navigation bar under the root tabs.
final class IlchonTabBar extends StatelessWidget {
  /// Creates a bottom navigation bar with [items], highlighting [selectedIndex].
  const IlchonTabBar({super.key, required this.items, required this.selectedIndex, required this.onSelected});

  /// Destinations in left-to-right display order.
  final List<IlchonTabItem> items;

  /// Index of the active destination in [items].
  final int selectedIndex;

  /// Called with the index of a tapped destination.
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: IlchonSize.bottomNav),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                _TabButton(item: items[i], selected: i == selectedIndex, onTap: () => onSelected(i)),
            ],
          ),
        ),
      ),
    );
  }
}

final class _TabButton extends StatelessWidget {
  const _TabButton({required this.item, required this.selected, required this.onTap});

  final IlchonTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final hasUnread = item.badgeCount > 0 || item.badgeDot;
    final semanticLabel = item.badgeCount > 0
        ? '${item.label} ${item.badgeCount}'
        : hasUnread
        ? '${item.label} •'
        : item.label;
    final badgeText = item.badgeCount > 99 ? '99+' : '${item.badgeCount}';
    return Expanded(
      child: Semantics(
        button: true,
        inMutuallyExclusiveGroup: true,
        label: semanticLabel,
        selected: selected,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll(colors.pressedOverlay),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: IlchonSpace.space6, horizontal: IlchonSpace.space4),
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: selected ? colors.primary : null,
                          borderRadius: BorderRadius.circular(IlchonRadius.pill),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: IlchonSpace.space16,
                            vertical: IlchonSpace.space4,
                          ),
                          child: IlchonIcon(
                            item.icon,
                            size: IlchonSpace.space20,
                            color: selected ? colors.onPrimary : colors.textFaint,
                          ),
                        ),
                      ),
                      if (item.badgeCount > 0)
                        Positioned(
                          right: IlchonSpace.space4,
                          top: -IlchonSpace.space2,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.danger,
                              borderRadius: BorderRadius.circular(IlchonRadius.pill),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space4),
                              child: Text(badgeText, style: theme.text.caption.copyWith(color: colors.onDanger)),
                            ),
                          ),
                        )
                      else if (item.badgeDot)
                        Positioned(
                          right: IlchonSpace.space6,
                          top: IlchonSpace.space2,
                          child: SizedBox.square(
                            dimension: IlchonSize.statusDot,
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: colors.danger, shape: BoxShape.circle),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: IlchonSpace.space2),
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.text.caption.copyWith(
                      color: selected ? colors.text : colors.textFaint,
                      fontWeight: selected ? theme.typography.weightBold : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
