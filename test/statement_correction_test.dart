import 'package:finance_app/application/device_services.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/choice_dialog.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _source = 'november.csv';

List<StatementLine> _readFixture() => parseStatement(
  'csv',
  Uint8List.fromList(
    utf8.encode('Date,Description,Amount\n2026-11-14,Dinner,-620\n'),
  ),
);

LedgerTransaction _addSms(
  AppController app,
  LedgerAccount account,
  String key,
  DateTime date,
  int amount,
) {
  final record = StatementLine(
    'sms-$key',
    date,
    'SMS debit',
    -amount,
  ).entry('me', account, 'SMS').revised(category: 'Dining out');
  app.addTransaction(record);
  return record;
}

void main() {
  testWidgets('explicitly correct an SMS expense and re-import the same CSV', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final account = app.ledger.accountsFor('me').single;
    final sms = _addSms(app, account, '1', DateTime(2026, 11, 14, 19), 64000);

    await tester.pumpWidget(
      MaterialApp(
        home: BookScope(
          controller: app,
          child: ImportReview(
            loadStatement: () async =>
                PickedStatement(lines: _readFixture(), source: _source),
          ),
        ),
      ),
    );

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Choose statement'));
    expect(find.text('Add separately'), findsOneWidget);
    Future<void> chooseOriginal() async {
      await tap(find.text('Correct existing expense'));
      await tap(find.widgetWithText(ChoiceDialogRow, 'SMS debit'));
      expect(find.text('₹640.00'), findsOneWidget);
      expect(find.text('₹620.00'), findsNWidgets(2));
    }

    await chooseOriginal();
    await tap(find.text('Cancel'));
    expect(app.ledger.transactionsFor('me').single.amountPaise, 64000);

    await chooseOriginal();
    await tap(find.text('Confirm correction'));
    final entries = app.ledger.transactionsFor('me');
    expect(entries.single.id, sms.id);
    expect(entries.single.category, 'Dining out');
    expect(entries.single.status, RecordStatus.verified);
    expect(entries.single.postings.map((p) => p.amountPaise), [-62000, 62000]);
    expect(summarize(entries, DateTime(2026, 11)).expensePaise, 62000);

    await tap(find.text('Choose statement'));
    await tap(find.text('Show'));
    expect(find.textContaining('Already imported'), findsOneWidget);
    expect(find.text('Correct existing expense'), findsNothing);
    expect(find.text('Approve'), findsNothing);
    expect(app.ledger.transactionsFor('me').single.amountPaise, 62000);

    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    final imported = _readFixture().single.entry('me', account, _source);
    expect(restored.matchedImports[imported.id], sms.id);
    expect(restored.hasImportedRecord(imported.id), isTrue);
    expect(restored.ledger.transactionsFor('me').single.amountPaise, 62000);
    expect(
      restored.history.singleWhere(
        (e) => e['action'] == 'Before edit',
      )['postings'],
      [
        [account.id, -64000],
        ['expense', 64000],
      ],
    );
    expect(
      restored.history.singleWhere(
        (e) => e['action'] == 'Statement evidence · $_source',
      )['postings'],
      [
        [account.id, -62000],
        ['expense', 62000],
      ],
    );
  });

  test('correction excludes other accounts, days, and non-SMS expenses', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final account = app.ledger.accountsFor('me').single;
    const other = LedgerAccount(
      id: 'other',
      name: 'Other account',
      kind: AccountKind.asset,
      ownerId: 'me',
    );
    app.addAccount(other);
    final target = _addSms(app, account, '1', DateTime(2026, 11, 14), 64000);
    _addSms(app, other, '2', DateTime(2026, 11, 14), 64000);
    _addSms(app, account, '3', DateTime(2026, 11, 13), 64000);
    app.addTransaction(
      StatementLine(
        'manual',
        DateTime(2026, 11, 14),
        'Cash',
        -64000,
      ).entry('me', account, 'Manual'),
    );
    final line = _readFixture().single;
    expect(app.statementCorrectionCandidates(line, account), [target]);
    expect(app.correctStatementExpense(line, account, target, _source), isTrue);
    expect(
      app.correctStatementExpense(line, account, target, _source),
      isFalse,
    );
    expect(
      app.ledger.transactionsFor('me').where((t) => t.amountPaise == 64000),
      hasLength(3),
    );
  });
}
