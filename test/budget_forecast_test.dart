import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/budgets/budgets_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction entry(
  String id,
  int amount,
  DateTime date, {
  String? refundOf,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  date: date,
  title: id,
  kind: TransactionKind.expense,
  category: 'Groceries',
  refundOf: refundOf,
  postings: [Posting('cash', -amount), Posting('expense', amount)],
);

void main() {
  testWidgets('budget status and forecast count only through today', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.saveBudget(
      const Budget(
        id: 'budget',
        workspaceId: 'me',
        title: 'Groceries',
        category: 'Groceries',
        limitPaise: 500000,
      ),
    );
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 23, 59);
    final future = DateTime(now.year, now.month, now.day + 1);
    final prior = DateTime(now.year, now.month - 1, 12);
    final days = DateTime(now.year, now.month + 1, 0).day;
    app.addTransaction(entry('paid', 50000, today));
    app.addTransaction(entry('scheduled', 100000, future));
    app.addTransaction(entry('refund', -15000, future, refundOf: 'paid'));
    app.addTransaction(entry('past', 250000, prior));
    app.addTransaction(
      entry('later period', 200000, DateTime(now.year, now.month + 1, 20)),
    );
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const BudgetsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₹500 of ₹5,000 spent'), findsOneWidget);
    Future<void> forecast(int percent) async {
      final row = find.text('Forecasted spend at end');
      await tester.scrollUntilVisible(
        row,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining(' · $percent%'), findsOneWidget);
      await tester.drag(find.byType(Scrollable).last, const Offset(0, 2000));
      await tester.pumpAndSettle();
    }

    await forecast(((50000 * days / today.day).round() * 100 / 500000).round());

    await tester.tap(find.byTooltip('Previous budget period'));
    await tester.pumpAndSettle();
    expect(find.text('₹2,500 of ₹5,000 spent'), findsOneWidget);
    await forecast(50);

    await tester.tap(find.byTooltip('Next budget period'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next budget period'));
    await tester.pumpAndSettle();
    expect(find.text('₹0 of ₹5,000 spent'), findsOneWidget);
    await forecast(0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark budgets stay dark and the period arrows are easy to tap', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const BudgetsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final circle = tester.widget<Container>(
      find
          .ancestor(
            of: find.byIcon(Icons.savings_outlined),
            matching: find.byType(Container),
          )
          .first,
    );
    final fill = (circle.decoration! as BoxDecoration).color!;
    expect(fill.computeLuminance(), lessThan(.1));

    for (final arrow in [
      Icons.chevron_left_rounded,
      Icons.chevron_right_rounded,
    ]) {
      final size = tester.getSize(find.widgetWithIcon(IconButton, arrow));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });
}
