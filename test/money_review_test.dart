import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money_review.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/home/money_review_row.dart';
import 'package:finance_app/ui/screens/planner/record_planned_payment_button.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction expense(
  String id,
  DateTime day, {
  String category = 'Dining out',
  String? recipient = 'Me',
  String? refundOf,
}) => LedgerTransaction(
  id: id,
  title: id,
  date: day,
  workspaceId: 'me',
  kind: TransactionKind.expense,
  category: category,
  spentFor: recipient,
  refundOf: refundOf,
  postings: refundOf == null
      ? const [Posting('cash', -50000), Posting('expense', 50000)]
      : const [Posting('cash', 50000), Posting('expense', -50000)],
);

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('review totals only optional personal spending, after refunds', () {
    final today = DateTime(2026, 12, 15);
    final records = [
      expense('dinner', today),
      expense('delivery', today, category: 'Food delivery'),
      expense('refund', today, refundOf: 'dinner'),
      for (final category in [
        'Rent',
        'Electricity',
        'Groceries',
        'Health',
        'Education',
        'Loan interest',
        'Family',
        'Custom treat',
      ])
        expense(category, today, category: category),
      expense('family food', today, recipient: 'Mum'),
      expense('household food', today, recipient: 'Household'),
      expense('unset food', today, recipient: null),
      expense(
        'future delivery',
        DateTime(2026, 12, 16),
        category: 'Food delivery',
      ),
    ];
    expect(spendingToReview(records, today), {'Food delivery': 50000});
  });

  test('suggests one step in order, and each uncertainty silences it', () {
    final today = DateTime(2026, 12, 15);
    MoneyNextStep? step({
      bool costly = false,
      bool hidden = false,
      bool waiting = false,
      bool gap = false,
      bool missing = false,
      int daysAgo = 0,
      int cash = 200000,
      int left = 700000,
    }) => nextMoneyStep(
      today: today,
      records: [expense('record', DateTime(2026, 12, 15 - daysAgo))],
      showBalance: !hidden,
      waitingForReview: waiting,
      hasOpenGap: gap,
      missingDues: missing,
      cashAfterDues: cash,
      monthLeft: left,
      costlyDebt: () => costly,
    );
    expect(step(costly: true), MoneyNextStep.debt);
    expect(step(), MoneyNextStep.buffer);
    expect(step(cash: 600000), MoneyNextStep.save);
    expect(step(daysAgo: 7), MoneyNextStep.buffer);
    expect(step(daysAgo: 8), isNull);
    expect(step(hidden: true), isNull);
    expect(step(waiting: true), isNull);
    expect(step(gap: true), isNull);
    expect(step(missing: true), isNull);
    expect(step(cash: 99999), isNull);
    expect(step(left: 99999), isNull);
  });

  test('skip preserves the schedule terms and Undo restores this month', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final today = DateTime(2026, 12, 25);
    final item = PlannerItem(
      id: 'weekly',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Weekly activity',
      account: 'cash',
      date: DateTime(2026, 12, 20),
      amount: 20000,
      payment: const PlannedPayment(everyDays: 7, paymentsLeft: 5),
    );
    app.saveItem(item);
    final undo = app.skipPlanThisMonth(app.items.single, today: today);
    expect(undo, isNotNull);
    final moved = app.items.single;
    expect(moved.date, DateTime(2027, 1, 3));
    expect(moved.payment.paymentsLeft, 5);
    expect(moved.done, isFalse);
    expect(app.transactions, isEmpty);
    expect(app.paymentsForPlan(moved), isEmpty);
    undo!();
    expect(app.items.single.date, item.date);
    expect(app.transactions, isEmpty);
  });

  testWidgets('Matters to me hides a category and Undo brings it back', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture')
      ..addTransaction(expense('Dinner', DateTime.now()));
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const SpendingReviewScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹500'), findsOneWidget);
    await tester.tap(find.byTooltip('Matters to me · Dining out'));
    await tester.pumpAndSettle();
    expect(find.text('₹500'), findsNothing);
    expect(app.hiddenSections, contains(mattersToMeKey('Dining out')));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('₹500'), findsOneWidget);
  });

  testWidgets('Home shows the next step instead of the food tip', (
    tester,
  ) async {
    final today = DateTime.now();
    final app = decodeBook(null, 'Fixture')
      ..addTransaction(
        LedgerTransaction(
          id: 'pay',
          title: 'Sample pay',
          date: today,
          workspaceId: 'me',
          kind: TransactionKind.income,
          postings: const [Posting('income', -800000), Posting('cash', 800000)],
        ),
      )
      ..addTransaction(expense('Groceries', today, category: 'Groceries'))
      ..addTransaction(expense('Dinner', today))
      ..addTransaction(expense('Delivery', today, category: 'Food delivery'));
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(body: MoneyReviewRow()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save or invest for a goal'), findsOneWidget);
    expect(find.textContaining('Eating out ₹'), findsNothing);
    expect(find.byTooltip('Spending to review'), findsOneWidget);
    expect(tester.takeException(), isNull);
    app.toggleBalance();
    await tester.pumpAndSettle();
    expect(find.byType(MoneyReviewRow), findsOneWidget);
    expect(find.byTooltip('Spending to review'), findsNothing);
    expect(find.text('Save or invest for a goal'), findsNothing);
  });

  testWidgets('loan diversion waits for a saved repayment', (tester) async {
    final now = DateTime.now();
    const bank = LedgerAccount(
      id: 'bank',
      name: 'Bank',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 200000,
    );
    const loan = LedgerAccount(
      id: 'loan',
      name: 'Loan account',
      kind: AccountKind.liability,
      ownerId: 'me',
      openingPaise: -150000,
      icon: 'loan',
    );
    final app = decodeBook(null, 'Fixture')
      ..addAccount(bank)
      ..addAccount(loan);
    addTearDown(app.dispose);
    app.saveItem(
      PlannerItem(
        id: 'bill',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Planned purchase',
        date: now,
        account: 'bank',
        amount: 50000,
        interval: 1,
      ),
    );
    final item = app.items.single;
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(body: PlannedPaymentAlternatives(item: item)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> openLoan() async {
      await tester.tap(find.text('Pay a loan instead'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Loan account'));
      await tester.pumpAndSettle();
    }

    await openLoan();
    expect(app.transactions, isEmpty);
    expect(app.items.single.date, now);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.items.single.date, now);

    await openLoan();
    await tester.tap(find.byTooltip('Save record'));
    await tester.pumpAndSettle();
    expect(app.transactions.single.amountPaise, 50000);
    expect(accountBalance(loan, app.transactions), -100000);
    expect(app.items.single.date, nextMonth(now, 1, now.day));
    expect(app.paymentsForPlan(item), isEmpty);
  });
}
