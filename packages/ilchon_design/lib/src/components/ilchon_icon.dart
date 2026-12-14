library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// The icons the first screens need; features pick one by name instead of importing material icons.
enum IlchonIconKind {
  back(Icons.arrow_back_rounded),
  close(Icons.close_rounded),
  copy(Icons.content_copy_rounded),
  check(Icons.check_rounded),
  warning(Icons.warning_amber_rounded),
  eye(Icons.visibility_outlined),
  eyeOff(Icons.visibility_off_outlined),
  lock(Icons.lock_outline_rounded),
  settings(Icons.settings_outlined),
  add(Icons.add_rounded),
  qr(Icons.qr_code_2_rounded),
  scan(Icons.qr_code_scanner_rounded),
  chevronRight(Icons.chevron_right_rounded),
  unlock(Icons.lock_open_rounded),
  key(Icons.key_rounded),
  theme(Icons.palette_outlined),
  sun(Icons.light_mode_rounded),
  moon(Icons.dark_mode_rounded),
  backspace(Icons.backspace_outlined),
  send(Icons.arrow_upward_rounded),
  lightning(Icons.bolt_rounded),
  wallet(Icons.account_balance_wallet_outlined),
  person(Icons.person_outline_rounded),
  personAdd(Icons.person_add_outlined),
  swap(Icons.swap_horiz_rounded),
  chat(Icons.chat_bubble_outline_rounded),
  refresh(Icons.refresh_rounded),
  delete(Icons.delete_outline_rounded),
  download(Icons.download_rounded),
  upload(Icons.upload_rounded),
  shieldCheck(Icons.verified_user_rounded);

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
