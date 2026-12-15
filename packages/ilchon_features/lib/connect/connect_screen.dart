library;

import 'dart:async';
import 'dart:math' show pi;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../app/qr_encode.dart';
import '../board/board_parts.dart' show formatOfferAmount, sideWord;
import '../contacts/contact_parts.dart';
import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_controller.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'connect_view_model.dart';
import 'qr_camera.dart';
import 'qr_view.dart';

/// The mutual-QR connect screen. Opening it starts connecting; leaving it cancels.
final class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key, required this.dispatch, this.camera});

  final NavDispatch dispatch;
  final QrCamera? camera;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => ConnectViewModel(
      core: context.read<IlchonCore>(),
      focus: context.read<PeerFocus>(),
      dispatch: dispatch,
      clock: context.read<Clock>(),
    ),
    child: _ConnectView(camera: camera),
  );
}

QrEncode? _qrEncode(BuildContext context) {
  try {
    return context.read<QrEncode>();
  } on ProviderNotFoundException {
    return null;
  }
}

String _failureText(IlchonLocalizations l10n, ConnectFailure reason) => switch (reason) {
  ConnectFailure.expired => l10n.connectErrExpired,
  ConnectFailure.invalid => l10n.connectErrInvalid,
  ConnectFailure.self => l10n.connectErrSelf,
  ConnectFailure.timeout => l10n.connectErrTimeout,
  ConnectFailure.network => l10n.connectErrNetwork,
  ConnectFailure.peerNewer => l10n.connectErrPeerNewer,
};

final class _ConnectView extends StatelessWidget {
  const _ConnectView({required this.camera});

  final QrCamera? camera;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final model = context.watch<ConnectViewModel>();
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final state = model.state;
    return ColoredBox(
      color: colors.homeBg,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IlchonAppBar(
                title: l10n.connectTitle,
                onBack: model.close,
                backLabel: l10n.lockBack,
                backgroundColor: colors.homeBg,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(IlchonSpace.space20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state is ConnectShowing || state is ConnectLinking) ...[
                        IlchonText(l10n.connectLead, style: theme.text.body1.copyWith(color: colors.textDim)),
                        const SizedBox(height: IlchonSpace.space16),
                        _StepsCard(
                          step1: state is ConnectShowing && !state.scanned ? _StepStatus.todo : _StepStatus.waiting,
                          step2: state is ConnectShowing && !state.scanned ? _StepStatus.todo : _StepStatus.done,
                        ),
                        const SizedBox(height: IlchonSpace.space20),
                      ],
                      switch (state) {
                        ConnectIdle() => _Busy(label: l10n.connectPreparing),
                        ConnectShowing() => _Showing(view: state, model: model, camera: camera),
                        ConnectLinking(:final waitingPeer) =>
                          waitingPeer
                              ? _Notice(
                                  title: l10n.connectWaitingPeer,
                                  body: l10n.connectWaitingPeerBody,
                                  action: IlchonButton(
                                    label: l10n.connectClose,
                                    variant: IlchonButtonVariant.secondary,
                                    onPressed: model.close,
                                  ),
                                )
                              : _Busy(label: l10n.connectLinking, body: l10n.connectLinkingBody),
                        ConnectDone(:final contact) when model.canRename => _NamedDone(contact: contact, model: model),
                        ConnectDone(:final contact) => _Notice(
                          title: l10n.connectDoneTitle,
                          body: l10n.connectDoneBody,
                          contact: contact,
                          extra: model.activeOffer == null ? null : _ShareOffer(contact: contact, model: model),
                          action: IlchonButton(label: l10n.contactsOpenRoom, onPressed: () => model.openRoom(contact)),
                          secondary: IlchonButton(
                            label: l10n.connectClose,
                            variant: IlchonButtonVariant.secondary,
                            onPressed: model.close,
                          ),
                        ),
                        ConnectAlready(:final contact) => _Notice(
                          title: l10n.connectAlreadyTitle,
                          body: l10n.connectAlreadyBody,
                          contact: contact,
                          action: IlchonButton(label: l10n.contactsOpenRoom, onPressed: () => model.openRoom(contact)),
                          secondary: IlchonButton(
                            label: l10n.connectGoMine,
                            variant: IlchonButtonVariant.secondary,
                            onPressed: model.retry,
                          ),
                          tertiary: IlchonButton(
                            label: l10n.connectClose,
                            variant: IlchonButtonVariant.text,
                            onPressed: model.close,
                          ),
                        ),
                        ConnectFailed(:final reason) => _Notice(
                          title: l10n.connectFailedTitle,
                          body: _failureText(l10n, reason),
                          danger: true,
                          action: IlchonButton(label: l10n.connectRetry, onPressed: model.retry),
                        ),
                      },
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _Busy extends StatelessWidget {
  const _Busy({required this.label, this.body});

  final String label;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final body = this.body;
    return Column(
      children: [
        const SizedBox(height: IlchonSpace.space32),
        const IlchonSpinner(size: IlchonSpace.space32),
        const SizedBox(height: IlchonSpace.space16),
        Semantics(
          liveRegion: true,
          child: Text(label, style: theme.text.heading4.copyWith(color: theme.colors.text)),
        ),
        if (body != null) ...[
          const SizedBox(height: IlchonSpace.space8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.text.body2.copyWith(color: theme.colors.textDim),
          ),
        ],
      ],
    );
  }
}

final class _Showing extends StatefulWidget {
  const _Showing({required this.view, required this.model, required this.camera});

  final ConnectShowing view;
  final ConnectViewModel model;
  final QrCamera? camera;

  @override
  State<_Showing> createState() => _ShowingState();
}

enum _CameraPhase { ready, requesting, scanning, denied, dismissed, unavailable, insecure, submitted }

enum _ConnectTab { mine, scan }

final class _ShowingState extends State<_Showing> {
  final TextEditingController _paste = TextEditingController();
  final FocusNode _pasteFocus = FocusNode();
  final GlobalKey _pasteCard = GlobalKey();
  late final AppLifecycleListener _lifecycle;
  NavController? _navigation;
  bool _leaving = false;
  _ConnectTab _tab = _ConnectTab.mine;
  bool _pasteOpen = false;
  _CameraPhase _cameraPhase = _CameraPhase.ready;
  Object? _cameraAttempt;
  Widget? _preview;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _stopCamera);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final navigation = context.read<NavController?>();
    if (_navigation == navigation) return;
    _navigation?.removeListener(_onNavigationChanged);
    _navigation = navigation;
    navigation?.addListener(_onNavigationChanged);
    _onNavigationChanged();
  }

