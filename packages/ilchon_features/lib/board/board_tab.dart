library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../l10n/generated/ilchon_localizations.dart';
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
    final l10n = IlchonLocalizations.of(context)!;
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
                  child: CoconutToolTip(
                    tooltipType: CoconutTooltipType.fixed,
                    tooltipState: CoconutTooltipState.warning,
                    borderRadius: IlchonRadius.md,
                    padding: const EdgeInsets.all(IlchonSpace.space12),
                    icon: IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.warning),
                    richText: RichText(
                      text: TextSpan(
                        text: l10n.shellBanner,
                        style: theme.text.caption.copyWith(color: colors.textDim),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space16),
                if (!model.hasContacts)
                  _Pad(child: _Empty(model: model))
                else ...[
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
                        : CoconutFadeInAnimation(
                            child: IlchonButtonGroup(
                              backgroundColor: colors.homeSurface,
                              children: [for (final offer in received) _ReceivedRow(model: model, offer: offer)],
                            ),
                          ),
                  ),
                ],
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

  Future<void> _withdraw(BuildContext context, OfferNotice offer) async {
    final l10n = IlchonLocalizations.of(context)!;
    final confirmed = await showIlchonConfirmDialog(
      context,
      title: l10n.boardWithdrawTitle,
      message: l10n.boardWithdrawBody,
      confirmLabel: l10n.boardWithdraw,
      cancelLabel: l10n.uiCancel,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final removed = await model.withdraw(offer);
    if (context.mounted) {
      showIlchonToast(
        context,
        removed ? l10n.boardWithdrawn : l10n.boardWithdrawFailed,
        level: removed ? CoconutToastLevel.success : CoconutToastLevel.error,
        showIcon: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final offer = model.myOffer?.offer;
    final viewers = model.viewerCount;
    final sendText = switch (model.sendState) {
      OfferSending(:final pendingRooms) when pendingRooms > 0 => l10n.boardSendSending(pendingRooms),
      OfferSent() when viewers > 0 && offer != null => l10n.boardSendSent,
      _ => null,
    };
    final audienceLabel = viewers == 0
        ? l10n.boardChooseViewers
        : offer == null
        ? l10n.boardAudience
        : l10n.boardViewersCount(viewers);
    return CoconutSlideUpAnimation(
      child: IlchonCard(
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
                if (sendText != null) BoardPill(label: sendText),
              ],
            ),
            const SizedBox(height: IlchonSpace.space8),
            if (offer == null) ...[
              Text(l10n.boardMyEmpty, style: theme.text.heading4.copyWith(color: colors.text)),
              const SizedBox(height: IlchonSpace.space4),
              IlchonText(l10n.boardEmptyBody, style: theme.text.body2.copyWith(color: colors.textDim)),
              const SizedBox(height: IlchonSpace.space16),
              IlchonButton(label: l10n.boardPost, onPressed: model.openOfferSheet),
            ] else ...[
              Text(
                formatMoney(offer.amount.minor, offer.currency),
                style: theme.text.heading3Numeric.copyWith(color: colors.text),
              ),
              Text(myOfferSummary(l10n, offer), style: theme.text.body2.copyWith(color: colors.textDim)),
              const SizedBox(height: IlchonSpace.space16),
              Row(
                children: [
                  Expanded(
                    child: IlchonButton(
                      label: l10n.boardEdit,
                      variant: IlchonButtonVariant.secondary,
                      onPressed: model.withdrawing ? null : model.openOfferSheet,
                    ),
                  ),
                  const SizedBox(width: IlchonSpace.space8),
                  Expanded(
                    child: IlchonButton(
                      label: l10n.boardWithdraw,
                      variant: IlchonButtonVariant.secondary,
                      destructive: true,
                      loading: model.withdrawing,
                      onPressed: () => _withdraw(context, offer),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: IlchonSpace.space8),
            IlchonButton(label: audienceLabel, variant: IlchonButtonVariant.text, onPressed: model.openAudience),
          ],
        ),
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
    final l10n = IlchonLocalizations.of(context)!;
    final notice = offer.offer;
    final name = model.nameOf(offer.peer) ?? l10n.contactsUnnamed;
    final contactSells = notice.side == Side.sell;
    final amount = formatMoney(notice.amount.minor, notice.currency);
    final opening = contactSells ? l10n.boardOpeningBuy(amount) : l10n.boardOpeningSell(amount);
    Future<void> open({String? draft}) async {
      final failure = await model.openRoom(offer, opening: draft);
      if (failure != null && context.mounted) {
        showIlchonToast(context, l10n.roomReqErrRoom, level: CoconutToastLevel.error, showIcon: true);
      }
    }

    return Semantics(
      identifier: 'received-offer',
      explicitChildNodes: true,
      child: IlchonListRow(
        title: '$name · ${offerMeta(l10n, notice.side, notice.currency, notice.methods)}',
        subtitle: offerAmountLine(l10n, notice.amount, notice.currency, notice.feePct),
        trailing: IlchonButton(
          label: contactSells ? l10n.boardActionBuy : l10n.boardActionSell,
          expand: false,
          onPressed: () => open(draft: opening),
        ),
        onTap: () => open(),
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
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final noContacts = !model.hasContacts;
    return CoconutSlideUpAnimation(
      child: IlchonCard(
        color: colors.homeSurface,
        padding: const EdgeInsets.all(IlchonSpace.space20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              noContacts ? l10n.boardZeroContactsTitle : l10n.boardWaitTitle,
              textAlign: TextAlign.center,
              style: theme.text.heading4.copyWith(color: colors.text),
            ),
            const SizedBox(height: IlchonSpace.space4),
            IlchonText(
              noContacts ? l10n.boardZeroContactsBody : l10n.boardWaitBody,
              textAlign: TextAlign.center,
              style: theme.text.body2.copyWith(color: colors.textDim),
            ),
            if (noContacts) ...[
              const SizedBox(height: IlchonSpace.space12),
              IlchonButton(label: l10n.contactsConnect, onPressed: model.connect),
            ],
          ],
        ),
      ),
    );
  }
}
