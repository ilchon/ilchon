library;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../board/board_parts.dart'
    show RateStatusBanner, formatOfferAmount, readRateRefreshAction, referenceConversionText, watchReferenceRates;
import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart' show Close;
import '../navigation/route_table.dart' show LayerKind;
import '../settings/settings_view_models.dart' show copyToClipboard;
import '../setup/setup_view_models.dart' show CopyText, NavDispatch;
import 'payment_card.dart';
import 'room_drafts.dart';
import 'room_view_models.dart';

/// The trade room with one contact: the offers, the chat with its payment cards, and the actions.
final class RoomScreen extends StatelessWidget {
  const RoomScreen({super.key, required this.dispatch, this.copy = copyToClipboard, this.openLink, this.launchPayment});

  final NavDispatch dispatch;
  final CopyText copy;

  final OpenLink? openLink;
  final PaymentLauncher? launchPayment;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => RoomViewModel(
      core: context.read<IlchonCore>(),
      focus: context.read<PeerFocus>(),
      clock: context.read<Clock>(),
      dispatch: dispatch,
      copy: copy,
      open: openLink,
      launchPayment: launchPayment,
    ),
    child: _RoomView(dispatch: dispatch),
  );
}

final class _RoomView extends StatelessWidget {
  const _RoomView({required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final (view, opening, reopening) = context.select((RoomViewModel m) => (m.view, m.opening, m.reopening));
    void back() => dispatch(const Close(LayerKind.room));
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: view == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(IlchonSpace.space24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (opening) ...[const IlchonSpinner(), const SizedBox(height: IlchonSpace.space12)],
                          IlchonText(
                            opening ? l10n.roomOpeningLoading : l10n.roomUnavailableBody,
                            style: theme.text.body2.copyWith(color: colors.text),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: IlchonSpace.space16),
                          IlchonButton(label: l10n.lockBack, onPressed: back, variant: IlchonButtonVariant.secondary),
                        ],
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: IlchonSize.appbar,
                        child: IlchonAppBar(
                          title: view.peer.name.isEmpty ? l10n.roomUnnamed : view.peer.name,
                          subLabel: reopening ? l10n.contactsChannelReopening : l10n.contactsChannelOpen,
                          backgroundColor: colors.homeBg,
                          onBack: back,
                          backLabel: l10n.lockBack,
                        ),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.65),
                                child: SingleChildScrollView(child: _Summary(view: view)),
                              ),
                              Expanded(child: _Chat(view: view)),
                            ],
                          ),
                        ),
                      ),
                      const _Footer(),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

final class _Summary extends StatelessWidget {
  const _Summary({required this.view});

  final TradeView view;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final model = context.watch<RoomViewModel>();
    final basis = view.basis;
    final theirs = view.theirOffer;
    final mine = view.myOffer;

    Future<void> select({String? offerId}) async {
      final selected = await model.selectOffer(offerId: offerId);
      if (!selected && context.mounted) {
        showIlchonToast(context, l10n.roomNotMatched, level: CoconutToastLevel.warning, showIcon: true);
      }
    }

    String terms(OfferNotice offer) => [
      formatOfferAmount(offer.amount, offer.currency, offer.unit),
      l10n.roomFee(formatPremium(offer.feePct)),
      if (offer.methods.contains(PayMethod.lightning)) l10n.boardOptLightning,
      if (offer.methods.contains(PayMethod.onchain)) l10n.boardOptOnchain,
    ].join(l10n.roomSep);