  void _onNavigationChanged() {
    final state = _navigation?.state;
    if (state == null) return;
    if (!state.layers.contains(LayerKind.connect) || (state.awaitingPop && state.layers.last == LayerKind.connect)) {
      _leaving = true;
      _stopCamera();
    }
  }

  @override
  void didUpdateWidget(_Showing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.view.scanned && !oldWidget.view.scanned) {
      _releaseCamera();
      _cameraPhase = _CameraPhase.ready;
      _tab = _ConnectTab.mine;
    }
  }

  @override
  void dispose() {
    _navigation?.removeListener(_onNavigationChanged);
    _lifecycle.dispose();
    _releaseCamera();
    _pasteFocus.dispose();
    _paste.dispose();
    super.dispose();
  }

  void _selectTab(_ConnectTab next) {
    if (_tab == next || _leaving || _cameraPhase == _CameraPhase.submitted) return;
    setState(() {
      _tab = next;
      if (next == _ConnectTab.mine) {
        _releaseCamera();
        _cameraPhase = _CameraPhase.ready;
      } else if (widget.camera == null) {
        _pasteOpen = true;
      }
    });
    if (next == _ConnectTab.scan) {
      _requestCamera();
    }
  }

  void _requestCamera() {
    final camera = widget.camera;
    if (camera == null || _cameraAttempt != null || _leaving) return;
    final attempt = Object();
    void start() => unawaited(_startCamera(camera, attempt));
    final preview = camera.preview(start);
    setState(() {
      _cameraAttempt = attempt;
      _preview = preview == null ? null : KeyedSubtree(key: ObjectKey(attempt), child: preview);
      _cameraPhase = _CameraPhase.requesting;
    });
    if (preview == null) start();
  }

  Future<void> _startCamera(QrCamera camera, Object attempt) async {
    if (_cameraAttempt != attempt) return;
    final result = await camera.start((text) {
      if (_cameraAttempt != attempt || text.isEmpty) return;
      setState(() {
        _releaseCamera();
        _cameraPhase = _CameraPhase.submitted;
      });
      unawaited(widget.model.submitCameraScan(text));
    });
    if (_cameraAttempt != attempt) return;
    setState(() {
      if (result != QrCameraStart.scanning) {
        _releaseCamera();
        _pasteOpen = true;
      }
      _cameraPhase = switch (result) {
        QrCameraStart.scanning => _CameraPhase.scanning,
        QrCameraStart.denied => _CameraPhase.denied,
        QrCameraStart.dismissed => _CameraPhase.dismissed,
        QrCameraStart.unavailable => _CameraPhase.unavailable,
        QrCameraStart.insecure => _CameraPhase.insecure,
      };
    });
  }

  void _releaseCamera() {
    if (_cameraAttempt == null) return;
    _cameraAttempt = null;
    _preview = null;
    widget.camera?.stop();
  }

  void _stopCamera() {
    if (_cameraAttempt == null) return;
    setState(() {
      _releaseCamera();
      _cameraPhase = _CameraPhase.ready;
    });
  }

  Future<void> _copy() async {
    final l10n = IlchonLocalizations.of(context)!;
    var ok = true;
    try {
      await Clipboard.setData(ClipboardData(text: widget.view.payload));
    } on PlatformException {
      ok = false;
    }
    if (!mounted) return;
    showIlchonToast(
      context,
      ok ? l10n.connectCopied : l10n.connectCopyFailed,
      level: ok ? CoconutToastLevel.success : CoconutToastLevel.error,
      showIcon: true,
    );
  }

  void _openPaste() {
    if (_leaving || _cameraPhase == _CameraPhase.submitted) return;
    setState(() => _pasteOpen = true);
    _focusAndRevealPaste();
  }

  void _focusAndRevealPaste() {
    void revealCard() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pasteOpen) return;
        final target = _pasteCard.currentContext;
        if (target != null) {
          unawaited(Scrollable.ensureVisible(target, alignment: 1, duration: IlchonMotion.durationSlow));
        }
      });
    }

    if (_pasteFocus.context != null) {
      _pasteFocus.requestFocus();
      revealCard();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pasteOpen) return;
      _pasteFocus.requestFocus();
      revealCard();
    });
  }

  void _togglePaste({required bool keepOpen}) {
    if (_leaving || _cameraPhase == _CameraPhase.submitted) return;
    if (_pasteOpen && !keepOpen) {
      setState(() => _pasteOpen = false);
      return;
    }
    _openPaste();
  }

  Future<void> _submit() async {
    final text = _paste.text;
    if (text.trim().isEmpty) {
      showIlchonToast(
        context,
        IlchonLocalizations.of(context)!.connectPasteEmpty,
        level: CoconutToastLevel.warning,
        showIcon: true,
      );
      return;
    }
    _stopCamera();
    _paste.clear();
    await widget.model.submitPaste(text);
  }

  Widget _mineTab(IlchonLocalizations l10n, BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final view = widget.view;
    final encode = _qrEncode(context);
    final seconds = widget.model.secondsLeft(view);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IlchonText(
          l10n.connectMineHint,
          textAlign: TextAlign.center,
          style: theme.text.body2.copyWith(color: colors.textDim),
        ),
        const SizedBox(height: IlchonSpace.space16),
        Center(
          child: encode == null
              ? Text(view.payload, style: theme.text.body3.copyWith(color: colors.text))
              : QrView(modules: encode(view.payload), size: 240, semanticLabel: l10n.connectMyQrImageLabel),
        ),
        const SizedBox(height: IlchonSpace.space20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _CountdownRing(seconds: seconds),
            const SizedBox(width: IlchonSpace.space12),
            Flexible(
              child: Text(l10n.connectRotatesIn(seconds), style: theme.text.body2.copyWith(color: colors.textDim)),
            ),
          ],
        ),
        const SizedBox(height: IlchonSpace.space16),
        CoconutCopyTextContainer(
          text: l10n.connectCopy,
          copyText: view.payload,
          textAlign: TextAlign.center,
          backgroundColor: colors.homeSurface,
          borderRadius: IlchonRadius.md,
          padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
          textStyle: theme.text.body2.copyWith(color: colors.text, fontWeight: theme.typography.weightBold),
          semanticLabel: l10n.connectCopy,
          onCopy: (_) => _copy(),
        ),
      ],
    );
  }

  Widget _scanTab(IlchonLocalizations l10n, BuildContext context, _CameraPhase phase) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final active = phase == _CameraPhase.requesting || phase == _CameraPhase.scanning;
    final body = switch (phase) {
      _CameraPhase.ready => l10n.connectCameraIntro,
      _CameraPhase.requesting => l10n.connectCameraRequest,
      _CameraPhase.scanning => l10n.connectScanHint,
      _CameraPhase.denied => l10n.connectCameraSettings,
      _CameraPhase.dismissed => l10n.connectCamDismissed,
      _CameraPhase.unavailable => l10n.connectCamUnavailable,
      _CameraPhase.insecure => l10n.connectCamHttps,
      _CameraPhase.submitted => l10n.connectPreparing,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(IlchonRadius.lg),
            child: AspectRatio(
              aspectRatio: 1,
              child: ColoredBox(
                color: colors.surface2,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ?_preview,
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _ScanReticlePainter(
                          backdropColor: colors.backdrop,
                          frameColor: colors.primary,
                          gridColor: IlchonColors.bg.withValues(alpha: IlchonOpacity.disabled),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: IlchonSpace.space12),
        ],
        Semantics(
          liveRegion: true,
          child: IlchonText(
            body,
            textAlign: TextAlign.center,
            style: theme.text.body2.copyWith(color: colors.textDim),
          ),
        ),
        const SizedBox(height: IlchonSpace.space12),
        switch (phase) {
          _CameraPhase.ready => IlchonButton(label: l10n.connectCameraStart, onPressed: _requestCamera),
          _CameraPhase.requesting || _CameraPhase.scanning => Center(
            child: IlchonButton(
              label: l10n.connectCameraStop,
              variant: IlchonButtonVariant.secondary,
              expand: false,
              onPressed: _stopCamera,
            ),
          ),
          _CameraPhase.denied || _CameraPhase.dismissed || _CameraPhase.unavailable when widget.camera != null =>
            IlchonButton(label: l10n.connectRetry, onPressed: _requestCamera),
          _ => const SizedBox.shrink(),
        },
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final view = widget.view;
    final phase = widget.camera == null ? _CameraPhase.unavailable : _cameraPhase;
    final cameraFailed =
        _tab == _ConnectTab.scan &&
        (phase == _CameraPhase.denied ||
            phase == _CameraPhase.dismissed ||
            phase == _CameraPhase.unavailable ||
            phase == _CameraPhase.insecure);
    final showScan = !view.scanned && _tab == _ConnectTab.scan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (view.scanned) ...[
          IlchonCard(
            color: colors.primarySoft,
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.connectScanDone, style: theme.text.heading4.copyWith(color: colors.text)),
                  const SizedBox(height: IlchonSpace.space4),
                  IlchonText(l10n.connectScannedHint, style: theme.text.body2.copyWith(color: colors.text)),
                ],
              ),
            ),
          ),
          const SizedBox(height: IlchonSpace.space16),
        ] else ...[
          Semantics(
            label: l10n.connectViewLabel,
            container: true,
            child: IlchonSegmentedControl<_ConnectTab>(
              segments: [
                IlchonSegment(value: _ConnectTab.mine, label: l10n.connectTabMine),
                IlchonSegment(value: _ConnectTab.scan, label: l10n.connectTabScan),
              ],
              selected: _tab,
              onChanged: _selectTab,
            ),
          ),
          const SizedBox(height: IlchonSpace.space20),
        ],
        if (showScan) _scanTab(l10n, context, phase) else _mineTab(l10n, context),
        const SizedBox(height: IlchonSpace.space20),
        ColoredBox(
          color: colors.divider,
          child: const SizedBox(height: IlchonStroke.regular),
        ),
        const SizedBox(height: IlchonSpace.space16),
        IlchonText(l10n.connectNoCamera, style: theme.text.body3.copyWith(color: colors.textFaint)),
        const SizedBox(height: IlchonSpace.space8),
        IlchonButton(
          label: l10n.connectJumpPaste,
          variant: IlchonButtonVariant.secondary,
          onPressed: () => _togglePaste(keepOpen: cameraFailed),
        ),
        if (_pasteOpen) ...[
          const SizedBox(height: IlchonSpace.space12),
          IlchonCard(
            key: _pasteCard,
            color: colors.homeSurface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IlchonTextField(
                  label: l10n.connectPasteLabel,
                  controller: _paste,
                  focusNode: _pasteFocus,
                  hintText: l10n.connectPastePlaceholder,
                  minLines: 3,
                  maxLines: 3,
                  // Reserve enough bottom scroll padding for the helper text, submit button, and card margin.
                  scrollPadding: const EdgeInsets.fromLTRB(
                    IlchonSpace.space20,
                    IlchonSpace.space20,
                    IlchonSpace.space20,
                    IlchonSize.controlLg + IlchonSpace.space40 * 3,
                  ),
                ),
                const SizedBox(height: IlchonSpace.space4),
                IlchonText(l10n.connectPasteHelper, style: theme.text.body3.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space12),
                IlchonButton(label: l10n.connectPasteSubmit, onPressed: _submit),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

final class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    required this.body,
    this.action,
    this.secondary,
    this.tertiary,
    this.contact,
    this.extra,
    this.danger = false,
  });

  final String title;
  final String body;
  final ContactView? contact;
  final Widget? action;
  final Widget? secondary;
  final Widget? tertiary;
  final Widget? extra;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final contact = this.contact;
    final action = this.action;
    final secondary = this.secondary;
    final tertiary = this.tertiary;
    final extra = this.extra;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: IlchonSpace.space16),
        Semantics(
          liveRegion: true,
          child: CoconutFadeInAnimation(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: theme.text.heading3.copyWith(color: danger ? colors.dangerText : colors.text),
            ),
          ),
        ),
        if (contact != null) ...[
          const SizedBox(height: IlchonSpace.space16),
          Center(
            child: CoconutZoomInAnimation(
              child: ContactAvatar(name: contact.name, peer: contact.peer, size: IlchonSpace.space64),
            ),
          ),
          const SizedBox(height: IlchonSpace.space8),
          Text(
            contactDisplayName(l10n, contact),
            textAlign: TextAlign.center,
            style: theme.text.heading4.copyWith(color: colors.text),
          ),
        ],
        const SizedBox(height: IlchonSpace.space8),
        CoconutFadeInAnimation(
          child: Text(
            body,
            textAlign: TextAlign.center,
            style: theme.text.body1.copyWith(color: danger ? colors.dangerText : colors.textDim),
          ),
        ),
        if (extra != null) ...[const SizedBox(height: IlchonSpace.space20), extra],
        if (action != null) ...[const SizedBox(height: IlchonSpace.space24), action],
        if (secondary != null) ...[const SizedBox(height: IlchonSpace.space8), secondary],
        if (tertiary != null) ...[const SizedBox(height: IlchonSpace.space8), tertiary],
      ],
    );
  }
}

