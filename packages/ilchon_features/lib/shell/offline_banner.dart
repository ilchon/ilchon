import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/app_localizations.dart';

/// A strip over the top of the app while the browser is offline. It takes no taps.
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
      return SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: IgnorePointer(
            child: Semantics(
              liveRegion: true,
              child: Container(
                key: const ValueKey('offline-banner'),
                margin: const EdgeInsets.all(IlchonSpace.page),
                padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
                decoration: BoxDecoration(
                  color: theme.colors.toastBg,
                  borderRadius: BorderRadius.circular(IlchonRadius.md),
                  border: Border.all(color: theme.colors.toastBorder, width: IlchonStroke.regular),
                ),
                child: Text(
                  AppLocalizations.of(context)!.shellOfflineBanner,
                  style: theme.text.body2.copyWith(color: theme.colors.toastText),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
