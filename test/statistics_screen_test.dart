import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/term_deposit.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/header_block.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/reports/category_records_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/screens/reports/stat_charts.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Flow, Visibility;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/statistics_book.dart';

const _frame = ValueKey('frame');

Future<AppController> _open(
  WidgetTester tester, {
  double scale = 1,
  Size size = const Size(360, 800),
  StatTab tab = StatTab.spending,
  AppController? book,
  Brightness brightness = Brightness.dark,
  bool investments = false,
}) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = book ?? fullStatisticsBook();
  addTearDown(app.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: BookScope(
        controller: app,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: investments
              ? const InvestmentsScreen()
              : ReportsScreen(tab: tab),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

/// Saves the screen when KANAKUPULLA_QA_IMAGES names a folder.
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
    final fonts = Platform.environment['KANAKUPULLA_QA_FONTS'];
    if (fonts == null) return;
    Future<ByteData> read(String path) async =>
        File(path).readAsBytesSync().buffer.asByteData();
    final text = FontLoader('HankenGrotesk');
    for (final weight in [400, 500, 600, 700, 800]) {
      text.addFont(read('assets/fonts/HankenGrotesk-$weight.ttf'));
    }
    await text.load();
    // The rupee sign comes from the fallback font.
    final fallback = FontLoader(K.fontFallback.first)
      ..addFont(read('assets/fonts/NotoSans-Regular.ttf'));
    await fallback.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(read('$fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  tearDown(() => buildTheme());

  testWidgets('a category opens the records behind it', (tester) async {
    await _open(tester, book: statisticsBook());
    expect(find.byType(StatChart), findsOneWidget);
    await tester.ensureVisible(find.text('Groceries').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groceries').first);
    await tester.pumpAndSettle();
    expect(find.byType(CategoryRecordsScreen), findsOneWidget);
    expect(find.textContaining('Weekly shop'), findsOneWidget);
    expect(find.textContaining('Salary'), findsNothing);
  });

  for (final tab in StatTab.values) {
    testWidgets('${tab.label} fits a phone, large text and light', (
      tester,
    ) async {
      final app = fullStatisticsBook();
      await _open(tester, tab: tab, book: app, size: const Size(360, 2600));
      expect(tester.takeException(), isNull);
      await _capture(tester, '${tab.name}-dark');
      await _open(
        tester,
        tab: tab,
        size: const Size(360, 2600),
        brightness: Brightness.light,
      );
      await _capture(tester, '${tab.name}-light');
      await _open(tester, tab: tab, scale: 2, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await _capture(tester, '${tab.name}-large');
    });

    testWidgets('${tab.label} says something useful for an empty book', (
      tester,
    ) async {
      final app = statisticsBook();
      for (final t in [...app.transactions]) {
        app.deleteRecord(t);
      }
      await _open(tester, tab: tab, book: app);
      expect(tester.takeException(), isNull);
      await _capture(tester, '${tab.name}-empty');
    });
  }

  testWidgets('every range can be shown', (tester) async {
    for (final tab in StatTab.values.where((t) => t.ranged)) {
      await _open(tester, tab: tab, size: const Size(360, 2600));
      for (final range in ['7 days', 'This month', '12 weeks', '6 months']) {
        await tester.ensureVisible(find.text(range).first);
        await tester.tap(find.text(range).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${tab.label} $range');
      }
      await _capture(tester, '${tab.name}-months');
    }
  });

  testWidgets('choosing an account counts only its records', (tester) async {
    await _open(tester, size: const Size(360, 2000));
    expect(find.text('Rent'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, 'All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping card'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping'), findsWidgets);
    expect(find.text('Rent'), findsNothing);
  });

  testWidgets('charts go away while amounts are hidden', (tester) async {
    for (final tab in StatTab.values) {
      final app = await _open(tester, tab: tab, size: const Size(360, 2600));
      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.byType(StatChart), findsNothing);
      expect(find.byType(StatRing), findsNothing);
      expect(
        find.textContaining(RegExp(r'₹\s?[\d]')),
        findsNothing,
        reason: tab.label,
      );
      expect(find.text('Show amounts'), findsOneWidget);
    }
  });

  testWidgets('Investments orders values, holdings, matured and old values', (
    tester,
  ) async {
    final app = fullStatisticsBook();
    app.addAccount(
      const LedgerAccount(
        id: 'matured',
        name: 'Former fixed deposit',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 700000,
        icon: 'fd',
      ),
      depositTerms: DepositTerms(maturity: DateTime(2020)),
    );
    await _open(
      tester,
      investments: true,
      book: app,
      size: const Size(360, 2600),
    );
    final positions = [
      for (final finder in [
        find.textContaining('Total worth'),
        find.text('Values waiting to apply'),
        find.text('Deposits'),
        find.text('Funds, shares and others'),
        find.text('Matured'),
        find.text('Values to check'),
      ])
        tester.getTopLeft(finder).dy,
    ];
    expect(positions, orderedEquals([...positions]..sort()));
    expect(find.text('Former fixed deposit'), findsNothing);
    final updateButtons = find.text('Update value').evaluate().length;
    expect(updateButtons, greaterThan(0));
    await tester.tap(find.text('Matured'));
    await tester.pumpAndSettle();
    expect(find.text('Former fixed deposit'), findsOneWidget);
    expect(find.text('Update value'), findsNWidgets(updateButtons));
    expect(find.textContaining('Gain +₹6,500'), findsWidgets);
    await _capture(tester, 'growth-dark');
    await _open(
      tester,
      investments: true,
      size: const Size(360, 3400),
      scale: 2,
      brightness: Brightness.light,
    );
    expect(tester.takeException(), isNull);
    await _capture(tester, 'growth-large');
  });

  testWidgets('empty Investments opens an investment-only add form', (
    tester,
  ) async {
    final app = await _open(tester, investments: true, book: statisticsBook());
    expect(find.text('No investments yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Add investment'));
    await tester.pumpAndSettle();
    final picker = find.byWidgetPredicate(
      (widget) =>
          widget is SheetSelectField<String> &&
          widget.labelText == 'Investment type',
    );
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.text('Fixed deposit (FD)'), findsOneWidget);
    expect(find.text('Bank'), findsNothing);
    expect(find.text('Cash'), findsNothing);
    expect(find.text('Credit card'), findsNothing);
    expect(find.text('Loan'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Account name');
    await tester.ensureVisible(name);
    await tester.enterText(name, 'New holding');
    await tester.tap(find.widgetWithText(FilledButton, 'Add investment'));
    await tester.pumpAndSettle();
    expect(
      app.activeAccounts.any(
        (a) => a.name == 'New holding' && app.isInvestmentHolding(a),
      ),
      isTrue,
    );
    expect(find.text('New holding'), findsOneWidget);
  });

  testWidgets('Update value saves a draft or updates the balance', (
    tester,
  ) async {
    final app = statisticsBook()
      ..addAccount(
        const LedgerAccount(
          id: 'test-fund',
          name: 'Test fund',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 5000000,
          icon: 'invest',
        ),
      );
    await _open(
      tester,
      investments: true,
      book: app,
      size: const Size(360, 1400),
    );
    final fund = app.accounts.firstWhere((a) => a.id == 'test-fund');
    Future<void> enter(String amount) async {
      await tester.tap(find.text('Update value'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Value'),
        amount,
      );
      await tester.pumpAndSettle();
    }

    await enter('52000');
    await tester.tap(find.text('Save only'));
    await tester.pumpAndSettle();
    expect(find.text('Values waiting to apply'), findsOneWidget);
    expect(accountBalance(fund, app.transactions), 5000000);

    await enter('53500');
    await tester.tap(find.text('Save and update balance'));
    await tester.pumpAndSettle();
    expect(accountBalance(fund, app.transactions), 5350000);
    expect(find.text('Values waiting to apply'), findsNothing);
    final draft = app.items
        .where((i) => i.tracksValuationApplication && !i.done)
        .single;
    expect(draft.amount, 5200000);
    expect(app.canApplySavedValuation(draft), isFalse);
    expect(app.applyValuation(draft), isFalse);
    expect(accountBalance(fund, app.transactions), 5350000);
  });

  testWidgets('Investments and Update value fit dark mode at 200% text', (
    tester,
  ) async {
    final app = statisticsBook()
      ..addAccount(
        const LedgerAccount(
          id: 'fund',
          name: 'Long term investment holding',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'invest',
          openingPaise: 5000000,
        ),
      );
    await _open(
      tester,
      investments: true,
      book: app,
      size: const Size(360, 800),
      scale: 2,
      brightness: Brightness.dark,
    );
    expect(tester.takeException(), isNull);
    final update = find.widgetWithText(TextButton, 'Update value');
    await tester.scrollUntilVisible(
      update,
      120,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    // A large button can be built while its center is still clipped by the
    // account list viewport. Let scrolling settle with the button centered.
    await Scrollable.ensureVisible(tester.element(update), alignment: 0.5);
    await tester.pumpAndSettle();
    expect(update.hitTestable(), findsOneWidget);
    await tester.tap(update.hitTestable());
    await tester.pumpAndSettle();

    final value = find.widgetWithText(TextFormField, 'Value');
    expect(value, findsOneWidget);
    await tester.ensureVisible(value);
    await tester.pumpAndSettle();
    await tester.enterText(value, '52000');
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(FilledButton, 'Save and update balance'),
      findsOneWidget,
    );
    expect(find.textContaining('₹52,000'), findsOneWidget);
    await tester.ensureVisible(find.text('Save only'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved valuation can be used from the graph page', (
    tester,
  ) async {
    final app = await _open(
      tester,
      investments: true,
      size: const Size(360, 2600),
    );
    final before = flowOf(app);
    await tester.tap(find.text('Use this value'));
    await tester.pumpAndSettle();
    expect(find.text('Values waiting to apply'), findsNothing);
    final rd = app.accounts.firstWhere((a) => a.id == 'rd');
    expect(accountBalance(rd, app.transactions), 3100000);
    expect(flowOf(app), before);
  });

  testWidgets('one investment without any history still reads well', (
    tester,
  ) async {
    final app = statisticsBook();
    app.addAccount(
      const LedgerAccount(
        id: 'fund',
        name: 'Index fund',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'invest',
        openingPaise: 1000000,
      ),
    );
    await _open(tester, tab: StatTab.investments, book: app);
    expect(
      find.descendant(
        of: find.byType(HeaderBlock),
        matching: find.textContaining('Put in ₹10,000 · Gain ₹0'),
      ),
      findsOneWidget,
    );
    expect(find.text('Nothing changed in this time.'), findsOneWidget);
    expect(find.text('Mix'), findsNothing);
    await _capture(tester, 'investments-one');
  });

  testWidgets('an investment page tells growth from money put in', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = fullStatisticsBook();
    addTearDown(app.dispose);
    for (final (id, growth) in [('fund', '+₹6,500 (16%)'), ('rd', '₹0')]) {
      await tester.pumpWidget(
        RepaintBoundary(
          key: _frame,
          child: BookScope(
            controller: app,
            child: MaterialApp(
              key: ValueKey(id),
              debugShowCheckedModeBanner: false,
              theme: buildTheme(Brightness.dark),
              home: AccountDetailScreen(accountId: id, workspaceId: 'me'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(growth), findsOneWidget);
      await _capture(tester, 'account-$id');
    }
  });

  testWidgets('spending by payee opens the records behind it', (tester) async {
    await _open(tester, size: const Size(360, 2600));
    expect(find.text('What changed'), findsOneWidget);
    await tester.tap(find.text('Paid to'));
    await tester.pumpAndSettle();
    await _capture(tester, 'payees-dark');
    await tester.tap(find.text('Vegetables').first);
    await tester.pumpAndSettle();
    expect(find.byType(CategoryRecordsScreen), findsOneWidget);
    expect(find.textContaining('Lunch'), findsNothing);
  });
}

/// Income and spending of the whole book.
(int, int) flowOf(AppController app) {
  final entries = cashEntries(app.transactions);
  return (
    entries.fold(0, (sum, e) => sum + e.income),
    entries.fold(0, (sum, e) => sum + e.expense),
  );
}
