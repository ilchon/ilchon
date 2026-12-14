import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/ilchon_localizations.dart';

/// Puts the offline strip above [child] in the layout, so it never covers a button. The tree keeps the
/// same shape online and offline, so the screens below keep their state when the connection changes.
final class OfflineLayout extends StatelessWidget {
  const OfflineLayout({super.key, required this.online, required this.child});

  /// Whether the browser is online; the strip shows while it is false.
  final ValueListenable<bool> online;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: online,
    child: child,
    builder: (context, isOnline, child) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OfflineBanner(online: online),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: !isOnline, child: child!),
        ),
      ],
    ),
  );
}

/// A strip shown while the browser is offline; it takes no room while online.
final class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.online});

  /// Whether the browser is online; the strip shows while it is false.
  final ValueListenable<bool> online;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: online,
    builder: (context, isOnline, _) {
      if (isOnline) return const SizedBox.shrink();
      final theme = IlchonTheme.of(context);
      return ColoredBox(
        color: theme.colors.bg,
        child: SafeArea(
          bottom: false,
          child: CoconutToastBanner(
            key: const ValueKey('offline-banner'),
            text: IlchonLocalizations.of(context)!.shellOfflineBanner,
            level: CoconutToastLevel.warning,
            isVisibleIcon: true,
            backgroundColor: theme.colors.toastBg,
            textColor: theme.colors.toastText,
            margin: const EdgeInsets.fromLTRB(
              IlchonSpace.page,
              IlchonSpace.space8,
              IlchonSpace.page,
              IlchonSpace.space8,
            ),
          ),
        ),
      );
    },
  );
}
