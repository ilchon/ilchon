import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/app_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;

/// The root: the content of [tab] above the tab bar.
final class RootTabs extends StatelessWidget {
  const RootTabs({super.key, required this.tab, required this.dispatch, required this.child});

  final NavTab tab;
  final NavDispatch dispatch;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: child),
        IlchonTabBar(
          labels: [l10n.shellTabBoard, l10n.shellTabContacts, l10n.shellTabSettings],
          selectedIndex: tab.index,
          onSelected: (i) => dispatch(TabSelect(NavTab.values[i])),
        ),
      ],
    );
  }
}
