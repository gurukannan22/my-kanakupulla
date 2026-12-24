import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/ui/screens/data_controls/data_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('settings retain display and app lock without backup controls', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: BookScope(controller: app, child: const DataControls()),
      ),
    );
    expect(find.text('Net worth'), findsOneWidget);
    expect(find.text('Require device unlock'), findsOneWidget);
    expect(find.text('Export activity as CSV'), findsOneWidget);
    expect(find.textContaining('backup'), findsNothing);
    expect(find.textContaining('Sync personal'), findsNothing);
    expect(find.textContaining('Erase personal book'), findsNothing);
  });

  testWidgets('saved statement correction shows both amounts and masks them', (
    tester,
  ) async {
    final fixture = decodeBook(null, 'Fixture');
    addTearDown(fixture.dispose);
    final account = fixture.ledger.accountsFor('me').single;
    final day = DateTime(2026, 11, 14);
    final sms = StatementLine(
      'sms-1',
      day,
      'SMS debit',
      -64050,
    ).entry('me', account, 'SMS');
    fixture.addTransaction(sms);
    expect(
      fixture.correctStatementExpense(
        StatementLine('csv-1', day, 'Dinner', -62025),
        account,
        sms,
        'statement.csv',
      ),
      isTrue,
    );
    final app = decodeBook(encodeBook(fixture), 'Fixture');
    addTearDown(app.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: BookScope(controller: app, child: const DataControls()),
      ),
    );
    await tester.tap(find.text('Transaction history'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.textContaining('Original SMS: ₹640.50'), findsOneWidget);
    expect(find.textContaining('Posted statement: ₹620.25'), findsOneWidget);
    expect(
      find.textContaining('Original SMS: ₹640.50\nPosted statement: ₹620.25'),
      findsOneWidget,
    );

    app.toggleBalance();
    await tester.pumpAndSettle();
    expect(find.textContaining('₹640.50'), findsNothing);
    expect(find.textContaining('₹620.25'), findsNothing);
    expect(
      find.textContaining('Original SMS: ₹ ••••\nPosted statement: ₹ ••••'),
      findsOneWidget,
    );
  });
}
