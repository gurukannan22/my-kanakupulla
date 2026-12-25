import 'dart:typed_data';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statement_pdf.dart';
import 'package:finance_app/data/statements.dart';

import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _table = UnknownStatement(
  headerRow: 0,
  labels: ['Tarikh', 'Vivaram', 'Selavu'],
  samples: ['03/11/2026', 'TEA', '20.00'],
);

class _Device implements DeviceServices {
  bool? card;
  final passwords = <String?>[];
  StatementColumns? columns;
  bool askForColumns = false;
  ImportUnavailable? failure;

  @override
  Future<List<StatementLine>> readSms({required bool askPermission}) async {
    if (failure case final error?) throw error;
    return [];
  }

  @override
  Future<PickedStatement?> pickStatement({
    required bool card,
    required AskPassword askPassword,
    required AskColumns askColumns,
  }) async {
    if (failure case final error?) throw error;
    this.card = card;
    if (askForColumns) {
      columns = await askColumns(_table);
      if (columns == null) return null;
    } else {
      passwords.add(await askPassword(wrong: false));
      passwords.add(await askPassword(wrong: true));
    }
    return PickedStatement(
      lines: [StatementLine('k', DateTime(2026, 11, 3), 'TEA', -2000)],
      source: 'nov.pdf',
      note: 'Compare each amount.',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppController app;
  late _Device device;

  setUp(() {
    kUseGoogleFonts = false;
    app = decodeBook(null, 'Fixture');
    device = _Device();
  });

  Future<void> open(
    WidgetTester tester, {
    double text = 1,
    bool dark = false,
    bool sms = false,
  }) {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(app.dispose);
    return tester.pumpWidget(
      ProviderScope(
        overrides: [deviceServicesProvider.overrideWithValue(device)],
        child: BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(dark ? Brightness.dark : Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(text)),
              child: child!,
            ),
            home: ImportReview(sms: sms),
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('SMS review offers help only for a refused permission', (
    tester,
  ) async {
    device.failure = const ImportUnavailable(permissionDenied: true);
    await open(tester, sms: true);
    final scan = find.text('Allow and scan messages');
    final help = find.widgetWithText(TextButton, 'Help');
    await tap(tester, scan);
    expect(find.textContaining('SMS access declined.'), findsOneWidget);
    await tap(tester, help);
    expect(find.widgetWithText(FilledButton, 'Open App info'), findsOneWidget);
    await tap(tester, find.text('Not now'));

    device.failure = const ImportUnavailable();
    await tap(tester, scan);
    expect(find.text('This import is unavailable on this device.'), findsOne);
    expect(help, findsNothing);
  });

  testWidgets('a refused statement import has no SMS access help', (
    tester,
  ) async {
    device.failure = const ImportUnavailable(permissionDenied: true);
    await open(tester);
    await tap(tester, find.widgetWithText(FilledButton, 'Choose statement'));
    expect(find.text('This import is unavailable on this device.'), findsOne);
    expect(find.widgetWithText(TextButton, 'Help'), findsNothing);
  });

  testWidgets('asks for the password again and shows what to check', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.widgetWithText(FilledButton, 'Choose statement'));
    expect(find.text('This PDF has a password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'one');
    await tap(tester, find.text('Open PDF'));
    expect(find.text("That password didn't open the PDF"), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'two');
    await tap(tester, find.text('Open PDF'));
    expect(device.passwords, ['one', 'two']);
    expect(device.card, isFalse);
    expect(find.text('Compare each amount.'), findsOneWidget);
    expect(find.text('TEA'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('columns can be named at 200% text, dark: $dark', (
      tester,
    ) async {
      device.askForColumns = true;
      await open(tester, text: 2, dark: dark);
      await tap(tester, find.widgetWithText(FilledButton, 'Choose statement'));
      expect(find.text('Name the columns'), findsOneWidget);
      await tap(tester, find.text('Read statement'));
      expect(find.text('Choose the date and description'), findsOneWidget);

      Future<void> choose(String field, String column) async {
        await tap(
          tester,
          find.byWidgetPredicate(
            (w) => w is SheetSelectField<int> && w.labelText == field,
          ),
        );
        await tap(tester, find.text(column).last);
      }

      await choose('Date', 'Tarikh');
      await choose('Description', 'Vivaram');
      await tap(tester, find.text('Read statement'));
      expect(find.text('Choose where the amounts are'), findsOneWidget);
      await choose('Money out (debit)', 'Vivaram');
      await tap(tester, find.text('Read statement'));
      expect(find.text('Choose each column once'), findsOneWidget);
      await choose('Money out (debit)', 'Selavu');
      await tap(tester, find.text('Read statement'));
      final columns = device.columns!;
      expect(
        [columns.date, columns.description, columns.moneyOut, columns.amount],
        [0, 1, 2, null],
      );
      expect(tester.takeException(), isNull);
    });
  }

  test('a locked PDF opens with the second password', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('kanakupulla/pdf');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if ((call.arguments as Map)['password'] != 'right') {
        throw PlatformException(code: 'password');
      }
      final texts = ['01/11/26', '02/11/26', '1.00', '2.00', '3.00', '4.00'];
      return {
        'texts': texts,
        'places': Float64List.fromList([
          for (var i = 0; i < texts.length; i++) ...[1.0, i * 50.0, 40, 90, 8],
        ]),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final asked = <bool>[];
    final words = await readStatementPdf(
      Uint8List(1),
      askPassword: ({required wrong}) async {
        asked.add(wrong);
        return wrong ? 'right' : 'wrong';
      },
    );
    expect(asked, [false, true]);
    expect(words, hasLength(6));
    expect(words!.last.left, 250);
    expect(
      await readStatementPdf(
        Uint8List(1),
        askPassword: ({required wrong}) async => null,
      ),
      isNull,
    );
  });
}
