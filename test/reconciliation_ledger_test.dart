import 'dart:convert';
import 'dart:typed_data';

import 'package:finance_app/app_state.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/ui/screens/import_review.dart';
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_test/flutter_test.dart';

List<StatementLine> _read(String lines, {bool withId = false}) =>
    parseStatement(
      'csv',
      Uint8List.fromList(
        utf8.encode(
          'Date,Description,Amount${withId ? ',Transaction ID' : ''}\n$lines\n',
        ),
      ),
    );

AppController _book() {
  final app = decodeBook(null, 'Synthetic fixture');
  addTearDown(app.dispose);
  return app;
}

const _equal = '2026-11-14,Transit,-25.00';

void main() {
  test('file identity distinguishes different exports but is repeatable', () {
    final a = _read('$_equal\n2026-11-14,Book,-90.00');
    final b = _read('$_equal\n2026-11-14,Market,-92.00');
    final app = _book();
    final account = app.accounts.single;
    app.addTransaction(a.first.entry('me', account, 'a.csv'));
    expect(a.first.key, _read('$_equal\n2026-11-14,Book,-90.00').first.key);
    expect(
      app.hasImportedRecord(a.first.entry('me', account, 'renamed.csv').id),
      isTrue,
    );
    expect(
      app.hasImportedRecord(b.first.entry('me', account, 'b.csv').id),
      isFalse,
    );
    expect(app.hasStatementOverlap(b.first, account), isTrue);
  });

  test(
    'same-file equal rows retain distinct identities; bank ID spans files',
    () {
      final rows = _read('$_equal\n$_equal');
      final app = _book();
      final account = app.accounts.single;
      app.addTransaction(rows.first.entry('me', account, 'a.csv'));
      expect(rows.first.key, isNot(rows.last.key));
      expect(app.hasStatementOverlap(rows.last, account), isFalse);
      final a = _read('$_equal,abc\n$_equal,def', withId: true);
      final b = _read('$_equal,abc', withId: true);
      expect(a.first.key, b.first.key);
      expect(a.last.key, isNot(b.first.key));
      expect(
        () => _read('$_equal,abc\n$_equal,abc', withId: true),
        throwsFormatException,
      );
    },
  );

  test(
    'validates Indian and international grouping before removing commas',
    () {
      expect(_read('2026-11-14,Test,"-1,25,000.50"').single.signed, -12500050);
      expect(_read('2026-11-14,Test,"125,000.50"').single.signed, 12500050);
      for (final value in ['1,,23.00', '123,45.00', '1,25,0.50']) {
        expect(() => _read('2026-11-14,Test,"$value"'), throwsFormatException);
      }
    },
  );

  test(
    'only one statement and one SMS per ledger entry, excluding adjustments',
    () {
      final app = _book();
      final account = app.accounts.single;
      final rows = _read('$_equal\n$_equal');
      final manual = LedgerTransaction(
        id: 'manual',
        workspaceId: 'me',
        title: 'Transit',
        date: rows.first.date,
        kind: TransactionKind.expense,
        postings: [Posting(account.id, -2500), const Posting('expense', 2500)],
      );
      final adjustment = LedgerTransaction(
        id: 'adj-cash-fixture',
        workspaceId: 'me',
        title: 'Balance adjustment',
        date: rows.first.date,
        kind: TransactionKind.transfer,
        postings: [Posting(account.id, -2500), const Posting('equity', 2500)],
      );
      app.addTransaction(manual);
      app.addTransaction(adjustment);
      final sms = StatementLine('sms-1', rows.first.date, 'SMS debit', -2500);
      expect(app.exactImportCandidates(rows.first, account, sms: false), [
        manual,
      ]);
      expect(
        app.matchImportLine(sms, account, manual, 'SMS', sms: true),
        isTrue,
      );
      final checked = app.repo
          .transactionsFor('me')
          .singleWhere((t) => t.id == 'manual');
      expect(
        app.matchImportLine(
          rows.first,
          account,
          checked,
          'statement',
          sms: false,
        ),
        isTrue,
      );
      expect(
        app.matchImportLine(
          rows.last,
          account,
          checked,
          'statement',
          sms: false,
        ),
        isFalse,
      );
      expect(
        app.exactImportCandidates(rows.last, account, sms: false),
        isEmpty,
      );
      expect(app.repo.transactionsFor('me'), hasLength(2));
    },
  );

  testWidgets(
    'overlap displays a warning instead of silently suppressing a row',
    (tester) async {
      final app = _book();
      final account = app.accounts.single;
      final a = _read('$_equal\n2026-11-14,Book,-90.00');
      app.addTransaction(a.first.entry('me', account, 'a.csv'));
      final b = _read(_equal);

      await tester.pumpWidget(
        MaterialApp(
          home: AppScope(
            controller: app,
            child: ImportReview(
              loadStatement: () async => (lines: b, source: 'b.csv'),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Choose statement');
      expect(find.textContaining('Possible overlap'), findsOneWidget);
      expect(find.text('Already imported'), findsNothing);
      await tap('Add separately');
      await tap('Cancel');
      expect(app.transactions, hasLength(1));
      await tap('Add separately');
      await tap('Add this row');
      expect(app.transactions, hasLength(2));
      expect(find.text('Already imported'), findsOneWidget);
    },
  );

  test(
    'a stale debt confirmation cannot increase ledger without updating debt',
    () {
      final app = _book();
      final account = app.accounts.single;
      final debt = Debt(
        id: 'd',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Synthetic',
        amountPaise: 10000,
        date: DateTime(2026, 11, 14),
      );
      app.addDebt(debt);
      expect(app.repayDebt(debt, 6000, accountId: 'missing'), isFalse);
      expect(app.repayDebt(debt, 6000, accountId: account.id), isTrue);
      expect(app.repayDebt(debt, 6000, accountId: account.id), isFalse);
      expect(
        app.repayDebt(app.debts.single, 4100, accountId: account.id),
        isFalse,
      );
      expect(app.debts.single.repaidPaise, 6000);
      expect(accountBalance(account, app.transactions), 6000);
    },
  );

  test('partial refunds cumulatively reverse exactly the rounded share', () {
    final app = _book();
    final month = DateTime.now();
    final original = LedgerTransaction(
      id: 'partial-refunds',
      workspaceId: 'me',
      title: 'Fixture',
      date: month,
      kind: TransactionKind.expense,
      split: const Split(paidByMe: true),
      postings: const [Posting('cash', -2), Posting('expense', 2)],
    );
    app.addTransaction(original);
    app.refund(original, 1);
    app.refund(original, 1);
    final signed = expenseShares(app.transactions);
    expect(signed.values.toList()..sort(), [-1, 0, 1]);
    expect(summarize(app.transactions, month).expensePaise, 0);
    expect(netSharedBalance(app.transactions, []), 0);
    expect(
      budgetSpent(
        const Budget(
          id: 'b',
          workspaceId: 'me',
          title: 'Fixture',
          limitPaise: 1000,
        ),
        app.transactions,
        month,
      ),
      0,
    );
  });
}
