import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' hide LockState;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../app/peer_focus.dart';
import '../app/qr_encode.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/embedded_history.dart';
import '../navigation/history_port.dart';
import '../navigation/ilchon_router_delegate.dart';
import '../navigation/nav_controller.dart';
import '../navigation/screen_table.dart';
import '../room/reference_rates.dart';
import '../setup/setup_flow.dart';
import 'shell_layers.dart';
import 'theme_controller.dart';

/// Covers the UI with a blank surface while [onClosed] disposes in-memory vault/core state after
/// the vault locks or is wiped, then reveals the locked or setup screen without reloading the process.
final class VaultCloseGuard extends ValueNotifier<bool> {
  VaultCloseGuard(LockSession lock, Future<void> Function(LockState next) onClosed)
    : _onClosed = onClosed,
      super(false) {
    _previous = lock.state;
    _subscription = lock.changes.listen(_handleChange);
  }

  final Future<void> Function(LockState next) _onClosed;
  late LockState _previous;
  late final StreamSubscription<LockState> _subscription;
  int _generation = 0;
  bool _disposed = false;

  void _handleChange(LockState next) {
    final ended = isVaultCloseTransition(_previous, next);
    _previous = next;
    if (!ended || _disposed) return;
    final token = ++_generation;
    value = true;
    unawaited(
      Future<void>.sync(() => _onClosed(next)).then<void>(
        (_) {
          if (_disposed || _generation != token) return;
          value = false;
        },
        onError: (Object _, StackTrace _) {
          // Leave the blank cover up when cleanup fails so stale UI is never revealed.
        },
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}

/// Host-embeddable Ilchon subtree that provides providers, scoped theme/l10n, lock cover, and a nested
/// [Navigator] without creating a second [MaterialApp] or touching browser history.
final class IlchonEmbeddedFlow extends StatefulWidget {
  const IlchonEmbeddedFlow({
    super.key,
    required this.flow,
    required this.lock,
    required this.clock,
    required this.controller,
    required this.screens,
    required this.history,
    this.closing,
    this.core,
    this.qrEncode,
    this.online,
    this.rates = const ReferenceRates.none(),
    this.ratesListenable,
    this.themeController,
    this.locale,
    this.onExitHost,
  });

  final SetupFlow flow;
  final LockSession lock;
  final Clock clock;
  final NavController controller;
  final ScreenTable screens;
  final HistoryPort history;

  /// Whether the shell is hiding behind a blank cover while closing or disposing vault state.
  final ValueListenable<bool>? closing;
  final IlchonCore? core;
  final QrEncode? qrEncode;
  final ValueListenable<bool>? online;
  final ReferenceRates rates;
  final ValueListenable<ReferenceRates>? ratesListenable;
  final IlchonThemeController? themeController;
  final Locale? locale;

  /// Called when a host back-button press occurs while Ilchon has no open internal layers.
  final VoidCallback? onExitHost;

  @override
  State<IlchonEmbeddedFlow> createState() => _IlchonEmbeddedFlowState();
}

final class _IlchonEmbeddedFlowState extends State<IlchonEmbeddedFlow> {
  late IlchonRouterDelegate _delegate = _createDelegate();
  final PeerFocus _focus = PeerFocus();
  IlchonThemeController? _ownedTheme;
  bool _wiredHistory = false;

  IlchonThemeController get _themeController => widget.themeController ?? (_ownedTheme ??= IlchonThemeController());

  IlchonRouterDelegate _createDelegate() =>
      IlchonRouterDelegate(controller: widget.controller, screens: widget.screens, history: widget.history);

  @override
  void initState() {
    super.initState();
    _wireHistory();
  }

  void _wireHistory() {
    final history = widget.history;
    if (history is InMemoryHistoryPort && history.onPop == null) {
      history.onPop = (serial, token) => widget.controller.onPopState(serial: serial, token: token);
      _wiredHistory = true;
    }
  }

  void _unwireHistory(HistoryPort history) {
    if (_wiredHistory && history is InMemoryHistoryPort) {
      history.onPop = null;
    }
    _wiredHistory = false;
  }

  @override
  void didUpdateWidget(IlchonEmbeddedFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.history, widget.history) || !identical(oldWidget.controller, widget.controller)) {
      _unwireHistory(oldWidget.history);
      _wireHistory();
    }
    if (!identical(oldWidget.controller, widget.controller) ||
        !identical(oldWidget.screens, widget.screens) ||
        !identical(oldWidget.history, widget.history)) {
      _delegate.dispose();
      _delegate = _createDelegate();
    }
  }

  @override
  void dispose() {
    _unwireHistory(widget.history);
    _delegate.dispose();
    _focus.dispose();
    _ownedTheme?.dispose();
    super.dispose();
  }

  Future<bool> _handleBackPressed() async {
    if (widget.controller.handleBack()) return true;
    widget.onExitHost?.call();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final routerChild = ListenableBuilder(listenable: _delegate, builder: (context, _) => _delegate.build(context));
    final covered = IlchonCoverLayer(
      lock: widget.lock,
      closing: widget.closing,
      online: widget.online,
      child: routerChild,
    );
    final hasDispatcher = Router.maybeOf(context)?.backButtonDispatcher != null;
    final body = hasDispatcher ? BackButtonListener(onBackButtonPressed: _handleBackPressed, child: covered) : covered;
    return IlchonShellProviders(
      flow: widget.flow,
      lock: widget.lock,
      clock: widget.clock,
      rates: widget.rates,
      ratesListenable: widget.ratesListenable,
      focus: _focus,
      themeController: _themeController,
      core: widget.core,
      qrEncode: widget.qrEncode,
      child: ValueListenableBuilder<IlchonAppearance>(
        valueListenable: _themeController,
        builder: (context, appearance, _) => IlchonScope(
          localizationsDelegates: IlchonLocalizations.localizationsDelegates,
          supportedLocales: IlchonLocalizations.supportedLocales,
          locale: widget.locale,
          themeMode: appearance == IlchonAppearance.dark ? IlchonThemeMode.dark : IlchonThemeMode.light,
          child: body,
        ),
      ),
    );
  }
}
