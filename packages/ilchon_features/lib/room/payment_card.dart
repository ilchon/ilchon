library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:intl/intl.dart';

import '../l10n/generated/ilchon_localizations.dart';

/// A payment request found in chat text, shown as a card: the amount in sats, how long it stays valid,
/// what is wrong with it, and, when [onOpen] is given, the actions to use it.
final class PaymentCard extends StatefulWidget {
  const PaymentCard({
    super.key,
    required this.request,
    required this.now,
    this.offer,
    this.rate,
    this.onOpen,
    this.onCopy,
  });

  final PaymentRequest request;
  final Instant now;

  /// The active trade's offer, when this card belongs to the buyer in that trade.
  final OfferNotice? offer;

  /// The current price per bitcoin in the offer's currency.
  final double? rate;

  /// Opens the wallet link, or null for a card that only previews the request.
  final Future<bool> Function()? onOpen;

  /// Copies a value, or null for a card that only previews the request.
  final ValueChanged<String>? onCopy;

  @override
  State<PaymentCard> createState() => _PaymentCardState();
}

enum _WalletState { ready, opening, uncertain }

final class _PaymentCardState extends State<PaymentCard> {
  var _wallet = _WalletState.ready;

  Future<void> _openWallet(Future<bool> Function() open) async {
    if (_wallet == _WalletState.opening) return;
    setState(() => _wallet = _WalletState.opening);
    final opened = await open();
    if (!mounted) return;
    setState(() => _wallet = opened ? _WalletState.ready : _WalletState.uncertain);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final request = widget.request;
    final onOpen = widget.onOpen;
    final onCopy = widget.onCopy;
    final uncertain = _wallet == _WalletState.uncertain;
    final onchain = request is OnchainPaymentRequest;
    final values = onchain ? onchainCardValues(request.request) : null;
    final sats = request.amountSats;
    final issues = _issuesOf(l10n);
    final expired = request is LightningPaymentRequest && secondsLeft(request.invoice, widget.now) <= 0;
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.homeSurface,
          borderRadius: BorderRadius.circular(IlchonRadius.card),
          border: Border.all(color: expired ? colors.danger : colors.borderSubtle, width: IlchonStroke.regular),
        ),
        child: Padding(
          padding: const EdgeInsets.all(IlchonSpace.space20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IlchonIcon(
                    onchain ? IlchonIconKind.wallet : IlchonIconKind.lightning,
                    size: IlchonSpace.space16,
                    color: colors.accent,
                  ),
                  const SizedBox(width: IlchonSpace.space4),
                  Expanded(
                    child: Text(
                      onchain ? l10n.roomOnchainLabel : l10n.roomInvLabel,
                      style: theme.text.caption.copyWith(color: colors.textDim),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: IlchonSpace.space8),
              Text(
                sats == null ? l10n.roomInvAnyAmount : '${formatSats(sats.toDouble())} ${l10n.roomSatsUnit}',
                style: theme.text.heading3Numeric.copyWith(color: colors.text),
              ),
              if (values?.btc case final btc?)
                Text('$btc BTC', style: theme.text.body3Numeric.copyWith(color: colors.textDim)),
              if (request is LightningPaymentRequest) ...[
                const SizedBox(height: IlchonSpace.space4),
                Text(
                  _expiryText(context, l10n, request.invoice),
                  style: theme.text.body3.copyWith(color: expired ? colors.dangerText : colors.textDim),
                ),
              ],
              for (final issue in issues) ...[const SizedBox(height: IlchonSpace.space8), _IssueLine(text: issue)],
              if (onOpen != null) ...[
                const SizedBox(height: IlchonSpace.space12),
                if (uncertain)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l10n.roomWalletOpenUncertain,
                      style: theme.text.body3.copyWith(color: colors.dangerText),
                    ),
                  )
                else
                  IlchonText(l10n.roomInvConfirmDeposit, style: theme.text.caption.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space4),
              ],
              if (onOpen == null && onCopy != null) const SizedBox(height: IlchonSpace.space12),
              if (onOpen != null || (onCopy != null && values != null && sats != null))
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: IlchonSpace.space8,
                  runSpacing: IlchonSpace.space4,
                  children: [
                    if (onOpen != null)
                      IlchonButton(
                        label: uncertain ? l10n.roomWalletRetryOpen : l10n.roomInvOpenWallet,
                        onPressed: () => _openWallet(onOpen),
                        loading: _wallet == _WalletState.opening,
                        expand: !uncertain,
                      ),
                    if (onCopy != null && values != null && sats != null)
                      IlchonButton(
                        label: l10n.roomCopyLink,
                        onPressed: () => onCopy(values.link),
                        variant: IlchonButtonVariant.text,
                        expand: !uncertain,
                      ),
                  ],
                ),
              if (onCopy != null && values == null) ...[
                if (onOpen != null) const SizedBox(height: IlchonSpace.space8),
                CoconutCopyTextContainer(
                  text: l10n.roomCopy,
                  suffixText: _shortCode((request as LightningPaymentRequest).invoice.invoice),
                  copyText: request.invoice.invoice,
                  backgroundColor: colors.surfaceMuted,
                  borderRadius: IlchonRadius.md,
                  padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
                  textStyle: theme.text.body2.copyWith(color: colors.text, fontWeight: theme.typography.weightBold),
                  semanticLabel: l10n.roomCopy,
                  onCopy: onCopy,
                ),
              ],
              if (onCopy != null && values != null) ...[
                if (onOpen != null || sats != null) const SizedBox(height: IlchonSpace.space8),
                CoconutCopyTextContainer(
                  text: sats == null ? l10n.roomCopyAddress : l10n.roomCopyAddressOnly,
                  suffixText: _shortCode(values.address),
                  copyText: values.address,
                  backgroundColor: colors.surfaceMuted,
                  borderRadius: IlchonRadius.md,
                  padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
                  textStyle: theme.text.body2.copyWith(color: colors.text, fontWeight: theme.typography.weightBold),
                  semanticLabel: sats == null ? l10n.roomCopyAddress : l10n.roomCopyAddressOnly,
                  onCopy: onCopy,
                ),
              ],
              if (onOpen != null && onCopy != null && uncertain) ...[
                const SizedBox(height: IlchonSpace.space4),
                IlchonText(switch ((onchain, sats)) {
                  (false, _) => l10n.roomInvOpenHint,
                  (true, null) => l10n.roomInvOpenHintOnchainNoAmount,
                  (true, _) => l10n.roomInvOpenHintOnchain,
                }, style: theme.text.caption.copyWith(color: colors.textDim)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<String> _issuesOf(IlchonLocalizations l10n) {
    final request = widget.request;
    final issues = switch (request) {
      LightningPaymentRequest(:final invoice) => [
        for (final issue in invoiceIssues(invoice, widget.now))
          switch (issue) {
            InvoiceIssue.expired => l10n.roomInvIssueExpired,
            InvoiceIssue.notMainnet => l10n.roomInvIssueNetwork(invoice.network.name),
            InvoiceIssue.noAmount => l10n.roomInvIssueNoAmount,
            InvoiceIssue.expiringSoon => l10n.roomInvIssueSoon,
          },
      ],
      OnchainPaymentRequest() => [if (request.amountSats == null) l10n.roomInvIssueNoAmountOnchain],
    };
    final offer = widget.offer;
    final amount = request.amountSats;
    if (offer == null || amount == null) return issues;
    if (offer.unit == OfferUnit.sats) {
      if (asksOverSats(amount, offer.amount)) {
        issues.add(request is LightningPaymentRequest ? l10n.roomInvIssueOver : l10n.roomInvIssueOverOnchain);
      } else if (amount * BigInt.from(100) < BigInt.from(offer.amount.minor) * BigInt.from(99)) {
        issues.add(l10n.roomInvIssueDifferentAmount);
      }
      return issues;
    }
    final rate = widget.rate;
    if (rate == null) return [...issues, l10n.roomReqNoRate];
    final expected = requestSats(offer.amount, offer.currency, rate, offer.feePct);
    final over = asksOverBigInt(amount, offer.amount, offer.currency, rate, offer.feePct);
    if (over) {
      issues.add(request is LightningPaymentRequest ? l10n.roomInvIssueOver : l10n.roomInvIssueOverOnchain);
    } else if (expected != null && amount * BigInt.from(100) < BigInt.from(expected) * BigInt.from(99)) {
      issues.add(l10n.roomInvIssueDifferentAmount);
    }
    return issues;
  }

  static String _shortCode(String value) =>
      value.length <= 22 ? value : '${value.substring(0, 12)}...${value.substring(value.length - 8)}';

  String _expiryText(BuildContext context, IlchonLocalizations l10n, Invoice invoice) {
    final left = secondsLeft(invoice, widget.now);
    if (left <= 0) return l10n.roomInvExpired;
    final String remaining;
    if (left >= 86400) {
      remaining = l10n.roomInvLeftDays(left ~/ 86400);
    } else if (left >= 3600) {
      remaining = l10n.roomInvLeftHours(left ~/ 3600);
    } else if (left >= 60) {
      remaining = l10n.roomInvLeftMinutes(left ~/ 60);
    } else {
      remaining = l10n.roomInvLeftSeconds(left);
    }
    final locale = Localizations.localeOf(context).toString();
    final at = DateFormat.yMd(locale).add_Hm().format(DateTime.fromMillisecondsSinceEpoch(invoice.expiresAt * 1000));
    return '$remaining · ${l10n.roomInvExpiresAt(at)}';
  }
}

final class _IssueLine extends StatelessWidget {
  const _IssueLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return CoconutToolTip(
      tooltipType: CoconutTooltipType.fixed,
      tooltipState: CoconutTooltipState.error,
      borderRadius: IlchonRadius.md,
      padding: const EdgeInsets.all(IlchonSpace.space12),
      icon: IlchonIcon(IlchonIconKind.warning, size: IlchonSpace.space20, color: colors.dangerText),
      richText: RichText(
        text: TextSpan(
          text: text,
          style: theme.text.body3.copyWith(color: colors.dangerText),
        ),
      ),
    );
  }
}
