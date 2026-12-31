import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/quick_fill.dart';
import 'package:finance_app/domain/record_search.dart';
import 'package:finance_app/domain/statement_line.dart';
import 'package:finance_app/domain/statistics_period.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/tx_row.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/transactions/transactions_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.now();

/// This month and never at midnight, whatever day the test runs.
final _at = DateTime(_now.year, _now.month, 1, 13, 24);

const _bank = LedgerAccount(
  id: 'bank',
  name: 'HDFC Bank',
  kind: AccountKind.asset,
  ownerId: 'me',
  openingPaise: 5000000,
);

LedgerTransaction _record(
  String id, {
  String title = 'Coffee with Athirah',
  String? payee,
  String category = 'Dining out',
  TransactionKind kind = TransactionKind.expense,
  DateTime? date,
  int paise = 25000,
  Visibility visibility = Visibility.private,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: title,
  payee: payee,
  date: date ?? _at,
  kind: kind,
  category: category,
  accountLabel: 'HDFC Bank',
  status: RecordStatus.verified,
  visibility: visibility,
  postings: switch (kind) {
    TransactionKind.income => [
      Posting('bank', paise),
      Posting('income', -paise),
    ],
    TransactionKind.transfer => [
      Posting('bank', -paise),
      Posting('fund', paise),
    ],
    _ => [Posting('bank', -paise), Posting('expense', paise)],
  },
);

LedgerTransaction _valuation() => LedgerTransaction(
  id: 'value-1',
  workspaceId: 'me',
  title: 'Fund value',
  date: _at,
  kind: TransactionKind.transfer,
  category: 'Valuation adjustment',
  postings: const [Posting('fund', 90000), Posting('equity', -90000)],
);

AppController _book(List<LedgerTransaction> records) {
  final app = decodeBook(null, 'Fixture')
    ..addAccount(_bank)
    ..addAccount(
      const LedgerAccount(
        id: 'fund',
        name: 'Index fund',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'invest',
      ),
    );
  addTearDown(app.dispose);
  for (final t in records) {
    app.addTransaction(t, categoryChosen: true);
  }
  return app;
}

const _frame = ValueKey('frame');

Future<void> _open(
  WidgetTester tester,
  AppController app,
  Widget page, {
  Size size = const Size(390, 844),
  double scale = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: BookScope(
        controller: app,
        child: MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: buildTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: page,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Saves a picture when KANAKUPULLA_QA_IMAGES names a folder.
Future<void> _capture(WidgetTester tester, String name) async {
  final path = Platform.environment['KANAKUPULLA_QA_IMAGES'];
  if (path == null) return;
  await tester.runAsync(() async {
    final image = await tester
        .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
        .toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$path/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    kUseGoogleFonts = false;
    final fonts = Platform.environment['KANAKUPULLA_QA_FONTS'];
    if (fonts == null) return;
    Future<ByteData> read(String path) async =>
        File(path).readAsBytesSync().buffer.asByteData();
    final text = FontLoader('HankenGrotesk');
    for (final weight in [400, 500, 600, 700, 800]) {
      text.addFont(read('assets/fonts/HankenGrotesk-$weight.ttf'));
    }
    await text.load();
    await (FontLoader(
      K.fontFallback.first,
    )..addFont(read('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(read('$fonts/MaterialIcons-Regular.otf'))).load();
  });

  test('a note is never read as the payee', () {
    final typed = _record('u1');
    expect(typed.note, 'Coffee with Athirah');
    expect(typed.payeeName, '');
    // Saved without a note, a record is titled after its payee or category.
    expect(_record('u2', title: 'Cafe', payee: 'Cafe').note, '');
    expect(_record('u3', title: 'dining out').note, '');

    final span = StatSpan(DateTime(_at.year, _at.month), _at);
    final entries = cashEntries([
      typed,
      _record('u4', payee: 'Starbucks', paise: 40000),
    ]);
    expect(
      [
        for (final g in groupStats(entries, span, span, by: StatGroup.payee))
          (g.name, g.amount),
      ],
      [('Starbucks', 40000), ('', 25000)],
    );
  });

  test('imports keep the payee, also those from before it had a field', () {
    final line = StatementLine('key', _at, 'SWIGGY', -20000);
    final fresh = line.entry('me', _bank, 'Statement');
    expect((fresh.payeeName, fresh.note), ('SWIGGY', ''));
    final older = _record('import-bank-key', title: 'SWIGGY');
    expect((older.payeeName, older.note), ('SWIGGY', ''));
    expect(older.revised(payee: '').payeeName, '');
  });

  test('search and suggestions keep payees and notes apart', () {
    final records = [
      _record('u1', payee: 'Starbucks'),
      _record('u2', title: 'Star shop', payee: 'Star shop'),
    ];
    expect(recordMatches(records.first, 'starbucks coffee'), isTrue);
    expect(usedPayees(records), ['Starbucks', 'Star shop']);
    expect(
      noteSuggestions(records, 'star', kind: TransactionKind.expense),
      isEmpty,
    );
  });

  test('a backup keeps the payee and a shared record never has one', () {
    final app = _book([
      _record('u1', payee: 'Starbucks'),
      _record('u2', payee: 'Private name', visibility: Visibility.shared),
    ]);
    String? payeeOf(AppController app, String id) =>
        app.ledger.transactionsFor('me').firstWhere((t) => t.id == id).payee;
    expect(payeeOf(app, 'u2'), isNull);
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    expect(payeeOf(restored, 'u1'), 'Starbucks');
  });

  testWidgets('the form saves payee and note as two values', (tester) async {
    final app = _book([_record('u1')]);
    await _open(
      tester,
      app,
      EntryFormScreen.saved(app.transactions.single),
      size: const Size(390, 1300),
    );
    final payee = find.widgetWithText(TextField, 'Paid to');
    final note = find.widgetWithText(TextField, 'Note');
    expect(tester.widget<TextField>(payee).controller!.text, '');
    expect(
      tester.widget<TextField>(note).controller!.text,
      'Coffee with Athirah',
    );
    await tester.enterText(payee, 'Starbucks');
    await tester.pumpAndSettle();
    await _capture(tester, 'form');
    await tester.tap(find.byTooltip('Save record'));
    await tester.pumpAndSettle();
    final saved = app.transactions.single;
    expect((saved.note, saved.payeeName), ('Coffee with Athirah', 'Starbucks'));
  });

  testWidgets('without a note the record is named after its payee', (
    tester,
  ) async {
    final app = _book([_record('u1', payee: 'Starbucks')]);
    await _open(
      tester,
      app,
      EntryFormScreen.saved(app.transactions.single),
      size: const Size(390, 1300),
    );
    await tester.enterText(find.widgetWithText(TextField, 'Note'), '');
    await tester.tap(find.byTooltip('Save record'));
    await tester.pumpAndSettle();
    final saved = app.transactions.single;
    expect((saved.title, saved.note), ('Starbucks', ''));
  });

  testWidgets('Records show time, payee and signs, without value updates', (
    tester,
  ) async {
    final app = _book([
      _record('u1', payee: 'Starbucks'),
      _record(
        'u2',
        title: 'December pay',
        payee: 'Acme',
        category: 'Salary',
        kind: TransactionKind.income,
        paise: 5000000,
      ),
      _record(
        'u3',
        title: 'Transfer',
        category: 'Transfer',
        kind: TransactionKind.transfer,
        paise: 100000,
      ),
      _record(
        'u4',
        title: 'Rent',
        category: 'Rent',
        date: DateTime(_at.year, _at.month),
      ),
      _valuation(),
    ]);
    await _open(tester, app, const Scaffold(body: TransactionsScreen()));
    expect(find.byType(TxRow), findsNWidgets(4));
    expect(find.text('Valuation change'), findsNothing);
    expect(
      find.text('1:24 PM · HDFC Bank · To Starbucks · Dining out'),
      findsOneWidget,
    );
    expect(
      find.text('1:24 PM · HDFC Bank · From Acme · Salary'),
      findsOneWidget,
    );
    // Only the day is known, so no time is made up.
    expect(find.textContaining('12:00 AM'), findsNothing);

    Color colorOf(String amount) =>
        tester.widget<Text>(find.text(amount).last).style!.color!;
    expect(colorOf('−₹250'), K.negative);
    expect(colorOf('+₹50,000'), K.positive);
    expect(colorOf('₹1,000'), K.transfer);
    await _capture(tester, 'records-light');

    await _open(
      tester,
      app,
      const Scaffold(body: TransactionsScreen()),
      brightness: Brightness.dark,
    );
    await _capture(tester, 'records-dark');
    await _open(
      tester,
      app,
      const Scaffold(body: TransactionsScreen()),
      scale: 2,
    );
    expect(tester.takeException(), isNull);
    await _capture(tester, 'records-large');
  });

  test('app icon shortcuts point out for expense and in for income', () {
    String rotation(String name) => RegExp(r'rotation="(-?\d+)"')
        .firstMatch(
          File('android/app/src/main/res/drawable/shortcut_$name.xml')
              .readAsStringSync(),
        )!
        .group(1)!;
    // The drawing itself is ↗.
    expect((rotation('expense'), rotation('income')), ('0', '180'));
  });
}
