library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../app/peer_focus.dart';
import '../app/qr_encode.dart';
import '../board/board_parts.dart' show sideWord;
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
                      if (state is ConnectShowing) ...[
                        Text(l10n.connectLead, style: theme.text.body1.copyWith(color: colors.textDim)),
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

final class _ShowingState extends State<_Showing> {
  final TextEditingController _paste = TextEditingController();
  final FocusNode _pasteFocus = FocusNode();
  final GlobalKey _pasteCard = GlobalKey();
  late final AppLifecycleListener _lifecycle;
  NavController? _navigation;
  bool _leaving = false;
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
      if (result != QrCameraStart.scanning) _releaseCamera();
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

  void _jumpToPaste() {
    final target = _pasteCard.currentContext;
    if (target != null) unawaited(Scrollable.ensureVisible(target, duration: IlchonMotion.durationSlow));
    _pasteFocus.requestFocus();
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

  Widget _cameraControls(IlchonLocalizations l10n, BuildContext context) {
    final theme = IlchonTheme.of(context);
    final phase = widget.camera == null ? _CameraPhase.unavailable : _cameraPhase;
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
        Text(l10n.connectTabScan, style: theme.text.heading4.copyWith(color: theme.colors.text)),
        const SizedBox(height: IlchonSpace.space4),
        Semantics(
          liveRegion: true,
          child: Text(body, style: theme.text.body2.copyWith(color: theme.colors.textDim)),
        ),
        if (active) ...[
          const SizedBox(height: IlchonSpace.space12),
          ClipRRect(
            borderRadius: BorderRadius.circular(IlchonRadius.md),
            child: ColoredBox(
              color: theme.colors.surface2,
              child: SizedBox(height: 180, child: _preview),
            ),
          ),
        ],
        const SizedBox(height: IlchonSpace.space12),
        switch (phase) {
          _CameraPhase.ready => IlchonButton(label: l10n.connectCameraStart, onPressed: _requestCamera),
          _CameraPhase.requesting || _CameraPhase.scanning => IlchonButton(
            label: l10n.connectCameraStop,
            variant: IlchonButtonVariant.secondary,
            onPressed: _stopCamera,
          ),
          _CameraPhase.denied || _CameraPhase.dismissed || _CameraPhase.unavailable when widget.camera != null =>
            IlchonButton(label: l10n.connectRetry, onPressed: _requestCamera),
          _ => const SizedBox.shrink(),
        },
        if (!active && phase != _CameraPhase.submitted)
          IlchonButton(
            label: l10n.connectJumpPaste,
            variant: phase == _CameraPhase.ready ? IlchonButtonVariant.text : IlchonButtonVariant.secondary,
            onPressed: _jumpToPaste,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final view = widget.view;
    final encode = _qrEncode(context);
    final seconds = widget.model.secondsLeft(view);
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
                  Text(l10n.connectScannedHint, style: theme.text.body2.copyWith(color: colors.text)),
                ],
              ),
            ),
          ),
          const SizedBox(height: IlchonSpace.space12),
        ],
        IlchonCard(
          color: colors.homeSurface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.connectTabMine, style: theme.text.heading4.copyWith(color: colors.text)),
              const SizedBox(height: IlchonSpace.space4),
              Text(l10n.connectMineHint, style: theme.text.body2.copyWith(color: colors.textDim)),
              const SizedBox(height: IlchonSpace.space12),
              Center(
                child: encode == null
                    ? Text(view.payload, style: theme.text.body3.copyWith(color: colors.text))
                    : QrView(modules: encode(view.payload), size: 240, semanticLabel: l10n.connectMyQrImageLabel),
              ),
              const SizedBox(height: IlchonSpace.space8),
              Center(child: ContactBadge(label: l10n.connectRotatesIn(seconds))),
              const SizedBox(height: IlchonSpace.space8),
              IlchonButton(label: l10n.connectCopy, variant: IlchonButtonVariant.secondary, onPressed: _copy),
            ],
          ),
        ),
        if (!view.scanned) ...[
          const SizedBox(height: IlchonSpace.space12),
          IlchonCard(color: colors.homeSurface, child: _cameraControls(l10n, context)),
        ],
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
                minLines: 2,
                maxLines: 3,
              ),
              const SizedBox(height: IlchonSpace.space4),
              Text(l10n.connectPasteHelper, style: theme.text.body3.copyWith(color: colors.textDim)),
              const SizedBox(height: IlchonSpace.space12),
              IlchonButton(label: l10n.connectPasteSubmit, onPressed: _submit),
            ],
          ),
        ),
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
          Text(l10n.connectNameHelper, style: theme.text.body3.copyWith(color: theme.colors.textDim)),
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
    final summary = '${sideWord(l10n, offer.side)}${l10n.roomSep}${formatMoney(offer.amount.minor, offer.currency)}';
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
                Text(l10n.connectShareOfferHelp, style: theme.text.body3.copyWith(color: colors.textDim)),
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
