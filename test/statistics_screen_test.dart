import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/book_scope.dart';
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
          home: ReportsScreen(tab: tab),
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

  testWidgets('growth shows what each investment brings', (tester) async {
    await _open(tester, tab: StatTab.investments, size: const Size(360, 1800));
    expect(find.textContaining('of your investments'), findsNWidgets(4));
    await tester.tap(find.text('Growth').first);
    await tester.pumpAndSettle();
    expect(find.text('+₹6,500'), findsOneWidget);
    expect(find.text('−₹800'), findsWidgets);
    expect(find.textContaining('16% more than you put in'), findsOneWidget);
    expect(find.textContaining('No growth recorded for'), findsOneWidget);
    await _capture(tester, 'growth-dark');
    await _open(
      tester,
      tab: StatTab.investments,
      size: const Size(360, 3400),
      scale: 2,
      brightness: Brightness.light,
    );
    await tester.tap(find.text('Growth').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _capture(tester, 'growth-large');
  });

  testWidgets('a saved valuation can be used from the graph page', (
    tester,
  ) async {
    final app = await _open(
      tester,
      tab: StatTab.investments,
      size: const Size(360, 2600),
    );
    final before = flowOf(app);
    await tester.tap(find.text('Use this value'));
    await tester.pumpAndSettle();
    expect(find.text('Newer values to use'), findsNothing);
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
    expect(find.text('Same as the money you put in'), findsOneWidget);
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
