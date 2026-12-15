import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' hide LockState;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../app/qr_encode.dart';
import '../lock/unlock_screen.dart';
import '../room/reference_rates.dart';
import '../room/room_drafts.dart';
import '../settings/backup_file_port.dart';
import '../setup/setup_flow.dart';
import 'offline_banner.dart';
import 'theme_controller.dart';

/// Reports whether transitioning from [previous] to [next] closed or wiped an open vault.
bool isVaultCloseTransition(LockState previous, LockState next) => switch ((previous, next)) {
  (Unlocked(), Locked() || NoVault()) => true,
  (Locked(), NoVault()) => true,
  _ => false,
};

/// Installs the providers shared by standalone and embedded Ilchon shells.
final class IlchonShellProviders extends StatelessWidget {
  const IlchonShellProviders({
    super.key,
    required this.flow,
    required this.lock,
    required this.clock,
    required this.rates,
    required this.focus,
    required this.themeController,
    required this.child,
    this.ratesListenable,
    this.onRefreshRates,
    this.core,
    this.qrEncode,
    this.backupFileTransfer,
  });

  final SetupFlow flow;
  final LockSession lock;
  final Clock clock;
  final ReferenceRates rates;
  final ValueListenable<ReferenceRates>? ratesListenable;
  final VoidCallback? onRefreshRates;
  final PeerFocus focus;
  final IlchonThemeController themeController;
  final IlchonCore? core;
  final QrEncode? qrEncode;
  final BackupFileTransfer? backupFileTransfer;
  final Widget child;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<SetupFlow>.value(value: flow),
      Provider<LockSession>.value(value: lock),
      Provider<Clock>.value(value: clock),
      if (ratesListenable case final liveRates?)
        ValueListenableProvider<ReferenceRates>.value(value: liveRates)
      else
        Provider<ReferenceRates>.value(value: rates),
      if (onRefreshRates case final refresh?) Provider<RateRefreshAction>.value(value: RateRefreshAction(refresh)),
      Provider<RoomDrafts>(create: (_) => RoomDrafts()),
      ChangeNotifierProvider<PeerFocus>.value(value: focus),
      ChangeNotifierProvider<IlchonThemeController>.value(value: themeController),
      if (core case final core?) Provider<IlchonCore>.value(value: core),
      if (qrEncode case final qrEncode?) Provider<QrEncode>.value(value: qrEncode),
      if (backupFileTransfer case final transfer?) Provider<BackupFileTransfer>.value(value: transfer),
    ],
    child: child,
  );
}

/// Applies the closing/reloading blank cover, vault lock cover, and offline strip over [child].
final class IlchonCoverLayer extends StatelessWidget {
  const IlchonCoverLayer({super.key, required this.lock, required this.child, this.closing, this.online});

  final LockSession lock;
  final ValueListenable<bool>? closing;
  final ValueListenable<bool>? online;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cover = switch (closing) {
      final closing? => ValueListenableBuilder<bool>(
        valueListenable: closing,
        child: child,
        builder: (context, isClosing, inner) =>
            isClosing ? const PlainCover() : _LockCover(lock: lock, child: inner ?? const SizedBox.shrink()),
      ),
      null => _LockCover(lock: lock, child: child),
    };
    final online = this.online;
    if (online == null) return cover;
    return OfflineLayout(online: online, child: cover);
  }
}

/// What stands over the router while the vault is closed or covered.
///
/// It has its own Navigator, apart from the router's, because the unlock screen opens dialogs
/// imperatively and the router's Navigator refuses that.
final class _LockCover extends StatelessWidget {
  const _LockCover({required this.lock, required this.child});

  final LockSession lock;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<LockState>(
      stream: lock.changes,
      initialData: lock.state,
      builder: (context, snapshot) {
        if (snapshot.data is Locked) {
          // The screens under the cover are not built while it is up, so nothing of an unlocked vault stays on screen.
          return Navigator(
            pages: [
              ScreenPage<void>(
                key: const ValueKey('lock-cover'),
                closeLabel: '',
                showCloseRow: false,
                child: const UnlockScreen(),
              ),
            ],
            onDidRemovePage: (_) {},
          );
        }
        return StreamBuilder<bool>(
          stream: lock.coverChanges,
          initialData: lock.covered,
          builder: (context, cover) => Stack(
            fit: StackFit.passthrough,
            children: [
              child,
              if (cover.data ?? false) const Positioned.fill(child: PlainCover()),
            ],
          ),
        );
      },
    );
  }
}

/// An opaque blank page in the app's background color.
final class PlainCover extends StatelessWidget {
  const PlainCover({super.key});

  @override
  Widget build(BuildContext context) =>
      ColoredBox(key: const ValueKey('plain-cover'), color: IlchonTheme.of(context).colors.bg);
}
