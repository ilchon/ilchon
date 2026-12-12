library;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../l10n/generated/app_localizations.dart';
import '../navigation/nav_reducer.dart' show Close;
import '../navigation/route_table.dart' show LayerKind;
import '../settings/settings_view_models.dart' show copyToClipboard;
import '../setup/setup_view_models.dart' show CopyText, NavDispatch;
import 'payment_card.dart';
import 'reference_rates.dart';
import 'room_drafts.dart';
import 'room_view_models.dart';

/// The trade room with one contact: the offers, the chat with its payment cards, and the actions.
final class RoomScreen extends StatelessWidget {
  const RoomScreen({super.key, required this.dispatch, this.copy = copyToClipboard, this.openLink});

  final NavDispatch dispatch;
  final CopyText copy;

  final OpenLink? openLink;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => RoomViewModel(
      core: context.read<IlchonCore>(),
      peer: context.read<PeerFocus>().peer,
      clock: context.read<Clock>(),
      dispatch: dispatch,
      copy: copy,
      open: openLink,
    ),
    child: _RoomView(dispatch: dispatch),
  );
}

final class _RoomView extends StatelessWidget {
  const _RoomView({required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final model = context.watch<RoomViewModel>();
    final view = model.view;
    final name = view == null || view.peer.name.isEmpty ? l10n.roomUnnamed : view.peer.name;
    return ColoredBox(
      color: colors.homeBg,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
            child: view == null
                ? Center(child: IlchonSpinner(semanticLabel: l10n.roomUnnamed))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: IlchonSize.appbar,
                        child: IlchonAppBar(
                          title: name,
                          subLabel: model.reopening ? l10n.contactsChannelReopening : l10n.contactsChannelOpen,
                          backgroundColor: colors.homeBg,
                          onBack: () => dispatch(const Close(LayerKind.room)),
                          backLabel: l10n.lockBack,
                        ),
                      ),
                      _Summary(view: view),
                      const SizedBox(height: IlchonSpace.space8),
                      Expanded(child: _Chat(view: view)),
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
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final theirs = view.theirOffer;
    final mine = view.myOffer;
    final name = view.peer.name.isEmpty ? l10n.roomUnnamed : view.peer.name;
    final lines = <(String, OfferNotice)>[
      if (theirs != null) (theirs.side == Side.buy ? l10n.roomPeerBuyer(name) : l10n.roomPeerSeller(name), theirs),
      if (mine != null) (mine.side == Side.buy ? l10n.roomRoleBuyer : l10n.roomRoleSeller, mine),
    ];
    return Padding(
      padding: const EdgeInsets.only(left: IlchonSpace.space20, top: IlchonSpace.space4, right: IlchonSpace.space20),
      child: IlchonCard(
        color: colors.homeSurface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.roomSummaryTitle, style: theme.text.caption.copyWith(color: colors.textDim)),
            if (mine == null) ...[
              const SizedBox(height: IlchonSpace.space4),
              Text(l10n.roomNeutralHint, style: theme.text.body3.copyWith(color: colors.textDim)),
            ],
            for (final (label, offer) in lines) ...[
              const SizedBox(height: IlchonSpace.space12),
              Text(label, style: theme.text.body3.copyWith(color: colors.textDim)),
              const SizedBox(height: IlchonSpace.space2),
              Text(
                '${formatMoney(offer.amount.minor, offer.currency)}${l10n.roomSep}'
                '${l10n.roomFee(formatPremium(offer.feePct))}',
                style: theme.text.body1Numeric.copyWith(color: colors.text),
              ),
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
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final entries = view.entries;
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(IlchonSpace.space20),
        child: Center(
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
              Text(
                l10n.roomEmptyBody,
                textAlign: TextAlign.center,
                style: theme.text.body2.copyWith(color: colors.textDim),
              ),
            ],
          ),
        ),
      );
    }
    final newestFirst = entries.reversed.toList();
    return ListView.separated(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space20, vertical: IlchonSpace.space12),
      itemCount: newestFirst.length,
      separatorBuilder: (context, index) => const SizedBox(height: IlchonSpace.space8),
      itemBuilder: (context, index) => switch (newestFirst[index]) {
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
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final amount = formatMoney(line.amount.minor, line.currency);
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
    final l10n = AppLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final model = context.watch<RoomViewModel>();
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
            rate: offer == null ? null : context.watch<ReferenceRates>().of(offer.currency),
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
        onTap: () => model.retry(line.id),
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
    final l10n = AppLocalizations.of(context)!;
    await model.copyOut(text);
    if (!context.mounted) return;
    final outcome = model.takeCardOutcome();
    if (outcome == null) return;
    showIlchonToast(context, outcome == CardOutcome.copied ? l10n.roomCopied : l10n.roomCopyFailed);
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

  @override
  void initState() {
    super.initState();
    _drafts = context.read<RoomDrafts>();
    _peer = context.read<PeerFocus>().peer;
    final peer = _peer;
    final opening = context.read<PeerFocus>().takeOpening();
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
    if (await model.send(_controller.text)) {
      _controller.clear();
      _keep('');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final model = context.watch<RoomViewModel>();
    final problem = switch (model.problem) {
      RoomProblem.tooLong => l10n.roomTooLong(roomChatMax),
      RoomProblem.sendFailed || RoomProblem.retryFailed => l10n.roomSendFailed,
      null => null,
    };
    final progress = model.doneProgress;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final completed = progress.stage == DoneStage.completed;
    final banner = switch (progress.stage) {
      DoneStage.completed => l10n.roomDoneCompleted,
      DoneStage.waitingForThem => l10n.roomDoneWaiting,
      _ => null,
    };
    final markLabel = progress.stage == DoneStage.theyMarkedFirst && progress.theirs != null
        ? l10n.roomDoneApply(formatMoney(progress.theirs!.amount.minor, progress.theirs!.currency))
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
                  color: completed ? colors.successSoft : colors.primarySoft,
                  borderRadius: BorderRadius.circular(IlchonRadius.pill),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      banner,
                      textAlign: TextAlign.center,
                      style: theme.text.body3.copyWith(color: completed ? colors.success : colors.text),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: IlchonSpace.space8),
          ],
          IlchonButton(
            label: l10n.roomBuyInvoice,
            onPressed: model.openReceive,
            variant: IlchonButtonVariant.secondary,
          ),
          const SizedBox(height: IlchonSpace.space8),
          IlchonButton(
            label: markLabel,
            onPressed: completed ? null : model.openDone,
            variant: IlchonButtonVariant.secondary,
          ),
          const SizedBox(height: IlchonSpace.space8),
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
