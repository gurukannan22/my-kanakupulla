import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';

import '../application/device_services.dart';
import 'app_shortcut_channel.dart';
import '../domain/home_board.dart';
import '../domain/ledger.dart';
import 'home_widget_channel.dart' as home;
import '../domain/list_pdf_model.dart';
import '../domain/payment_capture_rules.dart';
import '../domain/planner.dart';
import 'list_pdf.dart';
import 'payment_capture_channel.dart' as capture;
import 'reminders.dart' as reminders;
import 'sms_review.dart';
import 'statement_pdf.dart';
import 'statements.dart';

/// Far more than a lifetime of records.
const _largestBackup = 60000000;

bool _isPdf(Uint8List bytes) =>
    latin1.decode(bytes.take(1024).toList()).contains('%PDF-');

class PlatformDeviceServices implements DeviceServices {
  const PlatformDeviceServices();

  @override
  Future<bool> authenticate(String reason) =>
      LocalAuthentication().authenticate(localizedReason: reason);

  @override
  Future<List<StatementLine>> readSms({required bool askPermission}) async {
    try {
      return await readSmsCandidates(askPermission: askPermission);
    } on PlatformException catch (error) {
      throw ImportUnavailable(permissionDenied: error.code == 'denied');
    }
  }

  @override
  Future<List<CapturedMessage>> drainCapturedMessages() =>
      capture.drainCapturedMessages();

  @override
  Future<String?> takeOpenedCapture() => capture.takeOpenedCapture();

  @override
  Future<({bool amounts, Set<HomeWidget> added, bool canAdd})> widgetState() =>
      home.widgetState();

  @override
  Future<void> setWidgetAmounts(bool show) => home.setWidgetAmounts(show);

  @override
  Future<void> showWidgetBoard(String board) => home.showWidgetBoard(board);

  @override
  Future<void> clearWidgets({bool keepChoice = false}) =>
      home.clearWidgets(keepChoice: keepChoice);

  @override
  Future<List<WidgetTick>> takeWidgetTicks() => home.takeWidgetTicks();

  @override
  Future<WidgetRequest?> takeWidgetRequest() => home.takeWidgetRequest();

  @override
  Future<bool> addWidget(HomeWidget widget) => home.addWidget(widget);

  @override
  Future<AppShortcut?> takeShortcut() => takeOpenedShortcut();

  @override
  Future<Map<String, String>> takeCaptureChoices() =>
      capture.takeCaptureChoices();

  @override
  Future<void> setCaptureHints(CaptureHints hints) =>
      capture.setCaptureHints(hints);

  @override
  Future<void> setCaptureOverApps(bool enabled) =>
      capture.setCaptureOverApps(enabled);

  @override
  Future<bool> openOverlayAccess() => capture.openOverlayAccess();

  @override
  Future<bool> sendTestPrompt() => capture.sendTestPrompt();

  @override
  Future<CaptureAccess> captureAccess() => capture.captureAccess();

  @override
  Future<void> setCaptureEnabled(bool enabled) =>
      capture.setCaptureEnabled(enabled);

  @override
  Future<void> setMailCaptureEnabled(bool enabled) =>
      capture.setMailCaptureEnabled(enabled);

  @override
  Future<bool> openNotificationAccess() => capture.openNotificationAccess();

  @override
  Future<bool> requestCaptureSms() => capture.requestCaptureSms();

  @override
  Future<bool> requestPromptPermission() => capture.requestPromptPermission();

  @override
  Future<bool> openBatterySettings() => capture.openBatterySettings();

  @override
  Future<bool> openAppSettings() => capture.openAppSettings();

  @override
  Future<bool> openAutostartSettings() => capture.openAutostartSettings();

