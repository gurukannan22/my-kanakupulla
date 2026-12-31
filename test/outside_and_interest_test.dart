import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/book_merge.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/record_form.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/transactions/transactions_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  for (final (id, name, kind, icon, opening) in [
    ('bank', 'My bank', AccountKind.asset, 'bank', 10000000),
    ('loan', 'Bike loan', AccountKind.liability, 'loan', -5000000),
  ]) {
    app.addAccount(
      LedgerAccount(
        id: id,
        name: name,
        kind: kind,
        ownerId: 'me',
        icon: icon,
        openingPaise: opening,
      ),
    );
  }
  return app;
}

/// ₹1,00,000 at 2% a month.
Debt _debt({
  DebtKind kind = DebtKind.borrowed,
  DateTime? date,
  DebtInterest? interest = const DebtInterest(200, InterestPer.month),
  List<DebtPayment> payments = const [],
  int repaid = 0,
}) => Debt(
  id: 'd1',
  workspaceId: 'me',
  kind: kind,
  person: 'Mani',
  amountPaise: 10000000,
  repaidPaise: repaid,
  date: date ?? DateTime(2026, 1, 10),
  interest: interest,
  payments: payments,
);

/// The same day [months] ago, away from month ends.
DateTime _ago(int months) {
  final now = DateTime.now();
  final day = now.day > 28 ? 28 : now.day;
  return DateTime(now.year, now.month - months, day);
}

int _balance(AppController app, String id) => accountBalance(
  app.accounts.firstWhere((a) => a.id == id),
  app.transactions,
);

