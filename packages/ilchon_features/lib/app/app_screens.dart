import '../board/audience_sheet.dart';
import '../board/offer_sheet.dart';
import '../board/withdraw_dialog.dart';
import '../connect/connect_screen.dart';
import '../connect/qr_camera.dart';
import '../contacts/contact_sheet.dart';
import '../contacts/delete_contact_dialog.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../navigation/screen_table.dart';
import '../room/done_sheet.dart';
import '../room/receive_sheet.dart';
import '../room/room_screen.dart';
import '../room/room_view_models.dart' show OpenLink, PaymentLauncher;
import '../settings/legal_sheet.dart';
import '../settings/reset_dialog.dart';
import '../settings/settings_tab.dart';
import '../settings/theme_sheet.dart';
import '../settings/words_sheet.dart';
import '../setup/setup_screens.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import 'root_tabs.dart';

/// Every screen of the app, sending its navigation through [dispatch].
ScreenTable appScreens(
  NavDispatch dispatch, {
  OpenLink? openLink,
  PaymentLauncher? launchPayment,
  QrCamera? qrCamera,
}) => ScreenTable(
  root: (context, tab) => RootTabs(
    tab: tab,
    dispatch: dispatch,
    child: tab == NavTab.settings ? SettingsTab(dispatch: dispatch) : null,
  ),
  ownAppBarLayers: const {
    LayerKind.setupWords,
    LayerKind.setupRestore,
    LayerKind.setupLock,
    LayerKind.settings,
    LayerKind.connect,
    LayerKind.room,
  },
  layers: {
    LayerKind.setupStart: (context) => StartScreen(dispatch: dispatch),
    LayerKind.setupWords: (context) => SetupWordsScreen(dispatch: dispatch),
    LayerKind.setupRestore: (context) => SetupRestoreScreen(dispatch: dispatch),
    LayerKind.setupLock: (context) => SetupLockScreen(dispatch: dispatch),
    LayerKind.room: (context) => RoomScreen(dispatch: dispatch, openLink: openLink, launchPayment: launchPayment),
    LayerKind.connect: (context) => ConnectScreen(dispatch: dispatch, camera: qrCamera),
    LayerKind.offerSheet: (context) => OfferSheet(dispatch: dispatch),
    LayerKind.audienceSheet: (context) => AudienceSheet(dispatch: dispatch),
    LayerKind.contactSheet: (context) => ContactSheet(dispatch: dispatch),
    LayerKind.receiveSheet: (context) => ReceiveSheet(dispatch: dispatch),
    LayerKind.doneSheet: (context) => DoneSheet(dispatch: dispatch),
    LayerKind.withdrawDialog: (context) => WithdrawDialog(dispatch: dispatch),
    LayerKind.deleteContactDialog: (context) => DeleteContactDialog(dispatch: dispatch),
    LayerKind.wordsSheet: (context) => WordsSheet(dispatch: dispatch),
    LayerKind.confirmDialog: (context) => ResetDialog(dispatch: dispatch),
    LayerKind.settings: (context) =>
        SettingsTab(dispatch: dispatch, onBack: () => dispatch(const Close(LayerKind.settings))),
    LayerKind.themeSheet: (context) => ThemeSheet(dispatch: dispatch),
    LayerKind.legalSheet: (context) => LegalNoticeSheet(dispatch: dispatch),
  },
);