final class _NamedDone extends StatefulWidget {
  const _NamedDone({required this.contact, required this.model});

  final ContactView contact;
  final ConnectViewModel model;

  @override
  State<_NamedDone> createState() => _NamedDoneState();
}

final class _NamedDoneState extends State<_NamedDone> {
  late final TextEditingController _name = TextEditingController(text: widget.contact.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final model = widget.model;
    return _Notice(
      title: l10n.connectDoneTitle,
      body: l10n.connectDoneBody,
      contact: widget.contact,
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IlchonTextField(
            label: l10n.connectNameLabel,
            controller: _name,
            hintText: l10n.connectNamePlaceholder,
            errorText: model.saveFailed
                ? (model.roomBlocked ? l10n.connectNameSaveFailed : l10n.connectSaveFailed)
                : null,
          ),
          const SizedBox(height: IlchonSpace.space4),
          IlchonText(l10n.connectNameHelper, style: theme.text.body3.copyWith(color: theme.colors.textDim)),
          if (model.activeOffer != null) ...[
            const SizedBox(height: IlchonSpace.space16),
            _ShareOffer(contact: widget.contact, model: model),
          ],
        ],
      ),
      action: IlchonButton(
        label: l10n.contactsOpenRoom,
        loading: model.saving,
        onPressed: () => model.openRoom(widget.contact, name: _name.text),
      ),
      secondary: IlchonButton(
        label: l10n.connectSaveAndClose,
        variant: IlchonButtonVariant.secondary,
        loading: model.saving,
        onPressed: () => model.saveNameAndClose(widget.contact, _name.text),
      ),
    );
  }
}

