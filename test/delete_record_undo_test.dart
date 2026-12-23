import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/tx_row.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

LedgerTransaction _spent(String id, {String? refundOf}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: 'Lunch',
  category: 'Dining out',
  date: DateTime(2026, 12, 20, 13),
  kind: TransactionKind.expense,
  refundOf: refundOf,
  postings: const [Posting('cash', -25000), Posting('expense', 25000)],
);

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  AppController open() {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    return app;
  }

  test('undo puts a deleted record and its statement match back once', () {
    final app = open();
    final record = _spent('lunch');
    app.addTransaction(record);
    app.matchedImports['line-1'] = 'lunch';

    final undo = app.deleteRecord(record);
    expect(app.transactions, isEmpty);
    expect(app.matchedImports, isEmpty);

    undo!();
    undo();
    expect(app.transactions.single.id, 'lunch');
    expect(app.transactions.single.amountPaise, 25000);
    expect(app.matchedImports['line-1'], 'lunch');
    expect(app.history.last['action'], 'Restored');
  });

  test('undo leaves a statement line that was matched again alone', () {
    final app = open();
    app.addTransaction(_spent('lunch'));
    app.matchedImports['line-1'] = 'lunch';
    final undo = app.deleteRecord(app.transactions.single);
    app.addTransaction(_spent('again'));
    app.matchedImports['line-1'] = 'again';

    undo!();
    expect(app.transactions.single.id, 'again');
    expect(app.matchedImports['line-1'], 'again');
  });

  test('a refund is deleted without an undo', () {
    final app = open();
    app.addTransaction(_spent('lunch'));
    final refund = _spent('back', refundOf: 'lunch');
    app.addTransaction(refund);
    expect(app.deleteRecord(refund), isNull);
    expect(app.transactions.single.id, 'lunch');
  });

  testWidgets('a row under a day heading leaves its date out', (tester) async {
    final app = open();
    Widget row({required bool showDate}) => BookScope(
      controller: app,
      child: MaterialApp(
        home: Scaffold(body: TxRow(_spent('lunch'), showDate: showDate)),
      ),
    );
    await tester.pumpWidget(row(showDate: true));
    expect(find.textContaining('20 Dec'), findsOneWidget);
    await tester.pumpWidget(row(showDate: false));
    expect(find.textContaining('20 Dec'), findsNothing);
    expect(find.text('"Lunch"'), findsOneWidget);
  });
}
