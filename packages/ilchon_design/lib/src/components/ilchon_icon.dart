library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// The icons the first screens need; features pick one by name instead of importing material icons.
enum IlchonIconKind {
  back(Icons.arrow_back),
  close(Icons.close),
  copy(Icons.content_copy),
  check(Icons.check),
  warning(Icons.warning_amber_rounded),
  eye(Icons.visibility_outlined),
  eyeOff(Icons.visibility_off_outlined),
  lock(Icons.lock_outline),
  settings(Icons.settings_outlined),
  add(Icons.add),
  qr(Icons.qr_code_2),
  scan(Icons.qr_code_scanner),
  chevronRight(Icons.chevron_right),
  unlock(Icons.lock_open_outlined),
  key(Icons.key_outlined),
  theme(Icons.palette_outlined),
  sun(Icons.light_mode_outlined),
  moon(Icons.dark_mode_outlined),
  backspace(Icons.backspace_outlined),
  send(Icons.arrow_upward),
  lightning(Icons.bolt),
  wallet(Icons.account_balance_wallet_outlined),
  person(Icons.person_outline),
  personAdd(Icons.person_add_outlined),
  swap(Icons.swap_horiz),
  chat(Icons.chat_bubble_outline),
  refresh(Icons.refresh),
  delete(Icons.delete_outline);

  const IlchonIconKind(this.data);

  final IconData data;
}

/// Decorative unless [semanticLabel] is set.
final class IlchonIcon extends StatelessWidget {
  const IlchonIcon(this.kind, {super.key, this.semanticLabel, this.size = IlchonSpace.space24, this.color});

  final IlchonIconKind kind;
  final String? semanticLabel;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Icon(kind.data, size: size, color: color ?? IlchonTheme.of(context).colors.text, semanticLabel: semanticLabel);
}
