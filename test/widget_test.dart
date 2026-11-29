import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app/main.dart';

void main() {
  testWidgets('workspace, transaction entry and navigation work', (
    tester,
  ) async {
    await tester.pumpWidget(const FinanceApp());
    expect(find.text('Net worth'), findsOneWidget);
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('Dinner together'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Tea');
    await tester.enterText(find.byType(TextFormField).at(1), '42.50');
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    expect(find.text('−₹42.50'), findsOneWidget);
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsNothing);
    expect(find.text('Groceries'), findsOneWidget);
  });
  testWidgets('reconciliation remains clearly a preview', (tester) async {
    await tester.pumpWidget(const FinanceApp());
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Statement review'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Preview only'), findsOneWidget);
    expect(find.text('₹2,399'), findsOneWidget);
  });
  testWidgets('goals filters and workspace hide unshared records', (
    tester,
  ) async {
    await tester.pumpWidget(const FinanceApp());
    await tester.tap(find.text('Goals').last);
    await tester.pumpAndSettle();
    expect(find.text('Our home'), findsOneWidget);
    await tester.tap(find.text('Completed'));
    await tester.pumpAndSettle();
    expect(find.text('No goals to show in this view.'), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Partner'));
    await tester.pumpAndSettle();
    expect(find.text('Our home'), findsNothing);
  });
}
