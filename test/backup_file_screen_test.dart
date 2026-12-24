import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/book_transfer.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/backup_file/backup_file_screen.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_cloud.dart';

class _Device implements DeviceServices {
  String? saved, picked;

  @override
  Future<bool> saveBackupFile({
    required String fileName,
    required String text,
  }) async {
    saved = '$fileName|$text';
    return true;
  }

  @override
  Future<String?> pickBackupFile() async => picked;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transfer implements BookTransfer {
  _Transfer(this.app);
  final AppController app;
  bool hasOld = false;
  int added = 0;

  OtherBook get _book => OtherBook(
    accounts: 1,
    records: 12,
    add: () async {
      added++;
      hasOld = false;
      app.transferChanged();
    },
  );

  @override
  bool leftOut = false;
  @override
  OtherBook? get beforeSignIn => hasOld ? _book : null;
  @override
  Future<void> leaveOut() async {
    leftOut = true;
    app.transferChanged();
  }

  @override
  Future<String> backupFile({String password = ''}) async => 'file:$password';
  @override
  Future<OtherBook> openFile(String text, {String password = ''}) async {
    if (text == 'bad') throw const FormatException();
    if (password.isEmpty) throw const BackupLocked();
    if (password != 'right') throw const BackupLocked(wrong: true);
    return _book;
  }
}

void main() {
  late AppController app;
  late _Device device;
  late _Transfer transfer;

  setUp(() {
    kUseGoogleFonts = false;
    app = decodeBook(null, 'Fixture');
    device = _Device();
    app.transfer = transfer = _Transfer(app);
  });
  tearDown(() => app.dispose());

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        overrides: [deviceServicesProvider.overrideWithValue(device)],
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('saves a file with an optional password', (tester) async {
    await show(tester, const BackupFileScreen());
    await tap(tester, 'Save a backup file');
    await tester.enterText(find.byType(TextField), 'word');
    await tap(tester, 'Save');
    expect(device.saved, startsWith('kanakupulla-20'));
    expect(device.saved, endsWith('.json|file:word'));
    expect(find.text('Backup file saved.'), findsOneWidget);
  });

  testWidgets('asks again after a wrong password, then before adding', (
    tester,
  ) async {
    device.picked = 'locked';
    await show(tester, const BackupFileScreen());
    await tap(tester, 'Add records from a file');
    await tester.enterText(find.byType(TextField), 'wrong');
    await tap(tester, 'Open');
    expect(find.textContaining('didn\'t open the file'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'right');
    await tap(tester, 'Open');
    expect(find.textContaining('12 records and 1 account'), findsOneWidget);
    expect(transfer.added, 0);
    await tap(tester, 'Add');
    expect(transfer.added, 1);
  });

  testWidgets('says when a file is not a backup', (tester) async {
    device.picked = 'bad';
    await show(tester, const BackupFileScreen());
    await tap(tester, 'Add records from a file');
    expect(find.textContaining('isn\'t a Kanakupulla backup'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home offers earlier records until they are added', (
    tester,
  ) async {
    transfer.hasOld = true;
    await show(tester, HomeScreen(onTab: (_) {}, onAdd: () {}));
    await tap(tester, 'Add your earlier records');
    await tap(tester, 'Leave out');
    expect(find.text('Add your earlier records'), findsNothing);
    expect(transfer.added, 0);

    await show(tester, const BackupFileScreen());
    await tap(tester, 'Records from before you signed in');
    await tap(tester, 'Add');
    expect(transfer.added, 1);
    expect(find.text('Records from before you signed in'), findsNothing);
  });

  testWidgets('Home warns once changes have waited for a day', (tester) async {
    final cloud = FakeCloud();
    var now = DateTime(2026, 12, 24, 9);
    final backup = app.cloudBackup = CloudBackup(
      copy: FakeCloudCopy(cloud, app),
      memory: FakeBackupMemory(),
      book: app,
      now: () => now,
    );
    await backup.bookSaved(app.durableRevision);
    cloud.offline = true;
    app.toggleBalance();
    now = now.add(const Duration(hours: 2));
    await backup.bookSaved(app.durableRevision);
    expect(backup.late, isFalse);

    now = now.add(const Duration(days: 1));
    await show(tester, HomeScreen(onTab: (_) {}, onAdd: () {}));
    expect(find.text('Not backed up yet'), findsOneWidget);
    cloud.offline = false;
    await tap(tester, 'Not backed up yet');
    expect(find.text('Not backed up yet'), findsNothing);
  });
}
