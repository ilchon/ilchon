import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' hide LockState;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../app/qr_encode.dart';
import '../l10n/generated/app_localizations.dart';
import '../lock/unlock_screen.dart';
import '../navigation/history_port.dart';
import '../navigation/ilchon_route_parser.dart';
import '../navigation/ilchon_router_delegate.dart';
import '../navigation/nav_controller.dart';
import '../navigation/screen_table.dart';
import '../room/reference_rates.dart';
import '../room/room_drafts.dart';
import '../setup/setup_flow.dart';
import 'offline_banner.dart';
import 'theme_controller.dart';

/// Reloads once when a vault locks or is wiped, even if the shell has been replaced.
/// The subscription lives with [lock] so the page can clear keys and data read from the vault.
ValueListenable<bool> reloadWhenVaultCloses(LockSession lock, VoidCallback reloadPage) {
  final reloading = ValueNotifier(false);
  var previous = lock.state;
  lock.changes.listen((next) {
    final ended = switch ((previous, next)) {
      (Unlocked(), Locked() || NoVault()) => true,
      (Locked(), NoVault()) => true,
      _ => false,
    };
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
    this.themeController,
    this.locale,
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

  /// The appearance the app draws in, which the settings screen changes. Null starts a light one owned by the shell.
  final IlchonThemeController? themeController;

  /// The language to show; null follows the device and falls back to Korean.
  final Locale? locale;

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
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<SetupFlow>.value(value: widget.flow),
      Provider<LockSession>.value(value: widget.lock),
      Provider<Clock>.value(value: widget.clock),
      if (widget.ratesListenable case final rates?)
        ValueListenableProvider<ReferenceRates>.value(value: rates)
      else
        Provider<ReferenceRates>.value(value: widget.rates),
      Provider<RoomDrafts>(create: (_) => RoomDrafts()),
      ChangeNotifierProvider<PeerFocus>.value(value: _focus),
      ChangeNotifierProvider<IlchonThemeController>.value(value: _themeController),
      if (widget.core case final core?) Provider<IlchonCore>.value(value: core),
      if (widget.qrEncode case final qrEncode?) Provider<QrEncode>.value(value: qrEncode),
    ],
    child: ValueListenableBuilder<IlchonAppearance>(
      valueListenable: _themeController,
      builder: (context, appearance, _) => IlchonApp.router(
        routerDelegate: _delegate,
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: widget.locale,
        themeMode: appearance == IlchonAppearance.dark ? IlchonThemeMode.dark : IlchonThemeMode.light,
        builder: (context, child) {
          final cover = ValueListenableBuilder<bool>(
            valueListenable: widget.reloading,
            child: child,
            builder: (context, reloading, child) => reloading
                ? const _PlainCover()
                : _LockCover(lock: widget.lock, child: child ?? const SizedBox.shrink()),
          );
          final online = widget.online;
          if (online == null) return cover;
          return OfflineLayout(online: online, child: cover);
        },
      ),
    ),
  );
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
              if (cover.data ?? false) const Positioned.fill(child: _PlainCover()),
            ],
          ),
        );
      },
    );
  }
}

/// An opaque blank page in the app's background color.
final class _PlainCover extends StatelessWidget {
  const _PlainCover();

  @override
  Widget build(BuildContext context) =>
      ColoredBox(key: const ValueKey('plain-cover'), color: IlchonTheme.of(context).colors.bg);
}