    final rates = watchReferenceRates(context);
    final refreshAction = readRateRefreshAction(context);
    final rateSnapshot = basis == null ? null : rates?.snapshotOf(basis.offer.currency);
    final referenceText = basis == null || rateSnapshot == null
        ? null
        : referenceConversionText(
            l10n,
            amount: basis.offer.amount,
            currency: basis.offer.currency,
            unit: basis.offer.unit,
            feePct: basis.offer.feePct,
            rate: rateSnapshot.price,
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        IlchonSpace.space20,
        IlchonSpace.space4,
        IlchonSpace.space20,
        IlchonSpace.space8,
      ),
      child: IlchonCard(
        color: colors.homeSurface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.roomSummaryTitle, style: theme.text.caption.copyWith(color: colors.textDim)),
            const SizedBox(height: IlchonSpace.space4),
            if (basis != null) ...[
              Text(
                basis.mySide == Side.buy ? l10n.roomRoleBuyer : l10n.roomRoleSeller,
                style: theme.text.body2.copyWith(color: colors.text),
              ),
              Text(terms(basis.offer), style: theme.text.body1Numeric.copyWith(color: colors.text)),
              if (rateSnapshot != null && (referenceText != null || rateSnapshot.freshness != RateFreshness.fresh)) ...[
                const SizedBox(height: IlchonSpace.space8),
                RateStatusBanner(
                  snapshot: rateSnapshot,
                  currency: basis.offer.currency,
                  conversionText: referenceText != null ? '${l10n.roomRefLabel}: $referenceText' : null,
                  onRetry: refreshAction?.refresh,
                ),
              ],
            ] else ...[
              IlchonText(l10n.roomNoBasisHint, style: theme.text.body3.copyWith(color: colors.textDim)),
              for (final (label, offer, offerId) in [
                if (theirs != null) (l10n.roomSelectOfferTheirs, theirs, theirs.id),
                if (mine != null) (l10n.roomSelectOfferMine, mine, null),
              ]) ...[
                const SizedBox(height: IlchonSpace.space8),
                Text(
                  '${offer.side == Side.buy ? l10n.roomBuy : l10n.roomSell}${l10n.roomSep}${terms(offer)}',
                  style: theme.text.body3.copyWith(color: colors.text),
                ),
                IlchonButton(
                  label: label,
                  variant: IlchonButtonVariant.secondary,
                  onPressed: model.selecting ? null : () => select(offerId: offerId),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

final class _Chat extends StatelessWidget {
  const _Chat({required this.view});

  final TradeView view;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final entries = view.entries;
    if (entries.isEmpty) {
      final methods = view.basis?.offer.methods;
      final body = methods == null || !methods.contains(PayMethod.onchain)
          ? l10n.roomEmptyBody
          : methods.contains(PayMethod.lightning)
          ? l10n.roomEmptyEither
          : l10n.roomEmptyOnchain;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(IlchonSpace.space20),
          child: CoconutFadeInAnimation(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: IlchonSize.touch,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: colors.homeSurface, shape: BoxShape.circle),
                    child: Center(child: IlchonIcon(IlchonIconKind.chat, color: colors.textDim)),
                  ),
                ),
                const SizedBox(height: IlchonSpace.space16),
                Text(l10n.roomEmptyTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                const SizedBox(height: IlchonSpace.space8),
                IlchonText(
                  body,
                  textAlign: TextAlign.center,
                  style: theme.text.body2.copyWith(color: colors.textDim),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space20, vertical: IlchonSpace.space12),
      itemCount: entries.length,
      separatorBuilder: (context, index) => const SizedBox(height: IlchonSpace.space8),
      itemBuilder: (context, index) => switch (entries[entries.length - 1 - index]) {
        final ChatLine line => _ChatEntry(line: line),
        final DoneLine line => _DoneEntry(line: line),
      },
    );
  }
}

final class _DoneEntry extends StatelessWidget {
  const _DoneEntry({required this.line});

  final DoneLine line;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final amount = formatOfferAmount(line.amount, line.currency, line.unit);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: IlchonSpace.space8),
      child: Text(
        line.mine ? l10n.roomSysDoneMine(amount) : l10n.roomSysDoneTheirs(amount),
        textAlign: TextAlign.center,
        style: theme.text.body3.copyWith(color: theme.colors.textDim),
      ),
    );
  }
}

final class _ChatEntry extends StatelessWidget {
  const _ChatEntry({required this.line});

  final ChatLine line;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    late final model = context.watch<RoomViewModel>();
    final mine = line.mine;
    final children = <Widget>[];
    final pending = StringBuffer();

    void flushText() {
      final text = pending.toString().trim();
      pending.clear();
      if (text.isEmpty) return;
      children.add(_Bubble(text: text, mine: mine));
    }

    for (final (index, part) in splitPaymentText(line.text).indexed) {
      final request = part.request;
      if (request == null) {
        pending.write(part.text);
        continue;
      }
      flushText();
      final currentCard = model.view?.paymentCard == (lineId: line.id, part: index);
      final offer = currentCard && !mine ? model.view?.basis?.offer : null;
      final payable = currentCard && !mine && model.canPay(line.id, index, request);
      children.add(
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth - IlchonSpace.space64),
          child: PaymentCard(
            key: ValueKey((line.id, index)),
            request: request,
            now: model.now,
            offer: offer,
            rate: offer == null ? null : watchReferenceRates(context)?.of(offer.currency),
            onOpen: payable ? () => model.openInWallet(line.id, index, request) : null,
            onCopy: payable || currentCard && mine ? (text) => _copy(context, model, text) : null,
          ),
        ),
      );
    }
    flushText();

    final status = switch (line.delivery) {
      Delivery.sending => Text(l10n.roomStatusSending, style: theme.text.caption.copyWith(color: colors.textDim)),
      Delivery.failed => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.read<RoomViewModel>().retry(line.id),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: IlchonSize.touch),
          child: Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: Text(l10n.roomStatusFailed, style: theme.text.caption.copyWith(color: colors.dangerText)),
          ),
        ),
      ),
      _ => null,
    };

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: IlchonSpace.space4),
            children[i],
          ],
          ?status,
        ],
      ),
    );
  }

  Future<void> _copy(BuildContext context, RoomViewModel model, String text) async {
    final l10n = IlchonLocalizations.of(context)!;
    await model.copyOut(text);
    if (!context.mounted) return;
    final outcome = model.takeCardOutcome();
    if (outcome == null) return;
    showIlchonToast(
      context,
      outcome == CardOutcome.copied ? l10n.roomCopied : l10n.roomCopyFailed,
      level: outcome == CardOutcome.copied ? CoconutToastLevel.success : CoconutToastLevel.error,
      showIcon: true,
    );
  }
}

