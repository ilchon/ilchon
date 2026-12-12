library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_icon.dart';

/// Top bar. An empty [title] adds no header semantics; [onBack] requires [backLabel] as its accessible name.
final class IlchonAppBar extends StatelessWidget implements PreferredSizeWidget {
  const IlchonAppBar({super.key, this.title = '', this.onBack, this.backLabel, this.actions = const []})
    : assert(onBack == null || backLabel != null, 'A back button needs an accessible name');

  final String title;
  final VoidCallback? onBack;
  final String? backLabel;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(IlchonSize.appbar);

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: IlchonSize.appbar,
      backgroundColor: theme.colors.bg,
      surfaceTintColor: theme.colors.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      leading: onBack == null
          ? null
          : IconButton(
              onPressed: onBack,
              tooltip: backLabel,
              constraints: const BoxConstraints.tightFor(width: IlchonSize.touch, height: IlchonSize.touch),
              icon: const IlchonIcon(IlchonIconKind.back),
            ),
      title: title.isEmpty
          ? null
          : Semantics(
              header: true,
              child: Text(title, style: theme.text.heading4.copyWith(color: theme.colors.text)),
            ),
      actions: actions,
    );
  }
}
