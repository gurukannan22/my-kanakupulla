import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/domain/statistics.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/reports/category_records_screen.dart';
import 'package:finance_app/ui/screens/reports/month_bars.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/screens/reports/worth_chart.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/statistics_book.dart';

Future<AppController> _open(WidgetTester tester, {double scale = 1}) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = statisticsBook();
  addTearDown(app.dispose);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        theme: buildTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ReportsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

void main() {
  testWidgets('a category opens the records behind it', (tester) async {
    await _open(tester);
    expect(find.byType(MonthBars), findsOneWidget);
    await tester.ensureVisible(find.text('Groceries').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groceries').first);
    await tester.pumpAndSettle();
    expect(find.byType(CategoryRecordsScreen), findsOneWidget);
    expect(find.textContaining('Weekly shop'), findsOneWidget);
    expect(find.textContaining('Salary'), findsNothing);
  });

  testWidgets('bars stand on the baseline', (tester) async {
    MonthStat month(int number, int paise) =>
        (month: DateTime(2026, number), income: 0, expense: paise);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: MonthBars(
            months: [month(10, 1000000), month(11, 3000000), month(12, 0)],
            selected: DateTime(2026, 12),
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bars = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).color == ChartColors.moneyOut &&
          (w.constraints?.maxHeight ?? 0) > 10,
    );
    expect(bars, findsNWidgets(2));
    final base = tester.getBottomLeft(
      find.byWidgetPredicate((w) => w is SizedBox && w.height == 148),
    );
    for (var i = 0; i < 2; i++) {
      expect(tester.getBottomLeft(bars.at(i)).dy, closeTo(base.dy, .5));
    }
  });

  testWidgets('assets and debts fit at large text', (tester) async {
    await _open(tester, scale: 2);
    await tester.tap(find.text('Assets and debts'));
    await tester.pumpAndSettle();
    expect(find.byType(WorthChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('charts go away while amounts are hidden', (tester) async {
    final app = await _open(tester);
    app.toggleBalance();
    await tester.pumpAndSettle();
    expect(find.byType(MonthBars), findsNothing);
    await tester.tap(find.text('Show amounts'));
    await tester.pumpAndSettle();
    expect(find.byType(MonthBars), findsOneWidget);
  });
}
