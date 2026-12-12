library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../l10n/generated/app_localizations.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'board_parts.dart';
import 'board_view_models.dart';

/// The board: my offer and the offers my contacts sent me.
final class BoardTab extends StatelessWidget {
  const BoardTab({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        BoardViewModel(core: context.read<IlchonCore>(), focus: context.read<PeerFocus>(), dispatch: dispatch),
    child: const _BoardView(),
  );
}

final class _BoardView extends StatelessWidget {
  const _BoardView();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<BoardViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final received = model.received;
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: IlchonSpace.space12),
              children: [
                _Pad(
                  child: IlchonCard(
                    color: colors.warningSoft,
                    borderRadius: IlchonRadius.md,
                    padding: const EdgeInsets.all(IlchonSpace.space8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.warning),
                        const SizedBox(width: IlchonSpace.space8),
                        Expanded(
                          child: Text(l10n.shellBanner, style: theme.text.caption.copyWith(color: colors.textDim)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space16),
                _Pad(child: _MyOffer(model: model)),
                const SizedBox(height: IlchonSpace.space24),
                _Pad(
                  child: Semantics(
                    header: true,
                    child: Text(l10n.boardReceivedTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space4),
                _Pad(
                  child: received.isEmpty
                      ? _Empty(model: model)
                      : IlchonButtonGroup(
                          backgroundColor: colors.homeSurface,
                          children: [for (final offer in received) _ReceivedRow(model: model, offer: offer)],
                        ),
                ),
                const SizedBox(height: IlchonSpace.space16),
                _Pad(
                  child: Text(l10n.boardFootnote, style: theme.text.caption.copyWith(color: colors.textFaint)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _Pad extends StatelessWidget {
  const _Pad({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.page),
    child: child,
  );
}

final class _MyOffer extends StatelessWidget {
  const _MyOffer({required this.model});

  final BoardViewModel model;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final mine = model.myOffer;
    final offer = mine?.offer;
    final sendText = model.viewerCount == 0
        ? (model.hasContacts ? l10n.boardViewersChoose : l10n.boardViewersAdd)
        : switch (model.sendState) {
            OfferSending(pendingRooms: 0) => l10n.boardViewersChoose,
            OfferSending(:final pendingRooms) => l10n.boardSendSending(pendingRooms),
            OfferSent() => l10n.boardSendSent,
          };
    return IlchonCard(
      color: colors.homeSurface,
      padding: const EdgeInsets.all(IlchonSpace.space20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: IlchonSpace.space8,
            runSpacing: IlchonSpace.space4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l10n.boardMine, style: theme.text.body2.copyWith(color: colors.textDim)),
              if (offer != null) BoardPill(label: sendText),
            ],
          ),
          const SizedBox(height: IlchonSpace.space8),
          if (offer == null) ...[
            if (model.sendState is OfferSending) ...[
              Text(sendText, style: theme.text.body2.copyWith(color: colors.textDim)),
              const SizedBox(height: IlchonSpace.space4),
            ],
            Text(l10n.boardMyEmpty, style: theme.text.heading4.copyWith(color: colors.text)),
            const SizedBox(height: IlchonSpace.space4),
            Text(l10n.boardEmptyBody, style: theme.text.body2.copyWith(color: colors.textDim)),
            const SizedBox(height: IlchonSpace.space16),
            if (!model.hasContacts) ...[
              Text(l10n.boardNoContacts, style: theme.text.body2.copyWith(color: colors.textDim)),
              const SizedBox(height: IlchonSpace.space12),
              IlchonButton(label: l10n.boardConnectFirst, onPressed: model.connect),
            ] else
              IlchonButton(label: l10n.boardPost, onPressed: model.openOfferSheet),
          ] else ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: BoardPill(label: sideWord(l10n, offer.side), emphasized: true),
            ),
            const SizedBox(height: IlchonSpace.space8),
            Text(
              formatMoney(offer.amount.minor, offer.currency),
              style: theme.text.heading3Numeric.copyWith(color: colors.text),
            ),
            Text(
              offerMeta(l10n, offer.side, offer.currency, offer.methods),
              style: theme.text.body2.copyWith(color: colors.textDim),
            ),
            Text(
              offerAmountLine(l10n, offer.amount, offer.currency, offer.feePct),
              style: theme.text.body3Numeric.copyWith(color: colors.textDim),
            ),
            const SizedBox(height: IlchonSpace.space16),
            Row(
              children: [
                Expanded(
                  child: IlchonButton(
                    label: l10n.boardEdit,
                    variant: IlchonButtonVariant.secondary,
                    onPressed: model.openOfferSheet,
                  ),
                ),
                const SizedBox(width: IlchonSpace.space8),
                Expanded(
                  child: IlchonButton(
                    label: l10n.boardAudience,
                    variant: IlchonButtonVariant.secondary,
                    onPressed: model.openAudience,
                  ),
                ),
              ],
            ),
          ],
          if (offer == null && model.hasContacts) ...[
            const SizedBox(height: IlchonSpace.space8),
            IlchonButton(label: l10n.boardAudience, variant: IlchonButtonVariant.text, onPressed: model.openAudience),
          ],
        ],
      ),
    );
  }
}

final class _ReceivedRow extends StatelessWidget {
  const _ReceivedRow({required this.model, required this.offer});

  final BoardViewModel model;
  final ContactOfferView offer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final notice = offer.offer;
    final name = model.nameOf(offer.peer) ?? l10n.contactsUnnamed;
    final contactSells = notice.side == Side.sell;
    final amount = formatMoney(notice.amount.minor, notice.currency);
    final opening = contactSells ? l10n.boardOpeningBuy(amount) : l10n.boardOpeningSell(amount);
    return Semantics(
      identifier: 'received-offer',
      explicitChildNodes: true,
      child: IlchonListRow(
        title: '$name · ${offerMeta(l10n, notice.side, notice.currency, notice.methods)}',
        subtitle: offerAmountLine(l10n, notice.amount, notice.currency, notice.feePct),
        trailing: IlchonButton(
          label: contactSells ? l10n.boardActionBuy : l10n.boardActionSell,
          expand: false,
          onPressed: () async {
            final failure = await model.startTrade(offer, opening);
            if (failure != null && context.mounted) showIlchonToast(context, l10n.roomReqErrRoom);
          },
        ),
        onTap: () => model.openRoom(offer),
        separateTrailingSemantics: true,
      ),
    );
  }
}

final class _Empty extends StatelessWidget {
  const _Empty({required this.model});

  final BoardViewModel model;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final noContacts = !model.hasContacts;
    return IlchonCard(
      color: colors.homeSurface,
      padding: const EdgeInsets.all(IlchonSpace.space20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            noContacts ? l10n.boardNoContactsTitle : l10n.boardWaitTitle,
            textAlign: TextAlign.center,
            style: theme.text.heading4.copyWith(color: colors.text),
          ),
          const SizedBox(height: IlchonSpace.space4),
          Text(
            noContacts ? l10n.boardEmptyNoContacts : l10n.boardWaitBody,
            textAlign: TextAlign.center,
            style: theme.text.body2.copyWith(color: colors.textDim),
          ),
          if (noContacts) ...[
            const SizedBox(height: IlchonSpace.space12),
            IlchonButton(label: l10n.boardConnect, variant: IlchonButtonVariant.secondary, onPressed: model.connect),
          ],
        ],
      ),
    );
  }
}
