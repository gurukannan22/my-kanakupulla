import 'dart:typed_data';

import '../domain/home_board.dart';
import '../domain/ledger.dart';
import '../domain/list_pdf_model.dart';
import '../domain/money_message.dart';
import '../domain/payment_capture_rules.dart';
import '../domain/planner.dart';
import '../domain/statement_columns.dart';
import '../domain/statement_line.dart';

/// A read statement file. [note] says what to check before adding its rows.
class PickedStatement {
  const PickedStatement({required this.lines, required this.source, this.note});
  final List<StatementLine> lines;
  final String source;
  final String? note;
}

/// A statement shared to the app from a mail, chat or file app.
typedef SharedFile = ({String name, Uint8List bytes});

/// Asks for a PDF's password. [wrong] is true after a password that failed.
typedef AskPassword = Future<String?> Function({required bool wrong});

/// Asks which column is which. Null when the owner gives up.
typedef AskColumns = Future<StatementColumns?> Function(UnknownStatement table);

typedef DeviceContact = ({String name, String? phone});
typedef ContactDirectory = ({List<DeviceContact> contacts, bool denied});
typedef ScannedReceipt = ({Uint8List bytes, String text});

/// One allow-listed bank SMS or payment-app notification waiting on the
/// device. Its text stays on the device. [key] names the native payment
/// prompt it raised, if any.
typedef CapturedMessage = ({
  String key,
  CaptureSource source,
  String sender,
  String text,
  DateTime receivedAt,
  bool possibleDuplicate,
});

/// The phone's Autostart switch (Xiaomi, Oppo, Vivo, Realme, Huawei). While
/// it is off, Android drops SMS and payment-app alerts for a closed app.
enum AutostartState {
  /// The phone has no such switch.
  none,

  /// The phone has one, but its setting cannot be read.
  unknown,
  off,
  on,
}

/// Whether payment capture is on and which device access it has: bank SMS
/// ([sms]), payment-app alerts ([notifications]), the pop-up itself
/// ([prompts]), freedom from battery limits ([battery]) and [autostart].
/// [overApps] is the owner's choice to show a card over other apps, and
/// [overAppsAllowed] whether Android lets the app do so.
typedef CaptureAccess = ({
  bool enabled,
  bool mail,
  bool sms,
  bool notifications,
  bool prompts,
  bool battery,
  AutostartState autostart,
  bool overApps,
  bool overAppsAllowed,
});

const noCaptureAccess = (
  enabled: false,
  mail: false,
  sms: false,
  notifications: false,
  prompts: false,
  battery: false,
  autostart: AutostartState.none,
  overApps: false,
  overAppsAllowed: false,
);

class ImportUnavailable implements Exception {
  const ImportUnavailable({this.permissionDenied = false});

  final bool permissionDenied;
}

/// What a shortcut on the app icon opens. The names are also in
/// `AppShortcuts.kt`.
enum AppShortcut { expense, income, transfer, shopping }

/// A payment reminder that was tapped: which payment, the date it is about and
/// whether Paid was pressed.
typedef OpenedReminder = ({String id, DateTime on, bool pay});

abstract interface class DeviceServices {
  Future<bool> authenticate(String reason);
  Future<List<StatementLine>> readSms({required bool askPermission});

  /// Which home screen widgets are on the phone, whether they may show amounts
  /// and whether the app can offer to add one.
  Future<({bool amounts, Set<HomeWidget> added, bool canAdd})> widgetState();

  /// Lets the widgets show amounts. Kept on this phone only.
  Future<void> setWidgetAmounts(bool show);

  /// Draws the widgets from a board made by `homeBoard`.
  Future<void> showWidgetBoard(String board);

  /// Empties the widgets. [keepChoice] keeps the answer about amounts.
  Future<void> clearWidgets({bool keepChoice = false});

  /// Shopping items ticked on a widget since the last call.
  Future<List<WidgetTick>> takeWidgetTicks();

  /// What was tapped on a widget to open the app, once.
  Future<WidgetRequest?> takeWidgetRequest();