  @override
  Future<PickedStatement?> pickStatement({
    required bool card,
    required AskPassword askPassword,
    required AskColumns askColumns,
  }) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt', 'xls', 'xlsx', 'pdf'],
      );
      if (file == null) return null;
      if ((await file.length() ?? 8000001) > 8000000) {
        throw const FormatException('Choose a file smaller than 8 MB.');
      }
      return await readStatement(
        (name: file.name, bytes: await file.readAsBytes()),
        card: card,
        askPassword: askPassword,
        askColumns: askColumns,
      );
    } on PlatformException catch (error) {
      throw ImportUnavailable(permissionDenied: error.code == 'denied');
    }
  }

  @override
  Future<SharedFile?> takeSharedStatement() => takeSharedFile();

  @override
  Future<PickedStatement?> readStatement(
    SharedFile file, {
    required bool card,
    required AskPassword askPassword,
    required AskColumns askColumns,
  }) async {
    final bytes = file.bytes;
    if (bytes.length > 8000000) {
      throw const FormatException('Choose a file smaller than 8 MB.');
    }
    try {
      ReadStatement read;
      // What is inside decides, because a shared file can have any name.
      if (_isPdf(bytes)) {
        final words = await readStatementPdf(bytes, askPassword: askPassword);
        if (words == null) return null;
        read = await compute(
          (data) => readStatementPages(data.$1, card: data.$2),
          (words, card),
        );
      } else {
        final rows = await compute(readStatementCells, bytes);
        try {
          read = readStatementRows(rows, card: card);
        } on UnknownStatementLayout catch (unknown) {
          final columns = await askColumns(unknown.table);
          if (columns == null) return null;
          read = readStatementRows(rows, card: card, columns: columns);
        }
      }
      return PickedStatement(
        lines: read.lines,
        source: file.name,
        note: read.note,
      );
    } on PlatformException catch (error) {
      throw ImportUnavailable(permissionDenied: error.code == 'denied');
    }
  }

  @override
  Future<bool> exportActivity(Iterable<LedgerTransaction> records) async {
    final uri = await FilePicker.saveFile(
      fileName: 'activity.csv',
      mimeType: 'text/csv',
      bytes: utf8.encode(ledgerCsv(records)),
    );
    return uri != null;
  }

  @override
  Future<bool> saveBackupFile({
    required String fileName,
    required String text,
  }) async =>
      await FilePicker.saveFile(
        fileName: fileName,
        mimeType: 'application/json',
        bytes: utf8.encode(text),
      ) !=
      null;

  @override
  Future<String?> pickBackupFile() async {
    // Any type: file managers do not agree on what a JSON file is.
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    if ((await file.length() ?? _largestBackup) >= _largestBackup) {
      throw const FormatException('Not a backup file');
    }
    // A file that is not text is not a backup either.
    return utf8.decode(await file.readAsBytes());
  }

  @override
  Future<bool> exportSplitListPdf({
    required String fileName,
    required ListPdfReport report,
  }) async {
    final bytes = await buildSplitListPdfBytes(report);
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      mimeType: 'application/pdf',
      bytes: bytes,
    );
    return uri != null;
  }

  @override
  Future<bool> shareSplitListPdf({
    required String fileName,
    required ListPdfReport report,
  }) async {
    final bytes = await buildSplitListPdfBytes(report);
    const channel = MethodChannel('kanakupulla/share');
    try {
      final shared = await channel.invokeMethod<bool>('sharePdf', {
        'fileName': fileName,
        'bytes': bytes,
        'subject': report.title,
      });
      return shared == true;
    } on MissingPluginException {
      final uri = await FilePicker.saveFile(
        fileName: fileName,
        mimeType: 'application/pdf',
        bytes: bytes,
      );
      return uri != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> shareText({
    required String subject,
    required String text,
  }) async {
    const channel = MethodChannel('kanakupulla/share');
    try {
      final shared = await channel.invokeMethod<bool>('shareText', {
        'subject': subject,
        'text': text,
      });
      return shared == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ContactDirectory> readContacts({bool ask = true}) async {
    try {
      const read = PermissionType.read;
      final status = ask
          ? await FlutterContacts.permissions.request(read)
          : await FlutterContacts.permissions.check(read);
      if (status != PermissionStatus.granted &&
          status != PermissionStatus.limited) {
        return (contacts: const <DeviceContact>[], denied: true);
      }
      final raw = await FlutterContacts.getAll(
        properties: {ContactProperty.phone},
      );
      final seen = <String>{};
      final contacts = <DeviceContact>[];
      for (final contact in raw) {
        final name = contact.displayName?.trim() ?? '';
        if (name.isEmpty) continue;
        final orderedPhones = [
          ...contact.phones.where((p) => p.isPrimary == true),
          ...contact.phones.where((p) => p.isPrimary != true),
        ];
        final phone = orderedPhones
            .map((p) => p.number.trim())
            .firstWhere((number) => number.isNotEmpty, orElse: () => '');
        final normalizedPhone = phone.isEmpty ? null : phone;
        final key = '${name.toLowerCase()}|${normalizedPhone ?? ''}';
        if (!seen.add(key)) continue;
        contacts.add((name: name, phone: normalizedPhone));
      }
      contacts.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      return (contacts: contacts, denied: false);
    } catch (_) {
      // No contacts support on this platform: fall back to typing the name.
      return (contacts: const <DeviceContact>[], denied: false);
    }
  }

  @override
  Future<ScannedReceipt?> scanReceipt() async {
    final recognizer = TextRecognizer();
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        imageQuality: 72,
      );
      if (image == null) return null;
      final bytes = await image.readAsBytes();
      if (bytes.length > 1500000) {
        throw const FormatException('Image too large');
      }
      final result = await recognizer.processImage(
        InputImage.fromFilePath(image.path),
      );
      return (bytes: bytes, text: result.text);
    } finally {
      await recognizer.close();
    }
  }

  @override
  Future<bool> scheduleReminder(PlannerItem item) => reminders.remind(item);

  @override
  Future<OpenedReminder?> takeOpenedReminder() =>
      reminders.takeOpenedReminder();

  @override
  Future<void> cancelReminder(PlannerItem item) =>
      reminders.cancelReminder(item);

  @override
  Future<void> syncReminders(List<PlannerItem> items) =>
      reminders.syncReminders(items);
}

/// The phone's maker and model, its Android version and the app's version.
typedef DeviceDetails = ({
  String name,
  String system,
  String app,
  String? phone,
});

Future<DeviceDetails> readDeviceDetails(String owner) async {
  const channel = MethodChannel('kanakupulla/app');
  Future<String> read(String what) async {
    try {
      return (await channel.invokeMethod<String>(what))?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  final name = await read('device');
  return (
    name: name.isEmpty ? 'Phone' : name,
    system: await read('system'),
    app: await read('version'),
    phone: await _phoneKey(owner, await read('phoneId')),
  );
}

Future<String?> _phoneKey(String owner, String id) async {
  final normalized = id.trim().toLowerCase();
  if (normalized.isEmpty || normalized == '9774d56d682e549c') return null;
  final input = utf8.encode(
    jsonEncode(['kanakupulla-phone', owner, normalized]),
  );
  final hash = await Sha256().hash(input);
  return hash.bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
}
