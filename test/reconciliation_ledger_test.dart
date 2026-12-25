import 'package:finance_app/application/device_services.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/ui/screens/import_review/import_review.dart';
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
      final checked = app.ledger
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
      expect(app.ledger.transactionsFor('me'), hasLength(2));
    },
  );

  test(
    'both sides of one transfer reconcile independently after reopening',
    () {
      final app = _book();
      final cash = app.accounts.single;
      const bank = LedgerAccount(
        id: 'bank-fixture',
        name: 'Bank fixture',
        kind: AccountKind.asset,
        ownerId: 'me',
      );
      app.addAccount(bank);
      final debit = _read(
        '2026-11-14,Transfer out,-25.00,ref',
        withId: true,
      ).single;
      final credit = _read(
        '2026-11-14,Transfer in,25.00,ref',
        withId: true,
      ).single;
      final transfer = LedgerTransaction(
        id: 'transfer-fixture',
        workspaceId: 'me',
        title: 'Move between accounts',
        date: debit.date,
        kind: TransactionKind.transfer,
        postings: [Posting(cash.id, -2500), Posting(bank.id, 2500)],
      );
      app.addTransaction(transfer);
      expect(
        app.matchImportLine(debit, cash, transfer, 'cash.csv', sms: false),
        isTrue,
      );

      final reopened = decodeBook(encodeBook(app), 'Fixture');
      addTearDown(reopened.dispose);
      final persisted = reopened.transactions.single;
      expect(reopened.exactImportCandidates(credit, bank, sms: false), [
        persisted,
      ]);
      expect(
        reopened.matchImportLine(
          credit,
          bank,
          persisted,
          'bank.csv',
          sms: false,
        ),
        isTrue,
      );
      expect(reopened.exactImportCandidates(debit, cash, sms: false), isEmpty);
      expect(reopened.exactImportCandidates(credit, bank, sms: false), isEmpty);
      expect(reopened.transactions.single.id, transfer.id);
      expect(accountBalance(cash, reopened.transactions), -2500);
      expect(accountBalance(bank, reopened.transactions), 2500);
    },
  );

  test('amount correction keeps a manual expense already matched to SMS', () {
    final app = _book();
    final cash = app.accounts.single;
    final row = _read('2026-11-14,Transit,-27.00,ref', withId: true).single;
    final manual = LedgerTransaction(
      id: 'manual-expense',
      workspaceId: 'me',
      title: 'Transit',
      date: row.date,
      category: 'Travel',
      kind: TransactionKind.expense,
      postings: [Posting(cash.id, -2500), const Posting('expense', 2500)],
    );
    app.addTransaction(manual);
    final sms = StatementLine('sms-112', row.date, 'Debit', -2500);
    expect(app.matchImportLine(sms, cash, manual, 'SMS', sms: true), isTrue);
    final matched = app.transactions.single;
    expect(app.statementCorrectionCandidates(row, cash), [matched]);
    expect(
      app.correctStatementExpense(row, cash, matched, 'statement.csv'),
      isTrue,
    );
    expect(app.transactions.single.id, manual.id);
    expect(app.transactions.single.amountPaise, 2700);
    expect(app.transactions.single.category, 'Travel');
    expect(app.smsRecorded(sms), isTrue);
    expect(app.statementCorrectionCandidates(row, cash), isEmpty);
    expect(app.addStatementLine(row, cash, 'renamed.csv'), isFalse);
  });

  test('reference and unreferenced exports warn in both directions', () {
    final withId = _read('$_equal,ref', withId: true).single;
    final anotherRef = _read('$_equal,other-ref', withId: true).single;
    final withoutId = _read(_equal).single;

    for (final (first, second) in [(withId, withoutId), (withoutId, withId)]) {
      final app = _book();
      final account = app.accounts.single;
      // Use a different ledger description to prove that a matched reference
      // retains its original statement fingerprint after reopening.
      final manual = first
          .entry('me', account, 'manual')
          .revised(title: 'Unrelated ledger description');
      final unrelated = LedgerTransaction(
        id: 'manual-${first.key.hashCode}',
        workspaceId: 'me',
        title: manual.title,
        date: manual.date,
        kind: manual.kind,
        postings: manual.postings,
      );
      app.addTransaction(unrelated);
      expect(
        app.matchImportLine(first, account, unrelated, 'first.csv', sms: false),
        isTrue,
      );
      final reopened = decodeBook(encodeBook(app), 'Fixture');
      addTearDown(reopened.dispose);
      expect(reopened.hasStatementOverlap(second, account), isTrue);
      if (first.hasStatementReference) {
        expect(reopened.hasStatementOverlap(anotherRef, account), isFalse);
      }
    }

    final legacy = _book();
    final account = legacy.accounts.single;
    legacy.addTransaction(withId.entry('me', account, 'old.csv'));
    expect(legacy.hasStatementOverlap(withoutId, account), isTrue);
  });

  test('deleted import removes its reference evidence and may be re-added', () {
    final app = _book();
    final cash = app.accounts.single;
    final old = _read(
      '2026-11-14,Refund,25.00,income-ref',
      withId: true,
    ).single;
    final changed = _read(
      '2026-11-14,Refund,29.00,income-ref',
      withId: true,
    ).single;
    final noId = _read('2026-11-14,Refund,25.00').single;
    for (final legacy in [true, false]) {
      if (legacy) {
        app.addTransaction(old.entry('me', cash, 'old.csv'));
      } else {
        expect(app.addStatementLine(old, cash, 'old.csv'), isTrue);
      }
      expect(app.hasStatementReferenceConflict(changed, cash), isTrue);
      expect(app.hasStatementOverlap(noId, cash), isTrue);
      app.revise(app.transactions.single, null);
      expect(app.matchedImports, isEmpty);
      expect(app.hasStatementReferenceConflict(changed, cash), isFalse);
      expect(app.hasStatementOverlap(noId, cash), isFalse);
    }
    expect(app.addStatementLine(changed, cash, 'new.csv'), isTrue);
    expect(app.hasStatementReferenceConflict(changed, cash), isFalse);
    expect(app.hasStatementOverlap(noId, cash), isFalse);
    expect(app.transactions.single.amountPaise, 2900);
  });

  testWidgets('changed amount under the same bank ID blocks posting', (
    tester,
  ) async {
    final app = _book();
    final account = app.accounts.single;
    final original = _read('$_equal,ref', withId: true).single;
    final changed = _read('2026-11-14,Transit,-29.00,ref', withId: true).single;

    expect(app.addStatementLine(original, account, 'first.csv'), isTrue);
    // Manual edits should not change the immutable bank amount behind an ID.
    final existing = app.transactions.single;
    app.revise(existing, existing.revised(amount: 2900));
    expect(app.hasStatementReferenceConflict(original, account), isFalse);
    expect(app.hasStatementReferenceConflict(changed, account), isTrue);

    final reopened = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(reopened.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: BookScope(
          controller: reopened,
          child: ImportReview(
            loadStatement: () async =>
                PickedStatement(lines: [changed], source: 'revised.csv'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose statement'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('imported with a different amount'),
      findsOneWidget,
    );
    expect(find.textContaining('Already imported'), findsNothing);
    expect(find.text('Add as expense'), findsNothing);
    expect(find.text('Add separately'), findsNothing);
    expect(reopened.addStatementLine(changed, account, 'revised.csv'), isFalse);
    expect(reopened.transactions, hasLength(1));
  });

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
          home: BookScope(
            controller: app,
            child: ImportReview(
              loadStatement: () async =>
                  PickedStatement(lines: b, source: 'b.csv'),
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
      expect(find.textContaining('Already imported'), findsNothing);
      await tap('Add separately');
      await tap('Cancel');
      expect(app.transactions, hasLength(1));
      await tap('Add separately');
      await tap('Add this row');
      expect(app.transactions, hasLength(2));
      await tap('Show');
      expect(find.textContaining('Already imported'), findsOneWidget);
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