/// Sends the offer I have posted now to the new contact, off until I turn it on.
final class _ShareOffer extends StatelessWidget {
  const _ShareOffer({required this.contact, required this.model});

  final ContactView contact;
  final ConnectViewModel model;

  Future<void> _set(BuildContext context, bool share) async {
    final failed = IlchonLocalizations.of(context)!.contactsAudienceFailed;
    final ok = await model.setShareOffer(contact.peer, share);
    if (!ok && context.mounted) {
      showIlchonToast(context, failed, level: CoconutToastLevel.error, showIcon: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final offer = model.activeOffer?.offer;
    if (offer == null) return const SizedBox.shrink();
    final on = model.shareOfferWith(contact.peer);
    final summary =
        '${sideWord(l10n, offer.side)}${l10n.roomSep}${formatOfferAmount(offer.amount, offer.currency, offer.unit)}';
    return IlchonCard(
      color: colors.homeSurface,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.connectShareOfferTitle, style: theme.text.heading4.copyWith(color: colors.text)),
                const SizedBox(height: IlchonSpace.space4),
                IlchonText(l10n.connectShareOfferHelp, style: theme.text.body3.copyWith(color: colors.textDim)),
                const SizedBox(height: IlchonSpace.space4),
                Text(summary, style: theme.text.body1Numeric.copyWith(color: colors.text)),
              ],
            ),
          ),
          const SizedBox(width: IlchonSpace.space12),
          IlchonToggle(
            value: on,
            label: l10n.connectShareOfferTitle,
            onChanged: (next) => unawaited(_set(context, next)),
          ),
        ],
      ),
    );
  }
}

