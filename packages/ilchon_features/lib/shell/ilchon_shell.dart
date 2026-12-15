import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' hide LockState;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../app/peer_focus.dart';
import '../app/qr_encode.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/history_port.dart';
import '../navigation/ilchon_route_parser.dart';
import '../navigation/ilchon_router_delegate.dart';
import '../navigation/nav_controller.dart';
import '../navigation/screen_table.dart';
import '../room/reference_rates.dart';
import '../settings/backup_file_port.dart';
import '../setup/setup_flow.dart';
import 'shell_layers.dart';
import 'theme_controller.dart';

/// Reloads once when a vault locks or is wiped, even if the shell has been replaced.
/// The subscription lives with [lock] so the page can clear keys and data read from the vault.
ValueListenable<bool> reloadWhenVaultCloses(LockSession lock, VoidCallback reloadPage) {
  final reloading = ValueNotifier(false);
  var previous = lock.state;
  lock.changes.listen((next) {
    final ended = isVaultCloseTransition(previous, next);
    previous = next;
    if (!ended || reloading.value) return;
    reloading.value = true;
    reloadPage();
  });
  return reloading;
}

/// The root widget of the app: installs the providers the screens read, the router and the lock cover.
///
/// The composition root builds the adapters and hands the finished objects in here, so it needs
/// neither `provider` nor `ilchon_design`.
final class IlchonShell extends StatefulWidget {
  const IlchonShell({
    super.key,
    required this.flow,
    required this.lock,
    required this.clock,
    required this.controller,
    required this.screens,
    required this.history,
    required this.reloading,
    this.core,
    this.qrEncode,
    this.online,
    this.rates = const ReferenceRates.none(),
    this.ratesListenable,
    this.onRefreshRates,
    this.themeController,
    this.locale,
    this.backupFileTransfer,
  });

  final SetupFlow flow;
  final LockSession lock;
  final Clock clock;
  final NavController controller;
  final ScreenTable screens;
  final HistoryPort history;

  /// Whether the page is being reloaded after the vault locks or is wiped.
  final ValueListenable<bool> reloading;

  /// The core the screens past setup read. Null while no core is built for this kind of build.
  final IlchonCore? core;

  /// Draws QR codes for the connect screen.
  final QrEncode? qrEncode;

  /// Whether the browser is online. Null when the build does not watch it; the offline notice shows while false.
  final ValueListenable<bool>? online;

  /// The prices the request sheet turns an amount of money into satoshis with.
  final ReferenceRates rates;

  /// When available, live prices take precedence over [rates].
  final ValueListenable<ReferenceRates>? ratesListenable;

  /// Optional trigger to retry or refresh live exchange rates.
  final VoidCallback? onRefreshRates;

  /// The appearance the app draws in, which the settings screen changes. Null starts a light one owned by the shell.
  final IlchonThemeController? themeController;

  /// The language to show; null follows the device and falls back to Korean.
  final Locale? locale;

  /// Platform adapter for optional encrypted backup file export/import, or null when unsupported.
  final BackupFileTransfer? backupFileTransfer;

  @override
  State<IlchonShell> createState() => _IlchonShellState();
}

final class _IlchonShellState extends State<IlchonShell> {
  late final IlchonRouterDelegate _delegate = IlchonRouterDelegate(
    controller: widget.controller,
    screens: widget.screens,
    history: widget.history,
  );
  final PeerFocus _focus = PeerFocus();
  IlchonThemeController? _ownedTheme;

  IlchonThemeController get _themeController => widget.themeController ?? (_ownedTheme ??= IlchonThemeController());

  @override
  void dispose() {
    _delegate.dispose();
    _focus.dispose();
    _ownedTheme?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IlchonShellProviders(
    flow: widget.flow,
    lock: widget.lock,
    clock: widget.clock,
    rates: widget.rates,
    ratesListenable: widget.ratesListenable,
    onRefreshRates: widget.onRefreshRates,
    focus: _focus,
    themeController: _themeController,
    core: widget.core,
    qrEncode: widget.qrEncode,
    backupFileTransfer: widget.backupFileTransfer,
    child: ValueListenableBuilder<IlchonAppearance>(
      valueListenable: _themeController,
      builder: (context, appearance, _) => IlchonApp.router(
        routerDelegate: _delegate,
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: IlchonLocalizations.localizationsDelegates,
        supportedLocales: IlchonLocalizations.supportedLocales,
        locale: widget.locale,
        themeMode: appearance == IlchonAppearance.dark ? IlchonThemeMode.dark : IlchonThemeMode.light,
        builder: (context, child) => IlchonCoverLayer(
          lock: widget.lock,
          closing: widget.reloading,
          online: widget.online,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
}
