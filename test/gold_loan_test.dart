import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/tracked_plan.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/full_date.dart';
import 'package:finance_app/ui/common/sub_page.dart';
import 'package:finance_app/ui/screens/gold_loans/gold_loans_screen.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  final opening = DateTime(2025, 1, 1);
  final renewal = DateTime(2026, 1, 1);
  GoldLoan fixture({int rate = 0}) => GoldLoan(
    id: 'pledge-one',
    borrower: 'Borrower A',
    lender: 'Test lender',
    opening: 1000000,
    unpaid: 80000,
    terms: [PledgeTerms(opening, rate, opening, renewal)],
  );

  test(
    'receipt splits debit once, keeps renewal and round-trips in backup',
    () {
      final app = decodeBook(null, 'Fixture'), loan = fixture();
      expect(app.createGoldLoan(loan), isTrue);
      final debit = LedgerTransaction(
        id: 'import-cash-1',
        workspaceId: 'me',
        title: 'Bank debit',
        date: opening,
        kind: TransactionKind.expense,
        postings: [
          const Posting('cash', -500000),
          const Posting('expense', 500000),
        ],
      );
      app.addTransaction(debit);
      bool pay({LedgerTransaction? match}) => app.payGoldLoan(
        loan,
        from: 'cash',
        payer: 'Payer B',
        date: opening,
        amount: 500000,
        interest: 80000,
        match: match,
      );
      expect(pay(), isFalse);
      expect(pay(match: debit), isTrue);
      expect(pay(match: debit), isFalse);
      final restored = decodeBook(encodeBook(app), 'Fixture');
      final current = restored.goldLoans.single;
      expect(current.balance(opening), (principal: 580000, interest: 0));
      expect(current.terms.single.renewal, renewal);
      expect(current.payments.single.payer, 'Payer B');
      expect(
        restored.transactions
            .where((t) => t.kind == TransactionKind.expense)
            .single
            .amountPaise,
        80000,
      );
      expect(
        restored.transactions
            .where((t) => t.kind == TransactionKind.transfer)
            .single
            .id,
        debit.id,
      );
      expect(
        accountBalance(
          restored.accounts.firstWhere((a) => a.id == 'cash'),
          restored.transactions,
        ),
        -500000,
      );
      expect(restored.goldDebitMatches('cash', 80000, opening), isEmpty);
      expect(
        () => restored.revise(restored.transactions.first, null),
        throwsStateError,
      );
    },
  );

  test('dated interest follows earlier principal and renewal rate changes', () {
    final app = decodeBook(null, 'Fixture'), loan = fixture(rate: 3650);
    expect(app.createGoldLoan(loan), isTrue);
    final later = DateTime(2025, 1, 11);
    expect(loan.balance(later), (principal: 1000000, interest: 90000));
    expect(
      app.payGoldLoan(
        loan,
        from: 'cash',
        payer: 'A',
        date: later,
        amount: 190000,
        interest: 90000,
      ),
      isTrue,
    );
    var current = app.goldLoans.single;
    final day = DateTime(2025, 1, 21);
    expect(current.balance(day), (principal: 900000, interest: 9000));
    expect(
      app.renewGoldLoan(
        current,
        PledgeTerms(day, 7300, day, renewal, paidFee: 2200, feeAccount: 'cash'),
      ),
      isTrue,
    );
    current = app.goldLoans.single;
    expect(current.terms.length, 2);
    expect(current.balance(DateTime(2025, 1, 31)), (
      principal: 900000,
      interest: 27000,
    ));
    expect(
      app.transactions
          .where((t) => t.category == 'Loan fees')
          .single
          .amountPaise,
      2200,
    );
    expect(
      app.payGoldLoan(
        current,
        from: 'cash',
        payer: 'A',
        date: DateTime(2025, 1, 31),
        amount: 920000,
        interest: 20000,
        settled: true,
      ),
      isTrue,
    );
    current = app.goldLoans.single;
    expect(current.balance(DateTime.now()), (principal: 0, interest: 0));
    expect(current.collected, isNull);
    expect(app.collectGold(current), isTrue);
    expect(app.goldLoans.single.collected, isNotNull);
  });

  test('a pledge reminds a week before its renewal and on the day', () {
    final loan = GoldLoan(
      id: 'p1',
      borrower: 'Asha',
      lender: 'SBI',
      opening: 100000,
      unpaid: 0,
      terms: [
        PledgeTerms(
          DateTime(2025, 1, 1),
          900,
          DateTime(2025, 12, 1),
          DateTime(2026, 1, 20),
        ),
      ],
    );
    final item = renewalReminder(loan);
    expect(item.id, isNot(loan.id));
    expect(reminderDays(item), [DateTime(2026, 1, 13), DateTime(2026, 1, 20)]);
    expect(reminderText(item), 'A loan is due or needs renewing soon.');
    expect(reminderText(item), isNot(contains('Asha')));
  });

  test('each bill consumes its own funding account balance in date order', () {
    final app = decodeBook(null, 'Fixture');
    app.addAccount(
      const LedgerAccount(
        id: 'bank',
        name: 'Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 800000,
      ),
    );
    final day = DateTime(2025, 1, 15);
    final rent = PlannerItem(
      id: 'rent',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Rent',
      account: 'bank',
      date: DateTime(2025, 1, 19),
      amount: 650000,
    );
    app.saveItem(rent);
    app.saveItem(
      PlannerItem(
        id: 'sip',
        workspace: 'me',
        type: PlanType.bill,
        title: 'SIP',
        account: 'bank',
        destinationAccount: 'cash',
        date: DateTime(2025, 1, 17),
        amount: 300000,
      ),
    );
    app.addTransaction(
      LedgerTransaction(
        id: 'future',
        workspaceId: 'me',
        title: 'Expected salary',
        date: DateTime(2025, 1, 18),
        kind: TransactionKind.income,
        postings: [
          const Posting('bank', 300000),
          const Posting('income', -300000),
        ],
      ),
    );
    final warning = app.paymentShortfalls(asOf: day).single;
    expect(warning.item, rent);
    expect(warning.before, 500000);
    expect(warning.shortage, 150000);
    expect(warning.expectedIncome, 300000);
    expect(
      app
          .paymentShortfalls(asOf: day, account: 'bank', extra: 200000)
          .single
          .shortage,
      350000,
    );
    expect(app.paymentShortfalls(asOf: day, account: 'cash'), isEmpty);

    // The bank already runs short, so nothing extra is safe from it.
    expect(app.coveredExtraPayment('bank', 100000, asOf: day), 0);
    app.addTransaction(
      LedgerTransaction(
        id: 'top-up',
        workspaceId: 'me',
        title: 'Top-up',
        date: day,
        kind: TransactionKind.income,
        postings: [
          const Posting('bank', 1200000),
          const Posting('income', -1200000),
        ],
      ),
    );
    expect(app.coveredExtraPayment('bank', 1500000, asOf: day), 1050000);
    expect(app.coveredExtraPayment('bank', 500000, asOf: day), 500000);
    expect(
      app.paymentShortfalls(asOf: day, account: 'bank', extra: 1050000),
      isEmpty,
    );
    expect(app.coveredExtraPayment('missing', 500000, asOf: day), 0);
  });

  test('weekly, monthly, extra and target plans use calendar dates', () {
    const balance = (principal: 100000, interest: 0);
    final start = DateTime(2025, 1, 31);
    expect(
      forecastGoldLoan(balance, 0, start, 25000)!.day,
      DateTime.utc(2025, 5, 31),
    );
    expect(
      forecastGoldLoan(balance, 0, start, 25000, extra: 50000)!.day,
      DateTime.utc(2025, 3, 31),
    );
    expect(
      forecastGoldLoan(balance, 0, start, 25000, weekly: true)!.day,
      DateTime.utc(2025, 2, 28),
    );
    expect(targetInstalment(balance, 0, start, DateTime(2025, 2, 28)), 100000);
    expect(targetInstalment(balance, 0, start, DateTime(2025, 2, 15)), isNull);
    expect(forecastGoldLoan(balance, 3650, start, 20), isNull);
  });

  test('dated payments combine with a saved monthly plan after reopening', () {
    final app = decodeBook(null, 'Fixture'), loan = fixture();
    expect(app.createGoldLoan(loan), isTrue);
    final anchor = DateTime(2025, 1, 31);
    expect(
      app.saveGoldSchedule(
        [loan.id],
        PayoffSchedule(anchor, 20000, false, {
          DateTime(2025, 2, 15): 50000,
          DateTime(2025, 2, 28): 30000,
        }),
      ),
      isTrue,
    );
    final plan = decodeBook(
      encodeBook(app),
      'Fixture',
    ).goldLoans.single.schedule!;
    const balance = (principal: 100000, interest: 0);
    expect(
      forecastGoldLoan(
        balance,
        0,
        DateTime(2025, 2, 1),
        plan.amount,
        anchor: plan.anchor,
        dated: plan.dated,
      )!.day,
      DateTime.utc(2025, 2, 28),
    );
    expect(
      forecastGoldLoan(
        balance,
        0,
        anchor,
        0,
        dated: {DateTime(2025, 2, 9): 100000},
      )!.day,
      DateTime.utc(2025, 2, 9),
    );
    expect(
      forecastGoldLoan(
        balance,
        0,
        anchor,
        0,
        dated: {DateTime(2025, 2, 9): 90000},
      ),
      isNull,
    );
  });

  test('gold pledge items retain individual weights and a 365-day renewal', () {
    final start = DateTime(2023, 3, 1);
    expect(pledgeRenewal(start), DateTime(2024, 2, 29));
    final loan = GoldLoan(
      id: 'multi',
      borrower: 'A',
      lender: 'Fixture',
      started: start,
      opening: 10000,
      unpaid: 0,
      terms: [PledgeTerms(opening, 0, opening, renewal)],
      pieces: const [(name: 'Chain', mg: 12500), (name: 'Ring', mg: 2300)],
    );
    expect(GoldLoan.fromJson(loan.updated().toJson()).pieces, loan.pieces);
    expect(GoldLoan.fromJson(loan.toJson()).startDate, start);
    final legacy = loan.toJson()
      ..remove('pieces')
      ..remove('startDate');
    expect(GoldLoan.fromJson(legacy).startDate, opening);
  });
  testWidgets('pledge screen shows the receipt and opens payment preview', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final app = decodeBook(null, 'Fixture');
    app.createGoldLoan(fixture());
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: const MaterialApp(home: GoldLoansScreen()),
      ),
    );
    await tester.tap(find.text('Borrower A · Test lender'));
    await tester.pumpAndSettle();
    final button = find.text('Record payment').last;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Payment amount'), findsOneWidget);
  });

  testWidgets(
    'loans hub and gold loans pages render summaries, badges, filters, and details without overflow',
    (tester) async {
      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final app = decodeBook(null, 'Fixture');
      final today = DateUtils.dateOnly(DateTime.now());
      app.createGoldLoan(
        GoldLoan(
          id: 'gold-1',
          borrower: 'Asha',
          lender: 'SBI',
          started: today.subtract(const Duration(days: 350)),
          pieces: const [(name: 'Bangle', mg: 16200)],
          opening: 2000000,
          unpaid: 50000,
          terms: [
            PledgeTerms(
              today.subtract(const Duration(days: 350)),
              1200,
              today.add(const Duration(days: 15)),
              today.add(const Duration(days: 15)),
            ),
          ],
        ),
      );
      app.createGoldLoan(
        GoldLoan(
          id: 'gold-2',
          borrower: 'Ravi',
          lender: 'Canara Bank',
          started: today.subtract(const Duration(days: 40)),
          pieces: const [(name: 'Ring', mg: 4000)],
          opening: 500000,
          unpaid: 0,
          terms: [
            PledgeTerms(
              today.subtract(const Duration(days: 40)),
              900,
              today.add(const Duration(days: 325)),
              today.add(const Duration(days: 325)),
            ),
          ],
        ),
      );
      app.saveItem(
        PlannerItem(
          id: 'loan-1',
          workspace: 'me',
          type: PlanType.loan,
          title: 'Car loan',
          amount: 1500000,
          basis: 120000,
          date: today.add(const Duration(days: 10)),
        ),
      );

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(theme: buildTheme(), home: const DebtsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final verticalScroll = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );

      expect(find.text('Gold loans'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Gold pledges'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Gold pledges'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Car loan'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Car loan'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Gold loans'),
        -150,
        scrollable: verticalScroll.last,
      );
      await tester.ensureVisible(find.text('Gold loans'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gold loans'));
      await tester.pumpAndSettle();

      expect(find.text('Outstanding pledges'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('All borrowers'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('All borrowers'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Asha · Bangle'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Asha · Bangle'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ravi · Ring'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Ravi · Ring'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Asha'),
        -150,
        scrollable: verticalScroll.last,
      );
      await tester.ensureVisible(find.text('Asha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Asha · Bangle'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Asha · Bangle'), findsOneWidget);
      expect(find.text('Ravi · Ring'), findsNothing);

      await tester.ensureVisible(find.text('Asha · Bangle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha · Bangle'));
      await tester.pumpAndSettle();
      expect(find.byType(GoldPledgeScreen), findsOneWidget);
      final pledgeScroll = find.descendant(
        of: find.byType(GoldPledgeScreen),
        matching: verticalScroll,
      );
      await tester.scrollUntilVisible(
        find.text('Estimate & renewal'),
        150,
        scrollable: pledgeScroll,
      );
      expect(find.text('Estimate & renewal'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pledged gold'),
        150,
        scrollable: pledgeScroll,
      );
      expect(find.text('Pledged gold'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pledge terms'),
        150,
        scrollable: pledgeScroll,
      );
      expect(find.text('Pledge terms'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Clear this loan'),
        -150,
        scrollable: pledgeScroll,
      );
      await tester.ensureVisible(find.text('Clear this loan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear this loan'));
      await tester.pumpAndSettle();
      expect(find.text('What can you pay each month?'), findsOneWidget);
      expect(find.text('You owe'), findsOneWidget);
      final payoffScroll = find.descendant(
        of: find.byType(SubPage),
        matching: verticalScroll,
      );
      await tester.scrollUntilVisible(
        find.text('Or choose when to finish'),
        150,
        scrollable: payoffScroll.last,
      );
      expect(find.text('Or choose when to finish'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Record payment').last,
        -150,
        scrollable: pledgeScroll,
      );
      await tester.ensureVisible(find.text('Record payment').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record payment').last);
      await tester.pumpAndSettle();
      expect(find.text('Loan payment'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Payment details'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Payment details'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Add pledge'));
      await tester.pumpAndSettle();
      expect(find.text('Add gold pledge'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pledge details'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Pledge details'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pledged gold'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Pledged gold'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a payment that leaves a bill short offers a smaller amount', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 2000);
    addTearDown(tester.view.reset);
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime day(int n) => DateTime(today.year, today.month, today.day + n);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'bank',
        name: 'Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 2000000,
      ),
    );
    app.saveItem(
      PlannerItem(
        id: 'rent',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Rent',
        account: 'bank',
        date: day(4),
        amount: 1500000,
      ),
    );
    for (final id in ['a', 'b']) {
      app.createGoldLoan(
        GoldLoan(
          id: id,
          borrower: id,
          lender: 'SBI',
          opening: id == 'a' ? 5000000 : 2000000,
          unpaid: 0,
          terms: [PledgeTerms(today, 1100, day(300), day(300))],
        ),
      );
    }
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const GoldLoansScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record payment').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '9000');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paying account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank').last);
    await tester.pumpAndSettle();
    final offer = find.text('Pay ₹5,000 to stay covered');
    await tester.ensureVisible(offer);
    await tester.pumpAndSettle();
    await tester.tap(offer);
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .controller
          .text,
      '5000',
    );
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('a · SBI').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear this loan'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '100');
    await tester.pumpAndSettle();
    expect(find.textContaining('too little to ever finish'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, '1000');
    await tester.pumpAndSettle();
    expect(find.text('You finish in'), findsOneWidget);

    // A choice fills the amount, and the plan saves what the field shows.
    await tester.tap(find.text('In 1 year'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save plan'));
    await tester.pumpAndSettle();
    final saved = app.goldLoans.first.schedule!;
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .controller
          .text
          .replaceAll(',', ''),
      '${saved.amount ~/ 100}',
    );
    final end = forecastGoldLoan(
      app.goldLoans.first.balance(today),
      1100,
      today,
      saved.amount,
    )!;
    expect(end.day.isAfter(nextMonth(today, 12, today.day)), isFalse);

    await tester.tap(find.text('Debt-free plan'));
    await tester.pumpAndSettle();
    expect(find.text('Pay this month'), findsOneWidget);
  });

  testWidgets('a weekly plan with a dated payment is kept until changed', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(450, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final today = DateUtils.dateOnly(DateTime.now());
    final later = DateTime(today.year, today.month, today.day + 40);
    app.createGoldLoan(
      GoldLoan(
        id: 'a',
        borrower: 'a',
        lender: 'SBI',
        opening: 5000000,
        unpaid: 0,
        terms: [PledgeTerms(today, 1100, later, later)],
      ),
    );
    app.saveGoldSchedule([
      'a',
    ], PayoffSchedule(today, 120000, true, {later: 500000}));
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const GoldPledgeScreen('a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear this loan'));
    await tester.pumpAndSettle();
    expect(find.text('What can you pay each week?'), findsOneWidget);
    expect(find.text('Payments you planned'), findsOneWidget);
    await tester.tap(find.text('Save plan'));
    await tester.pumpAndSettle();
    var plan = app.goldLoans.single.schedule!;
    expect((plan.weekly, plan.amount, plan.dated.length), (true, 120000, 1));

    await tester.tap(find.text('Pay monthly instead'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byTooltip('Remove the payment on ${fullDate(later)}'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save plan'));
    await tester.pumpAndSettle();
    plan = app.goldLoans.single.schedule!;
    expect((plan.weekly, plan.amount, plan.dated.length), (false, 520000, 0));
  });
}
