import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sub_page.dart';
import 'package:finance_app/ui/screens/gold_loans/gold_loans_screen.dart';
import 'package:finance_app/ui/screens/planner/planner_screen.dart';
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
    final button = find.text('Preview or record payment');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Payment amount (₹)'), findsOneWidget);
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
          child: MaterialApp(
            theme: buildTheme(),
            home: const PlannerScreen(PlanType.loan),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final verticalScroll = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );

      expect(find.text('Gold loans'), findsOneWidget);
      expect(find.text('Renewal due'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Active loans'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('Active loans'), findsOneWidget);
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
        find.text('ESTIMATE & RENEWAL'),
        150,
        scrollable: pledgeScroll,
      );
      expect(find.text('ESTIMATE & RENEWAL'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('PLEDGED GOLD · 16.2 G'),
        150,
        scrollable: pledgeScroll,
      );
      expect(find.text('PLEDGED GOLD · 16.2 G'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('PLEDGE TERMS'),
        150,
        scrollable: pledgeScroll,
      );
      expect(find.text('PLEDGE TERMS'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Plan payoff'),
        -150,
        scrollable: pledgeScroll,
      );
      await tester.ensureVisible(find.text('Plan payoff'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan payoff'));
      await tester.pumpAndSettle();
      expect(find.text('Payoff planner'), findsOneWidget);
      expect(find.text('SELECTED PLEDGES'), findsOneWidget);
      final payoffScroll = find.descendant(
        of: find.byType(SubPage),
        matching: verticalScroll,
      );
      await tester.scrollUntilVisible(
        find.text('FORECAST'),
        150,
        scrollable: payoffScroll.last,
      );
      expect(find.text('FORECAST'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Preview or record payment'),
        -150,
        scrollable: pledgeScroll,
      );
      await tester.ensureVisible(find.text('Preview or record payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview or record payment'));
      await tester.pumpAndSettle();
      expect(find.text('Loan payment'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('PAYMENT DETAILS'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('PAYMENT DETAILS'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Add pledge'));
      await tester.pumpAndSettle();
      expect(find.text('Add gold pledge'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('PLEDGE DETAILS'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('PLEDGE DETAILS'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('PLEDGED GOLD'),
        150,
        scrollable: verticalScroll.last,
      );
      expect(find.text('PLEDGED GOLD'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