Future<void> _mount(
  WidgetTester tester,
  AppController app,
  Widget home, {
  double text = 1,
}) async {
  tester.view.physicalSize = const Size(400, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      key: UniqueKey(),
      controller: app,
      child: MaterialApp(
        theme: buildTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => kUseGoogleFonts = false);

  group('interest', () {
    test('runs by calendar months and by days within one', () {
      final debt = _debt();
      expect(debt.interestDue(DateTime(2026, 1, 10)), 0);
      expect(debt.interestDue(DateTime(2026, 2, 10)), 200000);
      expect(debt.interestDue(DateTime(2026, 4, 10)), 600000);
      // 14 of February's 28 days.
      expect(debt.interestDue(DateTime(2026, 2, 24)), 300000);
      expect(debt.owedOn(DateTime(2026, 2, 10)), 10200000);
    });

    test('runs by the year, also across a leap day', () {
      final debt = _debt(
        date: DateTime(2027, 6, 1),
        interest: const DebtInterest(1200, InterestPer.year),
      );
      expect(debt.interestDue(DateTime(2028, 6, 1)), 1200000);
      expect(debt.interest!.yearlyBps, 1200);
      expect(_debt().interest!.yearlyBps, 2400);
    });

    test('a debt from the 31st keeps its day', () {
      final debt = _debt(date: DateTime(2026, 1, 31));
      expect(debt.interestDue(DateTime(2026, 2, 28)), 200000);
      expect(debt.interestDue(DateTime(2026, 3, 31)), 400000);
    });

    test('follows what is left after each repayment', () {
      final debt = _debt(
        repaid: 5000000,
        payments: [
          DebtPayment(
            id: '1',
            date: DateTime(2026, 2, 10),
            principal: 5000000,
            interest: 200000,
          ),
        ],
      );
      expect(debt.interestDue(DateTime(2026, 2, 10)), 0);
      expect(debt.interestDue(DateTime(2026, 3, 10)), 100000);
    });

    test('a debt without interest owes only what is left', () {
      final debt = _debt(interest: null);
      expect(debt.owedOn(DateTime(2030)), 10000000);
      expect(debt.toJson().containsKey('interest'), isFalse);
    });
  });

  for (final kind in DebtKind.values) {
    test('repaying a ${kind.name} debt covers interest first', () {
      final app = _book()..addDebt(_debt(kind: kind, date: _ago(2)));
      final paidOn = _ago(0);
      expect(
        app.repayDebt(app.debts.single, 10400001, paidOn: paidOn),
        isFalse,
      );
      expect(
        app.repayDebt(
          app.debts.single,
          1000000,
          accountId: 'bank',
          paidOn: paidOn,
        ),
        isTrue,
      );
      final lent = kind == DebtKind.lent;
      final debt = app.debts.single;
      expect(debt.repaidPaise, 600000);
      expect(debt.interestDue(paidOn), 0);
      expect(app.recordsForDebt(debt), hasLength(2));
      final interest = app.transactions.firstWhere(
        (t) => t.id.startsWith('debt-interest-'),
      );
      expect(interest.amountPaise, 400000);
      expect(
        interest.kind,
        lent ? TransactionKind.income : TransactionKind.expense,
      );
      final month = summarize(app.transactions, paidOn);
      expect(lent ? month.incomePaise : month.expensePaise, 400000);
      expect(_balance(app, 'bank'), 10000000 + (lent ? 1000000 : -1000000));

      // Changing or deleting a part keeps the debt in step.
      app.revise(interest, interest.revised(amount: 300000));
      expect(app.debts.single.interestDue(paidOn), 100000);
      app.revise(
        app.transactions.firstWhere((t) => t.id.startsWith('debt-repay-')),
        null,
      );
      expect(app.debts.single.repaidPaise, 0);
      expect(app.debts.single.payments.single.principal, 0);

      // Paying everything closes it, and reopening keeps the terms.
      final left = app.debts.single.owedOn(paidOn);
      expect(app.repayDebt(app.debts.single, left, paidOn: paidOn), isTrue);
      expect(app.debts.single.status, DebtStatus.repaid);
      app.reopenDebt(app.debts.single);
      expect(app.debts.single.interest, isNotNull);
      expect(app.debts.single.closedDate, isNull);
    });
  }

  test('turning interest on uses the dates of earlier repayments', () {
    final app = _book()..addDebt(_debt(interest: null, date: _ago(3)));
    app.repayDebt(
      app.debts.single,
      5000000,
      accountId: 'bank',
      paidOn: _ago(1),
    );
    final debt = app.debts.single;
    expect(
      app.editDebt(
        debt,
        person: debt.person,
        amountPaise: debt.amountPaise,
        date: debt.date,
        dueDate: null,
        note: '',
        accountId: null,
        interest: const DebtInterest(200, InterestPer.month),
      ),
      isTrue,
    );
    expect(app.debts.single.payments.single.principal, 5000000);
    // Two months on the whole amount and one on half of it.
    expect(app.debts.single.interestDue(_ago(0)), 500000);
  });

  test('the debt-free plan uses the recorded rate and unpaid interest', () {
    final app = _book()..addDebt(_debt(date: _ago(2)));
    final owed = app.owedDebts(_ago(0)).firstWhere((d) => d.id == 'd1');
    expect(owed.rateBps, 2400);
    expect(owed.rateAssumed, isFalse);
    expect((owed.principal, owed.interest), (10000000, 400000));
  });

  test('repayments made on two phones are both kept', () {
    final base = encodeBook(_book()..addDebt(_debt(date: _ago(2))));
    Map<String, Object?> paid(int paise) {
      final app = decodeBook(base, 'Fixture');
      app.repayDebt(app.debts.single, paise, accountId: 'bank');
      return jsonDecode(encodeBook(app)) as Map<String, Object?>;
    }

    final merged = decodeBook(
      jsonEncode(
        mergeBooks(
          base: jsonDecode(base) as Map<String, Object?>,
          mine: paid(1000000),
          theirs: paid(2000000),
        ).book,
      ),
      'Fixture',
    );
    expect(merged.debts.single.payments, hasLength(2));
    expect(
      merged.debts.single.repaidPaise,
      merged.debts.single.payments.fold<int>(0, (s, p) => s + p.principal),
    );
  });

  group('Outside', () {
    test('moves no account and stays out of what is left this month', () {
      final app = _book();
      final now = DateTime.now();
      app.addTransaction(
        LedgerTransaction(
          id: 'u1',
          workspaceId: 'me',
          title: 'Dinner',
          date: now,
          kind: TransactionKind.expense,
          accountLabel: 'Outside',
          postings: recordPostings(
            TransactionKind.expense,
            50000,
            from: outsideAccountId,
          ),
        ),
      );
      expect(app.transactions.single.isOutside, isTrue);
      expect(_balance(app, 'bank'), 10000000);
      expect(summarize(app.transactions, now).expensePaise, 50000);
      expect(app.personalMonthMoney(now)!.left, 0);
    });

    test('is not offered to a repayment, and needs a real other side', () {
      String? problem(TransactionKind kind, String from, String? to) =>
          recordAccountProblem(
            kind: kind,
            from: from,
            to: to,
            usable: {'bank'},
          );
      const outside = outsideAccountId;
      expect(problem(TransactionKind.expense, outside, null), isNull);
      expect(problem(TransactionKind.transfer, outside, 'bank'), isNull);
      expect(problem(TransactionKind.transfer, outside, outside), isNotNull);
      expect(problem(TransactionKind.repayment, outside, null), isNotNull);
    });

    testWidgets('a past loan payment can be kept off Records', (tester) async {
      final app = _book();
      await _mount(
        tester,
        app,
        const EntryFormScreen(entry: EntryKind.transfer, toAccountId: 'loan'),
      );
      expect(find.text('Show in Records'), findsNothing);
      await _tap(tester, find.text('7').last);
      await _tap(tester, find.text('From account'));
      await _tap(tester, find.text('Outside'));
      await _tap(tester, find.text('Show in Records'));
      await _tap(tester, find.text('Save record'));

      final record = app.transactions.single;
      expect(record.offRecords, isTrue);
      expect(record.accountLabel, 'Outside → Bike loan');
      expect(_balance(app, 'loan'), -5000000 + 700);
      expect(_balance(app, 'bank'), 10000000);

      await _mount(tester, app, const Scaffold(body: TransactionsScreen()));
      expect(find.textContaining('Outside → Bike loan'), findsNothing);
      await _mount(
        tester,
        app,
        const AccountDetailScreen(accountId: 'loan', workspaceId: 'me'),
      );
      await tester.scrollUntilVisible(
        find.textContaining('Not in Records'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      // It can be shown again from its own page.
      await _mount(tester, app, EntryFormScreen.saved(record));
      expect(find.text('Outside'), findsOneWidget);
      await _tap(tester, find.text('Show in Records'));
      await _tap(tester, find.text('Save changes'));
      expect(app.transactions.single.offRecords, isFalse);
      await _mount(tester, app, const Scaffold(body: TransactionsScreen()));
      expect(find.textContaining('Outside → Bike loan'), findsOneWidget);
    });

    testWidgets('changing to a repayment drops Outside', (tester) async {
      final app = _book();
      await _mount(
        tester,
        app,
        const EntryFormScreen(entry: EntryKind.expense),
      );
      await _tap(tester, find.text('Account'));
      await _tap(tester, find.text('Outside'));
      expect(find.text('Outside'), findsOneWidget);
      await _tap(tester, find.text('Repayment'));
      expect(find.text('Outside'), findsNothing);
    });
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('a debt is added with interest and repaid at ${text}x', (
      tester,
    ) async {
      final app = _book();
      await _mount(
        tester,
        app,
        const DebtFormPage(kind: DebtKind.borrowed),
        text: text,
      );
      await tester.enterText(find.byType(TextFormField).at(0), 'Mani');
      await tester.enterText(find.byType(TextFormField).at(2), '100000');
      await tester.pumpAndSettle();
      expect(find.text('Interest rate'), findsNothing);
      await _tap(tester, find.text('With interest'));
      await _tap(tester, find.text('Save'));
      expect(app.debts, isEmpty);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Interest rate'),
        '2',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('per month on'), findsOneWidget);
      await _tap(tester, find.text('Per year'));
      expect(find.textContaining('per year on'), findsOneWidget);
      await _tap(tester, find.text('Save'));
      expect(
        app.debts.single.interest,
        const DebtInterest(200, InterestPer.year),
      );
      await _mount(tester, app, const DebtsScreen(), text: text);
      await tester.scrollUntilVisible(
        find.text('Interest 2% per year'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, find.text('Record repayment'));
      expect(find.textContaining('Principal'), findsOneWidget);
      await _tap(tester, find.text('Record'));
      expect(app.debts.single.status, DebtStatus.repaid);
    });
  }
}
