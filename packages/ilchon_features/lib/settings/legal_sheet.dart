library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;

/// Draft trading disclaimer and privacy notice shown from Settings.
final class LegalNoticeSheet extends StatelessWidget {
  const LegalNoticeSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(IlchonSpace.space24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.settingsLegalTitle, style: theme.text.heading4.copyWith(color: colors.text)),
          ),
          const SizedBox(height: IlchonSpace.space8),
          Text(l10n.settingsLegalDraftNote, style: theme.text.body2.copyWith(color: colors.textDim)),
          const SizedBox(height: IlchonSpace.space16),
          _NoticeCard(heading: l10n.settingsLegalTermsHeading, body: l10n.settingsLegalTermsBody),
          const SizedBox(height: IlchonSpace.space12),
          _NoticeCard(heading: l10n.settingsLegalPrivacyHeading, body: l10n.settingsLegalPrivacyBody),
          const SizedBox(height: IlchonSpace.space24),
          IlchonButton(label: l10n.uiClose, onPressed: () => dispatch(const Close(LayerKind.legalSheet))),
        ],
      ),
    );
  }
}

final class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.heading, required this.body});

  final String heading;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return IlchonCard(
      color: colors.homeSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              heading,
              style: theme.text.body1.copyWith(color: colors.text, fontWeight: theme.typography.weightBold),
            ),
          ),
          const SizedBox(height: IlchonSpace.space8),
          Text(body, style: theme.text.body2.copyWith(color: colors.textDim)),
        ],
      ),
    );
  }
}