  /// Asks Android to put a widget on the home screen. False when it can't.
  Future<bool> addWidget(HomeWidget widget);

  /// Lets the owner pick a statement and reads it on the device. [card] is for
  /// a credit card account, whose statement lists spending without a sign.
  Future<PickedStatement?> pickStatement({
    required bool card,
    required AskPassword askPassword,
    required AskColumns askColumns,
  });

  /// Reads a file that was shared to the app, the same way as a picked one.
  Future<PickedStatement?> readStatement(
    SharedFile file, {
    required bool card,
    required AskPassword askPassword,
    required AskColumns askColumns,
  });

  /// The statement shared to the app, once. Throws [ImportUnavailable] when the
  /// other app no longer lets it be read.
  Future<SharedFile?> takeSharedStatement();
  Future<bool> exportActivity(Iterable<LedgerTransaction> records);

  /// Saves a backup file where the owner chooses. False when they cancel.
  Future<bool> saveBackupFile({required String fileName, required String text});

  /// The text of a file the owner picks, or null when they cancel.
  Future<String?> pickBackupFile();
  Future<bool> exportSplitListPdf({
    required String fileName,
    required ListPdfReport report,
  });
  Future<bool> shareSplitListPdf({
    required String fileName,
    required ListPdfReport report,
  });
  Future<bool> shareText({required String subject, required String text});

  /// The phone's contacts, which stay on it. With [ask] off, Android's
  /// question is not shown and contacts count as denied until allowed.
  Future<ContactDirectory> readContacts({bool ask = true});
  Future<ScannedReceipt?> scanReceipt();
  Future<bool> scheduleReminder(PlannerItem item);
  Future<void> cancelReminder(PlannerItem item);

  /// Puts back the reminders of [items] without asking for permission.
  Future<void> syncReminders(List<PlannerItem> items);

  /// The payment reminder that opened the app, once.
  Future<OpenedReminder?> takeOpenedReminder();

  /// Takes the payment messages that arrived while the app was closed.
  /// Returns an empty list when capture is unavailable.
  Future<List<CapturedMessage>> drainCapturedMessages();

  /// The key of the payment prompt whose Add details opened the app, once.
  Future<String?> takeOpenedCapture();

  /// The icon shortcut that opened the app, once.
  Future<AppShortcut?> takeShortcut();

  /// Categories picked on payment prompts since the last call, by prompt key.
  Future<Map<String, String>> takeCaptureChoices();

  /// Gives the prompt what it needs to suggest a category. Android keeps it
  /// only while capture is on.
  Future<void> setCaptureHints(CaptureHints hints);
  Future<CaptureAccess> captureAccess();

  /// Also shows a small card over other apps after a payment.
  Future<void> setCaptureOverApps(bool enabled);

  /// Opens Android's "Display over other apps" setting.
  Future<bool> openOverlayAccess();

  /// Shows a sample prompt in five seconds. It never adds a payment.
  Future<bool> sendTestPrompt();
  Future<void> setCaptureEnabled(bool enabled);

  /// Also reads bank payment mail from the mail app's notifications.
  Future<void> setMailCaptureEnabled(bool enabled);

  /// Opens the system screen that grants notification access.
  Future<bool> openNotificationAccess();

  /// Asks Android for RECEIVE_SMS. Returns whether it is granted.
  Future<bool> requestCaptureSms();

  /// Asks Android to allow the app's notifications. Returns whether allowed.
  Future<bool> requestPromptPermission();

  /// Opens the battery optimisation list, or the app's settings.
  Future<bool> openBatterySettings();

  /// Opens the app's system settings, e.g. after a permission was refused.
  Future<bool> openAppSettings();

  /// Opens the phone's Autostart list, else the app's settings.
  Future<bool> openAutostartSettings();
}

abstract interface class BankLogoSource {
  bool hasLogo(String slug);
  Uint8List? peek(String slug);
  Future<Uint8List?> load(String slug);
}