enum _StepStatus { todo, waiting, done }

final class _StepsCard extends StatelessWidget {
  const _StepsCard({required this.step1, required this.step2});

  final _StepStatus step1;
  final _StepStatus step2;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final colors = IlchonTheme.of(context).colors;
    return IlchonCard(
      color: colors.surface2,
      borderRadius: IlchonRadius.lg,
      padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StepRow(number: '1', label: l10n.connectStep1, status: step1),
          const SizedBox(height: IlchonSpace.space8),
          ColoredBox(
            color: colors.divider,
            child: const SizedBox(height: IlchonStroke.regular),
          ),
          const SizedBox(height: IlchonSpace.space8),
          _StepRow(number: '2', label: l10n.connectStep2, status: step2),
        ],
      ),
    );
  }
}

final class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.label, required this.status});

  final String number;
  final String label;
  final _StepStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final (statusText, statusColor, circleFill, circleBorder, numberColor) = switch (status) {
      _StepStatus.todo => (l10n.connectStepTodo, colors.textFaint, null, colors.borderStrong, colors.textDim),
      _StepStatus.waiting => (
        l10n.connectStepWaiting,
        colors.warning,
        colors.warningSoft,
        colors.warning,
        colors.warning,
      ),
      _StepStatus.done => (l10n.connectStepDone, colors.success, colors.successSoft, colors.success, colors.success),
    };
    return MergeSemantics(
      child: Row(
        children: [
          Container(
            width: IlchonSpace.space24,
            height: IlchonSpace.space24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: circleFill,
              border: Border.all(color: circleBorder, width: IlchonStroke.strong),
            ),
            child: status == _StepStatus.done
                ? IlchonIcon(IlchonIconKind.check, size: IlchonSpace.space12, color: colors.success)
                : Text(
                    number,
                    style: theme.text.body3Numeric.copyWith(
                      fontWeight: theme.typography.weightBold,
                      color: numberColor,
                    ),
                  ),
          ),
          const SizedBox(width: IlchonSpace.space12),
          Expanded(
            child: Text(label, style: theme.text.body1.copyWith(color: colors.text)),
          ),
          const SizedBox(width: IlchonSpace.space8),
          Text(
            statusText,
            style: theme.text.body2.copyWith(
              color: statusColor,
              fontWeight: status == _StepStatus.todo ? theme.typography.weightRegular : theme.typography.weightBold,
            ),
          ),
        ],
      ),
    );
  }
}

