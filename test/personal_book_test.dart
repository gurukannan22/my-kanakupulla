import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart' as x;
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/backup.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/application/personal_sync_policy.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('auto-post catches up once and leaves future occurrences scheduled', () {
    final app = decodeBook(null, 'A');
    app.saveItem(
      PlannerItem(
        id: 'due',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Rent',
        amount: 100,
        account: 'cash',
        date: DateTime(2028, 1, 31),
        anchorDay: 31,
        interval: 1,
        autoPost: true,
      ),
    );
    app.recordDueBills(DateTime(2028, 3, 1));
    app.recordDueBills(DateTime(2028, 3, 1));
    expect(app.transactions.length, 2);
    expect(app.items.single.date, DateTime(2028, 3, 31));
  });
  PlannerItem staleBillWithJanuaryPayment(AppController app) {
    final due = DateTime(2028, 1, 31);
    final bill = PlannerItem(
      id: 'rent',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Rent',
      amount: 10000,
      account: 'cash',
      date: due,
      interval: 1,
      autoPost: true,
    );
    app.saveItem(bill);
    expect(app.recordPlan(bill), isTrue);
    // Simulate a restored snapshot with its ledger ahead of the schedule.
    app.saveItem(bill);
    return bill;
  }

  test('automatic bills resume catch-up past an already-posted occurrence', () {
    final original = decodeBook(null, 'A');
    addTearDown(original.dispose);
    staleBillWithJanuaryPayment(original);
    final app = decodeBook(encodeBook(original), 'A');
    addTearDown(app.dispose);
    final checkedOn = DateTime(2028, 3, 1);
    final before = app.durableRevision;

    app.recordDueBills(checkedOn);

    expect(
      app.transactions.map((t) => t.date),
      unorderedEquals([DateTime(2028, 1, 31), DateTime(2028, 2, 29)]),
    );
    expect(app.items.single.date, DateTime(2028, 3, 31));
    expect(app.durableRevision, before + 1);

    app.recordDueBills(checkedOn);
    expect(app.transactions.length, 2);
    expect(app.durableRevision, before + 1);
  });

  test('manual bill recovery saves the schedule without another payment', () {
    final app = decodeBook(null, 'A');
    addTearDown(app.dispose);
    final bill = staleBillWithJanuaryPayment(app);
    final before = app.durableRevision;

    expect(app.recordPlan(bill), isFalse);
    expect(app.durableRevision, before + 1);
    final restored = decodeBook(encodeBook(app), 'A');
    addTearDown(restored.dispose);
    expect(restored.transactions.length, 1);
    expect(restored.items.single.date, DateTime(2028, 2, 29));
  });

  test(
    'scheduled card transfers survive restore and never count as spending',
    () {
      final app = decodeBook(null, 'A');
      app.addAccount(
        const LedgerAccount(
          id: 'card',
          name: 'Credit card',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'card',
          openingPaise: -10000,
        ),
      );
      app.saveItem(
        PlannerItem(
          id: 'card-payment',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Pay credit card',
          account: 'cash',
          destinationAccount: 'card',
          amount: 4000,
          date: DateTime(2028, 1, 31),
          interval: 1,
          autoPost: true,
        ),
      );

      final restored = decodeBook(encodeBook(app), 'A');
      final due = DateTime(2028, 1, 31);
      restored.recordDueBills(due);
      restored.recordDueBills(due);

      final payment = restored.transactions.single;
      expect(payment.kind, TransactionKind.transfer);
      expect(payment.postings.map((p) => p.accountId), ['cash', 'card']);
      expect(payment.postings.map((p) => p.amountPaise), [-4000, 4000]);
      expect(summarize(restored.transactions, due).expensePaise, 0);
      expect(restored.items.single.destinationAccount, 'card');
      expect(restored.items.single.date, DateTime(2028, 2, 29));
    },
  );

  test('foreign amounts restore alongside the INR ledger amount', () {
    final app = decodeBook(null, 'A');
    final date = DateTime(2026, 12, 1);
    final original = ForeignAmount.parse(ForeignCurrency.usd, '12.34')!;
    app.addTransaction(
      LedgerTransaction(
        id: 'foreign-record',
        workspaceId: 'me',
        title: 'Subscription',
        date: date,
        kind: TransactionKind.expense,
        foreignAmount: original,
        postings: const [Posting('cash', -110000), Posting('expense', 110000)],
      ),
    );

    final restored = decodeBook(encodeBook(app), 'A');
    final record = restored.transactions.single;
    expect(record.foreignAmount?.display, 'USD 12.34');
    expect(
      record.revised(category: 'Software').foreignAmount?.minorUnits,
      1234,
    );
    expect(summarize(restored.transactions, date).expensePaise, 110000);
    expect(ForeignAmount.parse(ForeignCurrency.jpy, '100.10'), isNull);
  });

  test('goal pause and reached date survive a book restore', () {
    final app = decodeBook(null, 'A');
    final goal = Goal(
      id: 'goal',
      workspaceId: 'me',
      title: 'Emergency fund',
      savedPaise: 250,
      targetPaise: 1001,
      targetDate: DateTime(2026, 12, 9),
      detail: '',
    );
    app.addGoal(goal);
    expect(goal.weeklyTargetPaise(DateTime(2026, 12, 1)), 376);
    app.setGoalPaused(goal, true);

    final restored = decodeBook(encodeBook(app), 'A');
    final paused = restored.goals.single;
    expect(paused.paused, isTrue);
    expect(paused.weeklyTargetPaise(DateTime(2026, 12, 1)), isNull);
    restored.contribute(paused, 100);
    expect(restored.goals.single.savedPaise, 250);

    restored.setGoalPaused(paused, false);
    restored.contribute(restored.goals.single, 751);
    final reached = decodeBook(encodeBook(restored), 'A').goals.single;
    expect(reached.completed, isTrue);
    expect(reached.reachedDate, isNotNull);
  });

  test('marking a goal reached preserves partial savings after restore', () {
    final app = decodeBook(null, 'A');
    const goal = Goal(
      id: 'early-goal',
      workspaceId: 'me',
      title: 'Holiday',
      savedPaise: 8900,
      targetPaise: 10000,
      detail: '',
    );
    app.addGoal(goal);
    app.markGoalReached(goal);
    final restored = decodeBook(encodeBook(app), 'A');
    expect(restored.goals.single.completed, isTrue);
    expect(restored.goals.single.paused, isFalse);
    expect(restored.goals.single.savedPaise, 8900);
    expect(restored.goals.single.reachedDate, isNotNull);
  });

  test('sync detects concurrent edits before uploading', () {
    expect(
      syncAction(localChanged: true, remoteChanged: true),
      SyncAction.conflict,
    );
    expect(
      syncAction(localChanged: false, remoteChanged: true),
      SyncAction.download,
    );
    expect(
      syncAction(localChanged: true, remoteChanged: false),
      SyncAction.upload,
    );
    expect(
      syncAction(localChanged: false, remoteChanged: false),
      SyncAction.current,
    );
  });
  test('new personal book has no example transactions and isolation survives a restart', () {
    final a = decodeBook(null, 'A'), b = decodeBook(null, 'B');
    final bill = PlannerItem(
      id: 'rent',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Rent',
      amount: 10001,
      account: 'cash',
      date: DateTime(2028, 1, 31),
      anchorDay: 31,
      interval: 1,
    );
    a.saveItem(bill);
    expect(a.recordPlan(bill), isTrue);
    expect(a.recordPlan(bill), isFalse);
    expect(a.items.single.date, DateTime(2028, 2, 29));
    final next = decodeBook(encodeBook(a), 'A');
    expect(next.recordPlan(next.items.single), isTrue);
    expect(next.items.single.date, DateTime(2028, 3, 31));
    expect(netWorth(next.accounts, next.transactions), -20002);
    expect(b.transactions, isEmpty);
    expect(b.items, isEmpty);
  });
  test('rules, budget periods, revision history and partial refunds survive restore', () {
    final app = decodeBook(null, 'A');
    app.saveItem(
      const PlannerItem(
        id: 'r',
        workspace: 'me',
        type: PlanType.rule,
        title: 'cafe',
        note: 'Dining',
      ),
    );
    final date = DateTime.now();
    final t = StatementLine(
      'coffee',
      date,
      'Cafe',
      -1050,
    ).entry('me', app.accounts.first, 'CSV');
    app.addTransaction(t);
    final original = app.transactions.single;
    app.refund(original, 50);
    expect(() => app.refund(original, 1001), throwsStateError);
    final edited = original.revised(title: 'Coffee', labels: ['work']);
    app.revise(original, edited);
    expect(() => app.revise(edited, null), throwsStateError);
    final restored = decodeBook(encodeBook(app), 'A');
    final budget = Budget(
      id: 'q',
      workspaceId: 'me',
      title: 'Dining',
      limitPaise: 2000,
      category: 'Dining',
      periodMonths: 3,
    );
    expect(budgetSpent(budget, restored.transactions, date), 1000);
    expect(summarize(restored.transactions, date).expensePaise, 1000);
    expect(
      restored.transactions.singleWhere((t) => t.refundOf == null).labels,
      ['work'],
    );
    expect(restored.history, isNotEmpty);
  });
  test('loan repayments charge interest as spending and reduce principal via transfer', () {
    final app = decodeBook(null, 'A');
    app.addAccount(
      const LedgerAccount(
        id: 'loan',
        name: 'Loan',
        kind: AccountKind.liability,
        ownerId: 'me',
        openingPaise: -5000,
      ),
    );
    const item = PlannerItem(
      id: 'l',
      workspace: 'me',
      type: PlanType.loan,
      title: 'Loan',
      amount: 5000,
      basis: 100,
    );
    app.saveItem(item);
    app.repay(item, 600, 'cash', 'loan');
    app.repay(item, 600, 'cash', 'loan');
    expect(app.items.single.amount, 4500);
    expect(app.items.single.basis, 0);
    expect(app.transactions.length, 2);
    expect(summarize(app.transactions, DateTime.now()).expensePaise, 100);
  });
  test('statement preserves duplicate rows, matches without adding and rejects bad dates', () {
    Uint8List bytes(String s) => utf8.encode(s);
    const header = 'Date,Description,Amount\n';
    final lines = parseStatement(
      'csv',
      bytes(
        '${header}2026-11-03,"Coffee, tea",-10.50\n2026-11-03,"Coffee, tea",-10.50',
      ),
    );
    expect(lines.map((l) => l.key).toSet().length, 2);
    expect(lines.first.signed, -1050);
    expect(
      () => parseStatement('csv', bytes('${header}2026-02-30,Invalid,10')),
      throwsFormatException,
    );
    final app = decodeBook(null, 'A');
    final t = lines.first.entry('me', app.accounts.first, 'test.csv');
    app.addTransaction(t);
    app.matchImport('sms-1', t, 'SMS');
    expect(decodeBook(encodeBook(app), 'A').matchedImports['sms-1'], t.id);
    expect(app.transactions.length, 1);
  });
  test('reads a generated spreadsheet and a supported text PDF', () {
    final book = x.Excel.createExcel();
    final sheet = book[book.getDefaultSheet()!];
    sheet.appendRow([
      for (final h in ['Date', 'Description', 'Amount']) x.TextCellValue(h),
    ]);
    sheet.appendRow([
      x.DateCellValue(year: 2026, month: 11, day: 3),
      x.TextCellValue('Bus'),
      x.DoubleCellValue(-12.5),
    ]);
    expect(
      parseStatement('xlsx', Uint8List.fromList(book.encode()!)).single.signed,
      -1250,
    );
    expect(parsePdfText('2026-11-03 Bus -12.50').single.signed, -1250);
  });
  test(
    'encrypted backup round-trips and rejects incorrect passphrase',
    () async {
      const pass = 'example test passphrase';
      final encrypted = await sealBackup(('personal purchase', pass));
      expect(encrypted, isNot(contains('personal purchase')));
      expect(await openBackup((encrypted, pass)), 'personal purchase');
      await expectLater(
        openBackup((encrypted, 'wrong password')),
        throwsA(anything),
      );
    },
  );
}
