import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:finance_app/ui/common/adaptive_pair.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction expense(
  String id,
  int paise, {
  String category = 'Shopping',
  int month = 11,
  String? original,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  date: DateTime(2026, month, 12),
  kind: TransactionKind.expense,
  category: category,
  refundOf: original,
  postings: [Posting('cash', -paise), Posting('expense', paise)],
);

void main() {
  for (final crossMonth in [false, true]) {
    testWidgets(
      crossMonth
          ? 'monthly report uses the category of a prior-month purchase'
          : 'monthly report keeps linked refunds in the recategorized purchase row',
      (tester) async {
        kUseGoogleFonts = false;
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        final purchase = expense(
          'purchase',
          60000,
          month: crossMonth ? 10 : 11,
        );
        app.addTransaction(purchase);
        app.addTransaction(expense('refund', -30000, original: purchase.id));
        app.addTransaction(expense('other', 20000));
        app.revise(purchase, purchase.revised(category: 'Groceries'));
        await tester.pumpWidget(
          BookScope(
            controller: app,
            child: MaterialApp(
              theme: buildTheme(),
              home: const ReportsScreen(tab: StatTab.report),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final heading = find.text('Nov 2026');
        await tester.scrollUntilVisible(
          heading.hitTestable(),
          140,
          scrollable: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );
        await tester.tap(heading);
        await tester.pumpAndSettle();
        void expectRow(String label, String value) {
          final row = find.descendant(
            of: find.byType(ExpansionTile),
            matching: find.widgetWithText(AdaptivePair, label),
          );
          expect(row, findsOneWidget);
          expect(
            find.descendant(of: row, matching: find.text(value)),
            findsOneWidget,
          );
        }

        expectRow('Expenses', crossMonth ? '−₹100' : '₹500');
        expectRow('Groceries', crossMonth ? '−₹300' : '₹300');
        expectRow('Shopping', '₹200');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