final class _CountdownRing extends StatelessWidget {
  const _CountdownRing({required this.seconds});

  final int seconds;

  static const double _periodSeconds = 30;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final progress = (seconds / _periodSeconds).clamp(0.0, 1.0);
    return ExcludeSemantics(
      child: SizedBox(
        width: IlchonSpace.space40,
        height: IlchonSpace.space40,
        child: CustomPaint(
          painter: _CountdownRingPainter(
            progress: progress,
            trackColor: colors.borderSubtle,
            activeColor: colors.accent,
          ),
          child: Center(
            child: Text(
              '$seconds',
              style: theme.text.body2Numeric.copyWith(fontWeight: theme.typography.weightBold, color: colors.text),
            ),
          ),
        ),
      ),
    );
  }
}

final class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({required this.progress, required this.trackColor, required this.activeColor});

  final double progress;
  final Color trackColor;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = IlchonStroke.strong + IlchonStroke.regular;
    final inset = stroke / 2;
    final rect = Rect.fromLTWH(inset, inset, size.width - stroke, size.height - stroke);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = trackColor;
    canvas.drawOval(rect, trackPaint);

    if (progress <= 0) return;
    final activePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = activeColor;
    const startAngle = -pi / 2;
    final sweepAngle = 2 * pi * progress;
    canvas.drawArc(rect, startAngle, sweepAngle, false, activePaint);
  }

  @override
  bool shouldRepaint(_CountdownRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.activeColor != activeColor;
}

