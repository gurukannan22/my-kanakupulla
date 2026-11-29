import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app/main.dart';

void main() {
  testWidgets('navigation, workspace and transaction entry work', (
    tester,
  ) async {
    await tester.pumpWidget(const FinanceApp());
    expect(find.text('My finances'), findsOneWidget);
    await tester.tap(find.text('Activity').last);
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    await tester.tap(find.text('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Tea');
    await tester.enterText(find.byType(TextFormField).at(1), '42.50');
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    expect(find.text('−₹42.50'), findsOneWidget);
    await tester.tap(find.text('My finances'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Together').last);
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsNothing);
    expect(find.text('Dinner together'), findsOneWidget);
  });
  testWidgets('reconciliation is clearly a preview', (tester) async {
    await tester.pumpWidget(const FinanceApp());
    await tester.tap(find.text('Accounts').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Preview statement review'), 200);
    await tester.tap(find.text('Preview statement review'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Preview only'), findsOneWidget);
    expect(find.text('₹2,399'), findsOneWidget);
  });
}