final class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.mine});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth - IlchonSpace.space64),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: mine ? colors.primary : colors.homeSurface,
          borderRadius: BorderRadius.circular(IlchonRadius.bubble),
          border: mine ? null : Border.all(color: colors.borderSubtle, width: IlchonStroke.regular),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
          child: Text(text, style: theme.text.body2.copyWith(color: mine ? colors.onPrimary : colors.text)),
        ),
      ),
    );
  }
}

final class _Footer extends StatefulWidget {
  const _Footer();

  @override
  State<_Footer> createState() => _FooterState();
}

final class _FooterState extends State<_Footer> {
  late final TextEditingController _controller;
  late final RoomDrafts _drafts;
  late final PeerId? _peer;
  late bool _showDraftHint;

  @override
  void initState() {
    super.initState();
    _drafts = context.read<RoomDrafts>();
    _peer = context.read<PeerFocus>().peer;
    final peer = _peer;
    final opening = context.read<PeerFocus>().takeOpening();
    _showDraftHint = opening != null && opening.isNotEmpty;
    _controller = TextEditingController(text: opening ?? (peer == null ? '' : _drafts.of(peer)));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _keep(String text) {
    final peer = _peer;
    if (peer != null) _drafts.keep(peer, text);
  }

  Future<void> _send(RoomViewModel model) async {
    final sentText = _controller.text;
    if (!await model.send(sentText) || !mounted || _controller.text != sentText) return;
    _controller.clear();
    _keep('');
    if (_showDraftHint) setState(() => _showDraftHint = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<RoomViewModel>();
    final problem = switch (model.problem) {
      RoomProblem.tooLong => l10n.roomTooLong(roomChatMax),
      RoomProblem.sendFailed || RoomProblem.retryFailed => l10n.roomSendFailed,
      null => null,
    };
    final progress = model.doneProgress;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final basis = model.view?.basis;
    final completed = progress.stage == DoneStage.completed;
    final mismatch = progress.stage == DoneStage.mismatch;
    String amount(DoneLine line) => formatOfferAmount(line.amount, line.currency, line.unit);
    final banner = switch (progress.stage) {
      DoneStage.completed => l10n.roomDoneCompleted,
      DoneStage.waitingForThem => l10n.roomDoneWaitingStatus(amount(progress.mine!)),
      DoneStage.mismatch => l10n.roomDoneMismatchStatus(amount(progress.mine!), amount(progress.theirs!)),
      _ => null,
    };
    final markLabel = progress.stage == DoneStage.theyMarkedFirst
        ? l10n.roomDoneApply(amount(progress.theirs!))
        : l10n.roomMarkDone;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        IlchonSpace.space20,
        IlchonSpace.space8,
        IlchonSpace.space20,
        IlchonSpace.space16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (banner != null) ...[
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: mismatch ? colors.dangerSoft : (completed ? colors.successSoft : colors.primarySoft),
                  borderRadius: BorderRadius.circular(IlchonRadius.pill),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      banner,
                      textAlign: TextAlign.center,
                      style: theme.text.body3.copyWith(
                        color: mismatch ? colors.dangerText : (completed ? colors.success : colors.text),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: IlchonSpace.space8),
          ],
          if (basis != null && basis.mySide == Side.buy && basis.paymentAvailable) ...[
            IlchonButton(
              label: l10n.roomBuyInvoice,
              onPressed: model.openReceive,
              variant: IlchonButtonVariant.secondary,
            ),
            const SizedBox(height: IlchonSpace.space8),
          ],
          if (basis != null && progress.mine == null) ...[
            IlchonButton(label: markLabel, onPressed: model.openDone, variant: IlchonButtonVariant.secondary),
            const SizedBox(height: IlchonSpace.space8),
          ],
          if (_showDraftHint) ...[
            IlchonText(l10n.roomDraftHint, style: theme.text.caption.copyWith(color: colors.textDim)),
            const SizedBox(height: IlchonSpace.space4),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: IlchonTextField(
                  label: l10n.roomInputPlaceholder,
                  hintText: l10n.roomInputPlaceholder,
                  controller: _controller,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  errorText: problem,
                  onChanged: (text) {
                    if (_showDraftHint) setState(() => _showDraftHint = false);
                    _keep(text);
                    model.clearProblem();
                  },
                  onSubmitted: (_) => _send(model),
                ),
              ),
              const SizedBox(width: IlchonSpace.space8),
              IlchonButton(label: l10n.roomSend, onPressed: () => _send(model), loading: model.busy, expand: false),
            ],
          ),
        ],
      ),
    );
  }
}