final class _ScanReticlePainter extends CustomPainter {
  const _ScanReticlePainter({required this.backdropColor, required this.frameColor, required this.gridColor});

  static const double _insetRatio = 0.14;
  static const double _gridStepOne = 1 / 3;
  static const double _gridStepTwo = 2 / 3;

  final Color backdropColor;
  final Color frameColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = size.shortestSide;
    if (shortest <= 0) return;
    final inset = shortest * _insetRatio;
    final boxSize = shortest - inset * 2;
    final left = (size.width - boxSize) / 2;
    final top = (size.height - boxSize) / 2;
    final boxRect = Rect.fromLTWH(left, top, boxSize, boxSize);
    final rrect = RRect.fromRectAndRadius(boxRect, const Radius.circular(IlchonRadius.md));

    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(mask, Paint()..color = backdropColor);

    final x1 = left + boxSize * _gridStepOne;
    final x2 = left + boxSize * _gridStepTwo;
    final y1 = top + boxSize * _gridStepOne;
    final y2 = top + boxSize * _gridStepTwo;
    final bottom = top + boxSize;
    final right = left + boxSize;

    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = IlchonStroke.regular
      ..color = gridColor;

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawLine(Offset(x1, top), Offset(x1, bottom), gridPaint);
    canvas.drawLine(Offset(x2, top), Offset(x2, bottom), gridPaint);
    canvas.drawLine(Offset(left, y1), Offset(right, y1), gridPaint);
    canvas.drawLine(Offset(left, y2), Offset(right, y2), gridPaint);
    canvas.restore();

    final framePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = IlchonStroke.strong
      ..color = frameColor;
    canvas.drawRRect(rrect, framePaint);
  }

  @override
  bool shouldRepaint(_ScanReticlePainter oldDelegate) =>
      oldDelegate.backdropColor != backdropColor ||
      oldDelegate.frameColor != frameColor ||
      oldDelegate.gridColor != gridColor;
}
