import 'package:finance_app/application/device_services.dart';

import 'dart:convert';

import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _isActivityExport = throwsA(
  isA<FormatException>().having(
    (error) => error.message,
    'reason',
    contains('Activity export, not a bank statement'),
  ),
);

void main() {
  test('an Activity export cannot reimport a transfer as an expense', () {
    final transfer = LedgerTransaction(
      id: 'synthetic-transfer',
      workspaceId: 'me',
      title: 'Transfer to savings',
      date: DateTime(2026, 11, 25),
      kind: TransactionKind.transfer,
      postings: const [Posting('bank', -300000), Posting('savings', 300000)],
    );
    final exported = ledgerCsv([transfer]);
    expect(exported, contains('transfer'));
    expect(
      () => parseStatement('csv', utf8.encode(exported)),
      _isActivityExport,
    );
    expect(
      () => parseStatement('csv', utf8.encode(ledgerCsv([]))),
      _isActivityExport,
    );
  });

  test('the Activity report shape is still detected if columns are moved', () {
    const file =
        '\uFEFFAccount, Type ,Amount,Description,Date,Category\n'
        'Bank,transfer,-3000.00,Transfer,2026-11-25,Other';
    expect(() => parseStatement('csv', utf8.encode(file)), _isActivityExport);
  });

  test('a bank CSV can still include extra columns and a transaction ID', () {
    final rows = parseStatement(
      'csv',
      utf8.encode(
        'Date,Description,Amount,Account,Category,Transaction ID\n'
        '2026-11-25,Shop,-3000.00,Checking,Retail,example-debit\n'
        '2026-11-26,Refund,500.00,Checking,Retail,example-credit',
      ),
    );
    expect(rows.map((row) => row.signed), [-300000, 50000]);
    expect(rows.every((row) => row.hasStatementReference), isTrue);
  });

  testWidgets('Statement Review explains why a report is not imported', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: ImportReview(
            loadStatement: () async => PickedStatement(
              source: 'activity.csv',
              lines: parseStatement('csv', utf8.encode(ledgerCsv([]))),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final choose = find.text('Choose statement');
    await tester.scrollUntilVisible(choose, 120);
    await tester.ensureVisible(choose);
    await tester.pump();
    await tester.tap(choose);
    await tester.pumpAndSettle();
    final notice = find.textContaining('Activity export, not a bank statement');
    await tester.scrollUntilVisible(notice, 120);
    expect(notice, findsOneWidget);
    expect(find.text('Statement preview'), findsNothing);
    expect(app.transactions, isEmpty);
  });
}
