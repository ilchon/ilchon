library;

import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../pages/ilchon_close_button.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_icon.dart';

/// Top bar. An empty [title] adds no header semantics; [onBack] requires [backLabel] as its accessible name.
final class IlchonAppBar extends StatelessWidget implements PreferredSizeWidget {
  const IlchonAppBar({
    super.key,
    this.title = '',
    this.onBack,
    this.backLabel,
    this.actions = const [],
    this.subLabel,
    this.centerTitle = true,
    this.backgroundColor,
    this.leading,
    this.onBackAsClose = false,
    this.hasBackdropFilter = false,
    this.isBottom = false,
    this.customTitle,
  }) : assert(onBack == null || backLabel != null, 'A back button needs an accessible name');

  final String title;
  final VoidCallback? onBack;
  final String? backLabel;
  final List<Widget> actions;
  final String? subLabel;
  final bool centerTitle;
  final Color? backgroundColor;
  final Widget? leading;
  final bool onBackAsClose;
  final bool hasBackdropFilter;
  final bool isBottom;
  final Widget? customTitle;

  double get _barHeight => isBottom ? IlchonSize.touch + IlchonSpace.space2 : IlchonSize.appbar;

  @override
  Size get preferredSize => Size.fromHeight(_barHeight);

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final background = backgroundColor ?? colors.bg;
    final header = title.isEmpty
        ? null
        : Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.text.heading4.copyWith(color: colors.text),
            ),
          );
    final subtitle = subLabel;
    final resolvedTitle =
        customTitle ??
        (subtitle == null || subtitle.isEmpty
            ? header
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: centerTitle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                children: [
                  ?header,
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.text.body3.copyWith(color: colors.textDim),
                  ),
                ],
              ));
    final showClose = onBackAsClose || isBottom;
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: _barHeight,
      backgroundColor: hasBackdropFilter ? background.withValues(alpha: 0.85) : background,
      surfaceTintColor: hasBackdropFilter ? Colors.transparent : background,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: centerTitle,
      excludeHeaderSemantics: true,
      leading:
          leading ??
          (onBack == null
              ? null
              : Semantics(
                  identifier: IlchonCloseButton.semanticsIdentifier,
                  container: true,
                  child: IconButton(
                    onPressed: onBack,
                    tooltip: backLabel,
                    constraints: const BoxConstraints.tightFor(width: IlchonSize.touch, height: IlchonSize.touch),
                    icon: IlchonIcon(showClose ? IlchonIconKind.close : IlchonIconKind.back, color: colors.text),
                  ),
                )),
      title: resolvedTitle,
      actions: actions,
      flexibleSpace: hasBackdropFilter
          ? ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: IlchonSpace.space12, sigmaY: IlchonSpace.space12),
                child: const SizedBox.expand(),
              ),
            )
          : null,
    );
  }
}
