library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/ilchon_localizations.dart';

/// The name shown for [contact]: the name I gave, or the unnamed line.
String contactDisplayName(IlchonLocalizations l10n, ContactView contact) =>
    contact.name.trim().isEmpty ? l10n.contactsUnnamed : contact.name;

/// The day of [at] in the device's time zone as `year.month.day`.
String contactSinceDate(Instant at) {
  final d = DateTime.fromMillisecondsSinceEpoch(at.epochMs);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}.${two(d.month)}.${two(d.day)}';
}

const _avatarFg = [
  IlchonColors.avatar0,
  IlchonColors.avatar1,
  IlchonColors.avatar2,
  IlchonColors.avatar3,
  IlchonColors.avatar4,
  IlchonColors.avatar5,
  IlchonColors.avatar6,
  IlchonColors.avatar7,
  IlchonColors.avatar8,
  IlchonColors.avatar9,
];

/// A round mark with the first letter of the name, its colour taken from the contact's key.
final class ContactAvatar extends StatelessWidget {
  const ContactAvatar({super.key, required this.name, required this.peer, this.size = IlchonSpace.space40});

  final String name;
  final PeerId peer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final color = _avatarFg[peer.hex.codeUnits.fold<int>(0, (a, b) => a + b) % _avatarFg.length];
    final letter = name.trim().isEmpty ? '?' : String.fromCharCode(name.trim().runes.first);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(color: color.withAlpha(0x26), shape: BoxShape.circle),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: Text(letter, style: theme.text.heading4.copyWith(color: color)),
          ),
        ),
      ),
    );
  }
}

/// A small status pill.
final class ContactBadge extends StatelessWidget {
  const ContactBadge({super.key, required this.label, this.warm = false});

  final String label;

  /// Warm (the channel needs attention) or calm.
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: warm ? colors.warningSoft : colors.primarySoft,
        borderRadius: BorderRadius.circular(IlchonRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space8, vertical: IlchonSpace.space4),
        child: Text(label, style: theme.text.caption.copyWith(color: colors.text)),
      ),
    );
  }
}

final class ContactBadges extends StatelessWidget {
  const ContactBadges({super.key, required this.contact});

  final ContactView contact;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (contact.channel == ChannelView.reopening) ContactBadge(label: l10n.contactsBadgeReopening, warm: true),
        if (contact.channel == ChannelView.reopening && contact.restored) const SizedBox(height: IlchonSpace.space4),
        if (contact.restored) ContactBadge(label: l10n.contactsBadgeRestored),
      ],
    );
  }
}
