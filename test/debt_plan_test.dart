import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/debt_plan.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/menu_row.dart';
import 'package:finance_app/ui/screens/debt_plan/debt_plan_screen.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/ui/screens/reports/stat_charts.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2027, 1, 1);

OwedDebt _debt(
  String id,
  int principal, {
  int rate = 0,
  int payment = 0,
  int interest = 0,
  int paid = 0,
  int renewalFee = 0,
  DateTime? due,
  Map<DateTime, int> dated = const {},
  bool overdue = false,
  DebtSource source = DebtSource.loan,
}) => OwedDebt(
  id: id,
  name: id,
  source: source,
  principal: principal,
  interest: interest,
  rateBps: rate,
  payment: payment,
  paidThisMonth: paid,
  renewalFee: renewalFee,
  due: due,
  dated: dated,
  overdue: overdue,
);

DebtPayoff? _plan(
  List<OwedDebt> debts,
  int monthly, {
  PayFirst first = PayFirst.interest,
  bool rollOver = true,
  int once = 0,
}) => planDebts(
  debts,
  today: _today,
  monthly: monthly,
  first: first,
  rollOver: rollOver,
  once: once,
);

void main() {
  testWidgets('the payoff chart drops a selection after the forecast shrinks', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(450, 3500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'loan',
        name: 'Test loan',
        ownerId: 'me',
        kind: AccountKind.liability,
        icon: 'loan',
        openingPaise: -1000000,
      ),
    );
    const plan = DebtPlan(monthly: 100000, rates: {'loan': 0});
    app.saveDebtPlan(plan);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const DebtPlanScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('More choices'));
    await tester.pumpAndSettle();
    final finder = find.byType(StatChart, skipOffstage: false);
    final chart = tester.widget<StatChart>(finder);
    chart.onSelected(chart.slots.length - 1);
    await tester.pumpAndSettle();
    app.addTransaction(
      LedgerTransaction(
        id: 'repay',
        workspaceId: 'me',
        title: 'Repay',
        date: DateTime.now(),
        kind: TransactionKind.transfer,
        postings: const [Posting('cash', -700000), Posting('loan', 700000)],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      app.owedDebts(DateTime.now(), includePaid: true).single.paidThisMonth,
      700000,
    );
    expect(tester.takeException(), isNull);
    expect(tester.widget<StatChart>(finder).selected, isNull);
  });

  test('the book keeps a paid-off loan for the current plan budget', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'cleared',
        name: 'Cleared loan',
        ownerId: 'me',
        kind: AccountKind.liability,
        icon: 'loan',
        openingPaise: -100000,
      ),
    );
    app.addTransaction(
      LedgerTransaction(
        id: 'cleared-payment',
        title: 'Loan payment',
        workspaceId: 'me',
        date: _today,
        kind: TransactionKind.transfer,
        postings: const [Posting('cash', -100000), Posting('cleared', 100000)],
      ),
    );
    expect(app.owedDebts(_today), isEmpty);
    final debt = app.owedDebts(_today, includePaid: true).single;
    expect((debt.owed, debt.paidThisMonth), (0, 100000));
  });

  group('the plan', () {
    test('clears an interest-free debt in equal payments from today', () {
      final p = _plan([_debt('a', 1200000)], 100000)!;
      expect(p.interest, 0);
      expect(p.steps, hasLength(12));
      expect(p.day, DateTime.utc(2027, 12, 1));
      expect(p.now, {'a': 100000});
    });

    test('charges daily interest on what is left', () {
      // 36.5% a year is 0.1% a day: ₹5,000 for 31 days is ₹155, then ₹155 for
      // 28 days is ₹4.34.
      final p = _plan([_debt('a', 1000000, rate: 3650)], 500000)!;
      expect(p.steps.map((s) => s.owed), [500000, 15500, 0]);
      expect(p.interest, 15500 + 434);
      expect(p.day, DateTime.utc(2027, 3, 1));
    });

    test('agrees with the forecast of a single gold pledge', () {
      final p = _plan([
        _debt(
          'a',
          5000000,
          rate: 1150,
          interest: 123400,
          source: DebtSource.pledge,
        ),
      ], 300000)!;
      final single = forecastGoldLoan(
        (principal: 5000000, interest: 123400),
        1150,
        _today,
        300000,
        extra: 300000,
      )!;
      expect(p.day, single.day);
      expect(p.interest, single.interest);
    });

    test('moves the payment of a cleared debt to the next one', () {
      final debts = [
        _debt('small', 200000, payment: 100000),
        _debt('big', 600000, payment: 100000),
      ];
      final only = _plan(debts, 0, rollOver: false)!;
      final rolled = _plan(debts, 200000)!;
      expect(only.day, DateTime.utc(2027, 6, 1));
      expect(rolled.day, DateTime.utc(2027, 4, 1));
      expect(rolled.cleared.keys, ['small', 'big']);
    });

    test(
      'highest interest first costs least, smallest first ends one sooner',
      () {
        final debts = [
          _debt('loan', 3000000, rate: 1200, payment: 100000),
          _debt('card', 8000000, rate: 4500, payment: 400000),
        ];
        final rate = _plan(debts, 1000000)!;
        final size = _plan(debts, 1000000, first: PayFirst.smallest)!;
        expect(rate.interest, lessThan(size.interest));
        expect(rate.cleared.keys.first, 'card');
        expect(size.cleared.keys.first, 'loan');
        expect(rate.now, {'card': 900000, 'loan': 100000});
      },
    );

    test('a card adds unpaid interest to its balance and can never end', () {
      expect(
        _plan([
          _debt(
            'c',
            1000000,
            rate: 4500,
            payment: 30000,
            source: DebtSource.card,
          ),
        ], 30000),
        isNull,
      );
    });

    test('what is already paid this month is not asked for again', () {
      final p = _plan([
        _debt('a', 1000000, payment: 100000, paid: 100000),
        _debt('b', 1000000, payment: 50000),
      ], 200000)!;
      expect(p.now, {'a': 50000, 'b': 50000});
      expect(p.steps[1].owed, p.steps[0].owed - 200000);
    });

    test('included cleared debts still use this month’s budget', () {
      final debts = [
        _debt('cleared', 0, paid: 100000),
        _debt('open', 100000),
        const OwedDebt(
          id: 'excluded',
          name: 'Excluded',
          source: DebtSource.loan,
          principal: 0,
          rateBps: 0,
          paidThisMonth: 50000,
          included: false,
        ),
      ];
      expect(_plan(debts, 100000)!.now, isEmpty);
      expect(monthlyToFinishBy(debts, today: _today, target: _today), 200000);
    });

    test('a renewal gap includes interest after the monthly payment day', () {
      final p = _plan([
        _debt(
          'pledge',
          365000,
          rate: 1000,
          interest: 3000,
          source: DebtSource.pledge,
          due: DateTime(2027, 1, 20),
        ),
      ], 4000)!;
      expect(p.gaps.first.interest, 4900);
      expect(p.gaps.first.short, 900);
    });

    test('warns when interest due at a renewal is more than is free', () {
      final debts = [
        _debt('card', 5000000, rate: 4500, source: DebtSource.card),
        _debt(
          'pledge',
          20000000,
          rate: 1200,
          interest: 1800000,
          source: DebtSource.pledge,
          due: DateTime(2027, 3, 20),
        ),
      ];
      final short = _plan(debts, 1000000)!;
      expect(short.gaps.first.debt.id, 'pledge');
      expect(short.gaps.first.day, DateTime.utc(2027, 3, 20));
      expect(short.gaps.first.short, short.gaps.first.interest - 1000000);
      expect(_plan(debts, 30000000)!.gaps, isEmpty);
    });

    test('a one-time payment and a target date', () {
      final debts = [_debt('a', 10000000, rate: 1200)];
      final base = _plan(debts, 500000)!;
      final lump = _plan(debts, 500000, once: 2000000)!;
      expect(lump.now, {'a': 2500000});
      expect(lump.interest, lessThan(base.interest));
      final target = DateTime(2028, 1, 1);
      final needed = monthlyToFinishBy(debts, today: _today, target: target)!;
      expect(
        _plan(
          debts,
          needed,
        )!.day.isAfter(DateTime.utc(target.year, target.month, target.day)),
        isFalse,
      );
      expect(
        planDebts(debts, today: _today, monthly: needed - 1, until: target),
        isNull,
      );
    });

    test('words and steps', () {
      expect(monthsInWords(0), isNull);
      expect(monthsInWords(1), '1 month');
      expect(monthsInWords(27), '2 years 3 months');
      expect(extraSteps(2000000), [200000, 500000, 1000000]);
      expect(extraSteps(100000000000), hasLength(3));
    });
  });

  test('the book gives every debt once, with what is known about it', () {
    final app = _book();
    addTearDown(app.dispose);
    final today = DateUtils.dateOnly(DateTime.now());
    final debts = {for (final d in app.owedDebts(today)) d.name: d};
    expect(debts.keys, {
      'Asha · Bangle',
      'Asha · Chain',
      'SBI Card',
      'Axis Card',
      'Bike loan',
      'Ravi',
    });
    final card = debts['SBI Card']!;
    expect((card.rateBps, card.rateAssumed), (assumedCardRateBps, true));
    expect((card.payment, card.paymentAssumed), (320000, true));
    expect(card.included, isTrue, reason: 'an old balance is carried');
    expect(
      debts['Axis Card']!.included,
      isFalse,
      reason: 'only recent purchases, still free of interest',
    );
    final loan = debts['Bike loan']!;
    expect((loan.payment, loan.paymentAssumed), (450000, false));
    expect((loan.rateBps, loan.rateAssumed), (1300, true));
    final pledge = debts['Asha · Bangle']!;
    expect((pledge.rateBps, pledge.rateAssumed), (1080, false));
    expect(debts['Ravi']!.rateBps, 0);

    app.saveDebtPlan(
      app.debtPlan
          .copyWith(monthly: 3000000)
          .withDebt(card.id, rate: 4200, payment: 500000, include: false),
    );
    final set = app.owedDebts(today).firstWhere((d) => d.id == card.id);
    expect((set.rateBps, set.rateAssumed), (4200, false));
    expect((set.payment, set.included), (500000, false));

    final reopened = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(reopened.dispose);
    expect(reopened.debtPlan.toJson(), app.debtPlan.toJson());
  });

  test('spare money keeps a month of spending and planned payments', () {
    final app = _book();
    addTearDown(app.dispose);
    final today = DateUtils.dateOnly(DateTime.now());
    // Income ₹90,000 and spending ₹50,000 in each finished month.
    expect(app.usualMonthlyLeft(today), 4000000);
    final spare = app.spareMoney(today)!;
    expect(spare.account.id, 'bank');
    final held = accountBalance(spare.account, app.transactions);
    expect(
      spare.amount,
      lessThanOrEqualTo(held - 5000000 - 450000),
      reason: 'spending and the EMI stay covered',
    );
  });

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 2.0),
  ]) {
    testWidgets('the screen plans, compares and changes ($name)', (
      tester,
    ) async {
      kUseGoogleFonts = false;
      K.light = !dark;
      addTearDown(() => K.light = true);
      await _loadFonts();
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = Size(800, scale > 1 ? 14000 : 8000);
      addTearDown(tester.view.reset);
      final app = _book();
      addTearDown(app.dispose);
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: RepaintBoundary(
            key: _frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(dark ? Brightness.dark : Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const DebtsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Debt-free plan'));
      await tester.pumpAndSettle();
      expect(find.byType(DebtPlanScreen), findsOneWidget);
      await _capture(tester, 'plan-start-$name');
      expect(find.text('Not in this plan'), findsNothing);
      expect(find.bySemanticsLabel('Include Axis Card'), findsOneWidget);

      await tester.tap(find.text('Set monthly amount'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, '30000');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.debtPlan.monthly, 3000000);
      expect(find.text('Debt-free by'), findsOneWidget);
      expect(find.text('Extra money goes to SBI Card first'), findsOneWidget);
      await _capture(tester, 'plan-$name');

      expect(find.text('Which one first'), findsNothing);
      await tester.tap(find.text('More choices'));
      await tester.pumpAndSettle();
      expect(find.text('Not in this plan'), findsOneWidget);
      await _capture(tester, 'plan-more-$name');
      await tester.tap(find.text('Smallest balance'));
      await tester.pumpAndSettle();
      expect(app.debtPlan.first, PayFirst.smallest);

      await tester.tap(find.widgetWithText(MenuRow, 'SBI Card').first);
      await tester.pumpAndSettle();
      await _capture(tester, 'terms-$name');
      await tester.enterText(find.byType(EditableText).first, '42');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.debtPlan.rates['sbi'], 4200);
      expect(find.text('Add the interest rate of Bike loan'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tester.tap(find.widgetWithText(MenuRow, 'Asha · Chain').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Asha · Chain'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear this loan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, '10000');
      await tester.pumpAndSettle();
      expect(find.text('You finish in'), findsOneWidget);
      await _capture(tester, 'pledge-$name');
      expect(tester.takeException(), isNull);
    });
  }

  group('KANA-84 debt-free plan fixes', () {
    test(
      '1. reversed EMI does not count as paid, real second payment does',
      () {
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        app
          ..addAccount(
            const LedgerAccount(
              id: 'bank',
              name: 'Bank',
              ownerId: 'me',
              kind: AccountKind.asset,
              openingPaise: 5000000,
            ),
          )
          ..addAccount(
            const LedgerAccount(
              id: 'cash',
              name: 'Cash',
              ownerId: 'me',
              kind: AccountKind.asset,
              openingPaise: 2000000,
            ),
          )
          ..addAccount(
            const LedgerAccount(
              id: 'loan',
              name: 'Home loan',
              ownerId: 'me',
              kind: AccountKind.liability,
              icon: 'loan',
              openingPaise: -10000000,
            ),
          )
          ..addAccount(
            const LedgerAccount(
              id: 'card',
              name: 'Test Card',
              ownerId: 'me',
              kind: AccountKind.liability,
              icon: 'card',
              openingPaise: -5000000,
            ),
          );
        void tx(
          String id,
          DateTime date,
          TransactionKind kind,
          String from,
          String to,
          int amount,
        ) => app.addTransaction(
          LedgerTransaction(
            id: id,
            workspaceId: 'me',
            title: id,
            date: date,
            kind: kind,
            postings: [Posting(from, -amount), Posting(to, amount)],
          ),
        );

        // Earlier draw of the same amount does not cancel a later EMI.
        tx(
          'draw-early',
          DateTime(2027, 1, 2),
          TransactionKind.transfer,
          'loan',
          'bank',
          1000000,
        );
        // EMI paid on the 5th and bounced back to the same bank on the 6th.
        tx(
          'emi-1',
          DateTime(2027, 1, 5),
          TransactionKind.transfer,
          'bank',
          'loan',
          1000000,
        );
        tx(
          'emi-1-rev',
          DateTime(2027, 1, 6),
          TransactionKind.transfer,
          'loan',
          'bank',
          1000000,
        );
        expect(
          app
              .owedDebts(DateTime(2027, 1, 7))
              .firstWhere((d) => d.id == 'loan')
              .paidThisMonth,
          0,
        );

        // Real retry on the 8th counts; a larger loan draw does not cancel it.
        tx(
          'emi-2',
          DateTime(2027, 1, 8),
          TransactionKind.transfer,
          'bank',
          'loan',
          1000000,
        );
        tx(
          'draw-big',
          DateTime(2027, 1, 9),
          TransactionKind.transfer,
          'loan',
          'bank',
          5000000,
        );
        // Transfer to a different asset account does not cancel the bank EMI.
        tx(
          'draw-cash',
          DateTime(2027, 1, 10),
          TransactionKind.transfer,
          'loan',
          'cash',
          1000000,
        );
        expect(
          app
              .owedDebts(DateTime(2027, 1, 11))
              .firstWhere((d) => d.id == 'loan')
              .paidThisMonth,
          1000000,
        );

        // A genuine second payment in the same month counts too.
        tx(
          'emi-3',
          DateTime(2027, 1, 15),
          TransactionKind.transfer,
          'bank',
          'loan',
          1000000,
        );
        expect(
          app
              .owedDebts(DateTime(2027, 1, 16))
              .firstWhere((d) => d.id == 'loan')
              .paidThisMonth,
          2000000,
        );

        // A card purchase never counts as reversing a card payment.
        tx(
          'card-pay',
          DateTime(2027, 1, 5),
          TransactionKind.transfer,
          'bank',
          'card',
          500000,
        );
        tx(
          'card-spend',
          DateTime(2027, 1, 6),
          TransactionKind.expense,
          'card',
          'expense',
          500000,
        );
        expect(
          app
              .owedDebts(DateTime(2027, 1, 16))
              .firstWhere((d) => d.id == 'card')
              .paidThisMonth,
          500000,
        );
      },
    );

    test('2. direct borrowed-money repayments do not count as paid from own pocket', () {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      final asOf = DateTime(2026, 1, 15);
      app
        ..addAccount(
          const LedgerAccount(
            id: 'loan',
            name: 'Top-up loan',
            ownerId: 'me',
            kind: AccountKind.liability,
            icon: 'loan',
            openingPaise: -5000000,
          ),
        )
        ..addAccount(
          const LedgerAccount(
            id: 'card',
            name: 'Old Card',
            ownerId: 'me',
            kind: AccountKind.liability,
            icon: 'card',
            openingPaise: -5000000,
          ),
        )
        ..addTransaction(
          LedgerTransaction(
            id: 'loan-to-card',
            workspaceId: 'me',
            title: 'Balance transfer',
            date: asOf,
            kind: TransactionKind.transfer,
            postings: const [
              Posting('loan', -2000000),
              Posting('card', 2000000),
            ],
          ),
        );
      final borrowed = Debt(
        id: 'friend',
        workspaceId: 'me',
        kind: DebtKind.borrowed,
        person: 'Meera',
        amountPaise: 1000000,
        date: DateTime(2025, 12, 1),
      );
      app.addDebt(borrowed);
      final paid = app.repayDebt(
        borrowed,
        300000,
        accountId: 'card',
        paidOn: asOf,
      );
      expect(paid, isTrue);

      final debts = {for (final d in app.owedDebts(asOf)) d.id: d};
      expect(debts['card']!.paidThisMonth, 0);
      expect(debts['friend']!.paidThisMonth, 0);
    });

    testWidgets(
      '3. left-out card is named next to the date with one tap to include it',
      (tester) async {
        kUseGoogleFonts = false;
        tester.view.physicalSize = const Size(450, 2200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final app = _book();
        addTearDown(app.dispose);
        app.saveDebtPlan(const DebtPlan(monthly: 3000000));
        final today = DateUtils.dateOnly(DateTime.now());
        final axisBefore = app
            .owedDebts(today)
            .firstWhere((d) => d.id == 'axis');
        expect(
          axisBefore.included,
          isFalse,
          reason: '50-day rule stays intact',
        );

        await tester.pumpWidget(
          BookScope(
            controller: app,
            child: MaterialApp(
              theme: buildTheme(),
              home: const DebtPlanScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Shown in the header next to the debt-free date with its balance.
        expect(find.textContaining('Axis Card'), findsWidgets);
        expect(find.textContaining('2,300'), findsWidgets);
        await tester.tap(find.bySemanticsLabel('Include Axis Card'));
        await tester.pumpAndSettle();

        expect(app.debtPlan.included['axis'], isTrue);
        expect(
          app.owedDebts(today).firstWhere((d) => d.id == 'axis').included,
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );

    test('4. borrowed money part-paid this month subtracts paid once', () {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      final asOf = DateTime(2026, 1, 15);
      app.addAccount(
        const LedgerAccount(
          id: 'bank',
          name: 'Bank',
          ownerId: 'me',
          kind: AccountKind.asset,
          openingPaise: 10000000,
        ),
      );

      // (a) Non-overdue: ₹20,000 due across 2 payment days (₹10,000/month).
      // After paying ₹4,000 this month, this month asks for ₹6,000.
      final spread = Debt(
        id: 'spread',
        workspaceId: 'me',
        kind: DebtKind.borrowed,
        person: 'Arjun',
        amountPaise: 2000000,
        date: DateTime(2025, 11, 15),
        dueDate: DateTime(2026, 2, 15),
      );
      app.addDebt(spread);
      expect(
        app.repayDebt(spread, 400000, accountId: 'bank', paidOn: asOf),
        isTrue,
      );
      final spreadDebt = app
          .owedDebts(asOf)
          .firstWhere((d) => d.id == 'spread');
      expect(spreadDebt.overdue, isFalse);
      expect(spreadDebt.payment, 1000000);
      expect(spreadDebt.paidThisMonth, 400000);
      expect(nextPaymentDue(spreadDebt, asOf), 600000);
      expect(
        planDebts([spreadDebt], today: asOf, monthly: 1000000)!.now['spread'],
        600000,
      );

      // (b) Overdue: ₹15,000 left at start of month, ₹5,000 paid this month.
      final ravi = Debt(
        id: 'ravi-late',
        workspaceId: 'me',
        kind: DebtKind.borrowed,
        person: 'Ravi',
        amountPaise: 1500000,
        date: DateTime(2025, 11, 15),
        dueDate: DateTime(2026, 1, 5),
      );
      app.addDebt(ravi);
      final full = app.owedDebts(asOf).firstWhere((d) => d.id == 'ravi-late');
      expect(full.overdue, isTrue);
      expect(full.payment, 1500000);
      expect(regularPayments([full]), 1500000);

      expect(
        app.repayDebt(ravi, 500000, accountId: 'bank', paidOn: asOf),
        isTrue,
      );
      final after = app.owedDebts(asOf).firstWhere((d) => d.id == 'ravi-late');
      expect(after.overdue, isTrue);
      expect(after.owed, 1000000);
      expect(after.payment, 1500000);
      expect(after.paidThisMonth, 500000);
      expect(nextPaymentDue(after, asOf), 1000000);
      final payoff = planDebts([after], today: asOf, monthly: 1000000)!;
      expect(payoff.now['ravi-late'], 1000000);
      expect(payoff.steps.last.owed, 0);

      // (c) User-typed payment subtracts paidThisMonth once (even if overdue
      // and equal to what is left).
      app.saveDebtPlan(const DebtPlan(payments: {'ravi-late': 600000}));
      final custom = app.owedDebts(asOf).firstWhere((d) => d.id == 'ravi-late');
      expect(custom.payment, 600000);
      expect(nextPaymentDue(custom, asOf), 100000);
      expect(
        planDebts([custom], today: asOf, monthly: 600000)!.now['ravi-late'],
        100000,
      );

      app.saveDebtPlan(const DebtPlan(payments: {'ravi-late': 1000000}));
      final customEqual = app
          .owedDebts(asOf)
          .firstWhere((d) => d.id == 'ravi-late');
      expect(nextPaymentDue(customEqual, asOf), 500000);
      expect(
        planDebts(
          [customEqual],
          today: asOf,
          monthly: 1000000,
        )!.now['ravi-late'],
        500000,
      );
    });

    test(
      '5. gold loan dated payment applies once and renewal fee enters warnings',
      () {
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        final asOf = DateTime(2026, 1, 15);
        final pledge = GoldLoan(
          id: 'pledge-1',
          borrower: 'Asha',
          lender: 'SBI',
          item: 'Ring',
          opening: 10000000,
          unpaid: 0,
          terms: [
            PledgeTerms(
              DateTime(2025, 3, 21),
              1200,
              DateTime(2026, 3, 21),
              DateTime(2026, 3, 21),
              fee: 150000,
            ),
          ],
        );
        expect(app.createGoldLoan(pledge), isTrue);
        final lumpDay = DateTime(2026, 2, 24);
        expect(
          app.saveGoldSchedule([
            'pledge-1',
          ], PayoffSchedule(asOf, 0, false, {lumpDay: 2500000})),
          isTrue,
        );

        final debt = app.owedDebts(asOf).single;
        expect(debt.renewalFee, 150000);
        expect(debt.dated.values, [2500000]);

        // Apply dated payment once only: without monthly money the pledge is not cleared.
        final single = _debt(
          'g',
          10000000,
          rate: 0,
          source: DebtSource.pledge,
          dated: {DateTime(2027, 2, 15): 2500000},
        );
        expect(_plan([single], 0), isNull);
        final cleared = _plan([single], 2500000)!;
        // Month 0: 25k, Month 1: 25k + 25k dated = 50k, Month 2: 25k -> cleared in 3 months.
        expect(cleared.steps.map((s) => s.owed), [7500000, 2500000, 0]);

        // Renewal gap includes expected renewal fee even if monthly covers interest alone.
        final feePledge = _debt(
          'g-fee',
          365000,
          rate: 1000,
          interest: 3000,
          renewalFee: 1500,
          source: DebtSource.pledge,
          due: DateTime(2027, 1, 20),
        );
        final withFee = _plan([feePledge], 5000)!;
        expect(withFee.gaps, isNotEmpty);
        expect(withFee.gaps.first.interest, 4900);
        expect(withFee.gaps.first.fee, 1500);
        expect(withFee.gaps.first.short, 1400);
      },
    );

    test('5b. renewal warnings with no payoff use pledge payments and share free money', () {
      final start = DateTime(2027, 1, 1);
      final renew = DateTime(2027, 3, 2);
      OwedDebt pledge({int payment = 0, Map<DateTime, int> dated = const {}}) =>
          _debt(
            'pledge',
            10000000,
            rate: 1200,
            payment: payment,
            source: DebtSource.pledge,
            due: renew,
            dated: dated,
          );

      final none = upcomingRenewalGaps([pledge()], today: start, monthly: 0);
      final lump = upcomingRenewalGaps(
        [
          pledge(dated: {DateTime(2027, 1, 15): 5000000}),
        ],
        today: start,
        monthly: 0,
      );
      final small = upcomingRenewalGaps(
        [pledge(payment: 50000)],
        today: start,
        monthly: 0,
      );
      expect(planDebts([pledge()], today: start, monthly: 0), isNull);
      expect(
        planDebts(
          [
            pledge(dated: {DateTime(2027, 1, 15): 5000000}),
          ],
          today: start,
          monthly: 0,
        ),
        isNull,
      );
      expect(
        planDebts([pledge(payment: 50000)], today: start, monthly: 0),
        isNull,
      );
      expect({
        none.single.short,
        lump.single.short,
        small.single.short,
      }, hasLength(3));
      expect(lump.single.short, lessThan(none.single.short));
      expect(small.single.short, lessThan(none.single.short));

      // Two pledges renewing in the same month share the free money (₹70):
      // the first uses ₹50, leaving ₹20 for the second (short by ₹30).
      final card = _debt('c', 1000000, rate: 4500, source: DebtSource.card);
      final pA = _debt(
        'p-a',
        365000,
        rate: 1000,
        interest: 3100,
        source: DebtSource.pledge,
        due: DateTime(2027, 1, 20),
      );
      final pB = _debt(
        'p-b',
        365000,
        rate: 1000,
        interest: 3100,
        source: DebtSource.pledge,
        due: DateTime(2027, 1, 20),
      );
      expect(planDebts([card, pA, pB], today: start, monthly: 7000), isNull);
      final shared = upcomingRenewalGaps(
        [card, pA, pB],
        today: start,
        monthly: 7000,
      );
      expect(
        [for (final g in shared) (g.debt.id, g.day, g.short)],
        [
          ('p-b', DateTime.utc(2027, 1, 20), 3000),
          ('p-a', DateTime.utc(2028, 1, 20), 31400),
        ],
      );
    });

    test('5c. paid dated pledge payment stays outside paidThisMonth and today unrecorded stays in', () {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      final asOf = DateTime(2026, 1, 15);
      app.addAccount(
        const LedgerAccount(
          id: 'bank',
          name: 'Bank',
          ownerId: 'me',
          kind: AccountKind.asset,
          openingPaise: 10000000,
        ),
      );
      final pledge = GoldLoan(
        id: 'p-dated',
        borrower: 'Asha',
        lender: 'SBI',
        item: 'Bangle',
        opening: 10000000,
        unpaid: 0,
        terms: [
          PledgeTerms(
            DateTime(2025, 3, 21),
            1200,
            DateTime(2026, 3, 21),
            DateTime(2026, 3, 21),
          ),
        ],
      );
      expect(app.createGoldLoan(pledge), isTrue);
      expect(
        app.saveGoldSchedule([
          'p-dated',
        ], PayoffSchedule(asOf, 500000, false, {asOf: 2500000})),
        isTrue,
      );

      // Before recording today's dated payment, both regular and dated stay in.
      final before = app.owedDebts(asOf).single;
      expect(before.paidThisMonth, 0);
      expect(before.dated[paymentDay(asOf)], 2500000);
      expect(nextPaymentDue(before, asOf), 3000000);

      // Once today's dated payment is recorded, it leaves dated and does not
      // eat into paidThisMonth for the regular ₹5,000 payment.
      final current = app.goldLoans.single;
      expect(
        app.payGoldLoan(
          current,
          from: 'bank',
          payer: 'Asha',
          date: asOf,
          amount: 2500000,
          interest: 0,
        ),
        isTrue,
      );
      final after = app.owedDebts(asOf).single;
      expect(after.dated, isEmpty);
      expect(after.paidThisMonth, 0);
      expect(nextPaymentDue(after, asOf), 500000);
    });

    test('5d. early dated pledge payment matching', () {
      AppController bookWith(String id, Map<DateTime, int> dated) {
        final app = decodeBook(null, 'Fixture');
        app.addAccount(
          const LedgerAccount(
            id: 'bank',
            name: 'Bank',
            ownerId: 'me',
            kind: AccountKind.asset,
            openingPaise: 20000000,
          ),
        );
        app.createGoldLoan(
          GoldLoan(
            id: id,
            borrower: 'Asha',
            lender: 'SBI',
            item: 'Chain',
            opening: 20000000,
            unpaid: 0,
            terms: [
              PledgeTerms(
                DateTime(2025, 3, 21),
                0,
                DateTime(2026, 3, 21),
                DateTime(2026, 3, 21),
              ),
            ],
          ),
        );
        app.saveGoldSchedule([
          id,
        ], PayoffSchedule(DateTime(2026, 1, 1), 0, false, dated));
        return app;
      }

      // Paid a day early: 19th matches planned 20th.
      final early = bookWith('p-early', {DateTime(2026, 1, 20): 5000000});
      addTearDown(early.dispose);
      expect(
        early.payGoldLoan(
          early.goldLoans.single,
          from: 'bank',
          payer: 'Asha',
          date: DateTime(2026, 1, 19),
          amount: 5000000,
          interest: 0,
        ),
        isTrue,
      );
      final on19 = early.owedDebts(DateTime(2026, 1, 19)).single;
      expect(on19.dated, isEmpty);
      expect(on19.paidThisMonth, 0);
      final on20 = early.owedDebts(DateTime(2026, 1, 20)).single;
      expect(on20.dated, isEmpty);
      expect(on20.paidThisMonth, 0);

      // Paid on 31 Jan for 1 Feb: matches across month end from both months.
      final across = bookWith('p-month', {DateTime(2026, 2, 1): 5000000});
      addTearDown(across.dispose);
      expect(
        across.payGoldLoan(
          across.goldLoans.single,
          from: 'bank',
          payer: 'Asha',
          date: DateTime(2026, 1, 31),
          amount: 5000000,
          interest: 0,
        ),
        isTrue,
      );
      final jan31 = across.owedDebts(DateTime(2026, 1, 31)).single;
      expect(jan31.dated, isEmpty);
      expect(jan31.paidThisMonth, 0);
      final feb1 = across.owedDebts(DateTime(2026, 2, 1)).single;
      expect(feb1.dated, isEmpty);
      expect(feb1.paidThisMonth, 0);

      // Two planned payments with only one paid: nearest day wins.
      final two = bookWith('p-two', {
        DateTime(2026, 1, 20): 5000000,
        DateTime(2026, 1, 21): 5000000,
      });
      addTearDown(two.dispose);
      expect(
        two.payGoldLoan(
          two.goldLoans.single,
          from: 'bank',
          payer: 'Asha',
          date: DateTime(2026, 1, 19),
          amount: 5000000,
          interest: 0,
        ),
        isTrue,
      );
      final twoDebt = two.owedDebts(DateTime(2026, 1, 19)).single;
      expect(twoDebt.dated, {paymentDay(DateTime(2026, 1, 21)): 5000000});
      expect(twoDebt.paidThisMonth, 0);

      // Same-amount payment 10 days earlier must not match.
      final far = bookWith('p-far', {DateTime(2026, 1, 20): 5000000});
      addTearDown(far.dispose);
      expect(
        far.payGoldLoan(
          far.goldLoans.single,
          from: 'bank',
          payer: 'Asha',
          date: DateTime(2026, 1, 10),
          amount: 5000000,
          interest: 0,
        ),
        isTrue,
      );
      final farDebt = far.owedDebts(DateTime(2026, 1, 15)).single;
      expect(farDebt.dated, {paymentDay(DateTime(2026, 1, 20)): 5000000});
      expect(farDebt.paidThisMonth, 5000000);

      // Different amount paid a day early must not match.
      final diff = bookWith('p-diff', {DateTime(2026, 1, 20): 5000000});
      addTearDown(diff.dispose);
      expect(
        diff.payGoldLoan(
          diff.goldLoans.single,
          from: 'bank',
          payer: 'Asha',
          date: DateTime(2026, 1, 19),
          amount: 4999900,
          interest: 0,
        ),
        isTrue,
      );
      final diffDebt = diff.owedDebts(DateTime(2026, 1, 19)).single;
      expect(diffDebt.dated, {paymentDay(DateTime(2026, 1, 20)): 5000000});
      expect(diffDebt.paidThisMonth, 4999900);
    });

    test(
      '6a. next due date and renewal warnings survive when payoff is null',
      () {
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        final asOf = DateTime(2026, 1, 15);
        final cardDue = DateTime(2026, 1, 27);
        final emiDue = DateTime(2026, 1, 21);
        app
          ..addAccount(
            const LedgerAccount(
              id: 'bank',
              name: 'Bank',
              ownerId: 'me',
              kind: AccountKind.asset,
              openingPaise: 5000000,
            ),
          )
          ..addAccount(
            LedgerAccount(
              id: 'card',
              name: 'High Card',
              ownerId: 'me',
              kind: AccountKind.liability,
              icon: 'card',
              openingPaise: -5000000,
              cardDetails: CardDetails(paymentDue: cardDue),
            ),
          )
          ..addAccount(
            const LedgerAccount(
              id: 'loan',
              name: 'Car loan',
              ownerId: 'me',
              kind: AccountKind.liability,
              icon: 'loan',
              openingPaise: -8000000,
            ),
          )
          ..saveItem(
            PlannerItem(
              id: 'car-emi',
              workspace: 'me',
              type: PlanType.bill,
              title: 'Car EMI',
              amount: 300000,
              date: emiDue,
              interval: 1,
              account: 'bank',
              destinationAccount: 'loan',
              payment: const PlannedPayment(preset: PaymentPreset.instalment),
            ),
          )
          ..createGoldLoan(
            GoldLoan(
              id: 'gold',
              borrower: 'Asha',
              lender: 'SBI',
              item: 'Chain',
              opening: 4000000,
              unpaid: 200000,
              terms: [
                PledgeTerms(
                  DateTime(2025, 3, 21),
                  1200,
                  DateTime(2026, 3, 21),
                  DateTime(2026, 3, 21),
                  fee: 100000,
                ),
              ],
            ),
          );

        app.saveDebtPlan(const DebtPlan(payments: {'card': 100000}));
        final debts = {for (final d in app.owedDebts(asOf)) d.id: d};
        expect(paymentDay(debts['card']!.due!), paymentDay(cardDue));
        expect(paymentDay(debts['loan']!.due!), paymentDay(emiDue));
        expect(planDebts(debts.values, today: asOf, monthly: 0), isNull);

        final gaps = upcomingRenewalGaps(debts.values, today: asOf, monthly: 0);
        expect(gaps.map((g) => g.debt.id), ['gold']);
        expect(gaps.first.fee, 100000);
        expect(gaps.first.short, gaps.first.interest + gaps.first.fee);

        expect(nextPaymentDue(debts['loan']!, asOf), 300000);
        expect(nextPaymentDue(debts['card']!, asOf), 100000);
      },
    );

    testWidgets(
      '6b. Pay this month keeps amounts, due dates and renewal warning with no payoff date',
      (tester) async {
        kUseGoogleFonts = false;
        tester.view.physicalSize = const Size(450, 2600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final app = _book();
        addTearDown(app.dispose);
        final today = DateUtils.dateOnly(DateTime.now());
        app
          ..saveItem(
            PlannerItem(
              id: 'emi',
              workspace: 'me',
              type: PlanType.bill,
              title: 'Bike EMI',
              amount: 450000,
              date: DateTime(today.year, today.month, today.day - 5),
              interval: 1,
              account: 'bank',
              destinationAccount: 'bike',
              payment: const PlannedPayment(preset: PaymentPreset.instalment),
            ),
          )
          ..addDebt(
            Debt(
              id: 'late-person',
              workspaceId: 'me',
              kind: DebtKind.borrowed,
              person: 'Karthik',
              amountPaise: 800000,
              date: DateTime(today.year, today.month, today.day - 40),
              dueDate: DateTime(today.year, today.month, today.day - 5),
            ),
          );
        // Card payment below monthly interest -> payoff is null.
        app.saveDebtPlan(const DebtPlan(payments: {'sbi': 100000}));
        expect(
          planDebts(
            app.owedDebts(today, includePaid: true),
            today: today,
            monthly: 0,
          ),
          isNull,
        );

        await tester.pumpWidget(
          BookScope(
            controller: app,
            child: MaterialApp(
              theme: buildTheme(),
              home: const DebtPlanScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('renewal on'), findsWidgets);
        expect(find.textContaining('Overdue · due'), findsNWidgets(2));
        expect(find.textContaining('₹8,000'), findsWidgets);
        expect(find.textContaining('₹4,500'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

final _frame = GlobalKey();
final _drawing = Platform.environment['KANAKUPULLA_QA_IMAGES'] != null;

/// The app's own font, so text takes the room it takes on a phone.
Future<void> _loadFonts() async {
  for (final (family, files) in [
    (
      'HankenGrotesk',
      [
        for (final w in [400, 500, 600, 700, 800])
          'assets/fonts/HankenGrotesk-$w.ttf',
      ],
    ),
    if (_drawing)
      (
        'MaterialIcons',
        ['${Platform.environment['KANAKUPULLA_QA_FONTS']}/MaterialIcons-Regular.otf'],
      ),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(
        Future.value(ByteData.sublistView(File(file).readAsBytesSync())),
      );
    }
    await loader.load();
  }
}

/// Saves the screen when KANAKUPULLA_QA_IMAGES names a folder.
Future<void> _capture(WidgetTester tester, String name) async {
  final path = Platform.environment['KANAKUPULLA_QA_IMAGES'];
  if (path == null) return;
  await tester.runAsync(() async {
    final image = await tester
        .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
        .toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$path/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

/// Made-up debts of every kind, with three finished months of records.
AppController _book() {
  final app = decodeBook(null, 'Fixture');
  final now = DateUtils.dateOnly(DateTime.now());
  DateTime ago(int days) => DateTime(now.year, now.month, now.day - days);
  LedgerAccount account(
    String id,
    String name,
    int opening, {
    bool owed = false,
    String icon = 'bank',
    BankDetails? bank,
    CardDetails? card,
  }) => LedgerAccount(
    id: id,
    name: name,
    ownerId: 'me',
    kind: owed ? AccountKind.liability : AccountKind.asset,
    openingPaise: opening,
    icon: icon,
    bankDetails: bank,
    cardDetails: card,
  );
  void record(
    String id,
    DateTime date,
    TransactionKind kind,
    int amount,
    String from,
    String to,
  ) => app.addTransaction(
    LedgerTransaction(
      id: id,
      workspaceId: 'me',
      title: id,
      date: date,
      kind: kind,
      category: kind == TransactionKind.income ? 'Salary' : 'Groceries',
      accountLabel: 'Bank',
      status: RecordStatus.verified,
      postings: [Posting(from, -amount), Posting(to, amount)],
    ),
  );

  app
    ..addAccount(account('bank', 'HDFC Bank', 2000000))
    ..addAccount(
      account(
        'sbi',
        'SBI Card',
        -6400000,
        owed: true,
        icon: 'card',
        card: const CardDetails(providerBank: 'State Bank of India'),
      ),
    )
    ..addAccount(account('axis', 'Axis Card', 0, owed: true, icon: 'card'))
    ..addAccount(
      account(
        'bike',
        'Bike loan',
        -7200000,
        owed: true,
        icon: 'loan',
        bank: const BankDetails(accountType: 'Two-wheeler loan'),
      ),
    );
  for (var back = 1; back <= 3; back++) {
    final month = DateTime(now.year, now.month - back, 10);
    record(
      'Salary $back',
      month,
      TransactionKind.income,
      9000000,
      'income',
      'bank',
    );
    record(
      'Shop $back',
      month,
      TransactionKind.expense,
      5000000,
      'bank',
      'expense',
    );
  }
  record('Fuel', now, TransactionKind.expense, 230000, 'axis', 'expense');
  app.saveItem(
    PlannerItem(
      id: 'emi',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Bike EMI',
      amount: 450000,
      date: DateTime(now.year, now.month, now.day + 6),
      interval: 1,
      account: 'bank',
      destinationAccount: 'bike',
      payment: const PlannedPayment(preset: PaymentPreset.instalment),
    ),
  );
  for (final (id, item, amount, rate, renewIn) in [
    ('g1', 'Bangle', 12000000, 1080, 75),
    ('g2', 'Chain', 8500000, 1200, 210),
  ]) {
    app.createGoldLoan(
      GoldLoan(
        id: id,
        borrower: 'Asha',
        lender: 'State Bank of India',
        item: item,
        opening: amount,
        unpaid: 0,
        terms: [
          PledgeTerms(ago(365 - renewIn), rate, ago(-renewIn), ago(-renewIn)),
        ],
      ),
    );
  }
  app.addDebt(
    Debt(
      id: 'ravi',
      workspaceId: 'me',
      kind: DebtKind.borrowed,
      person: 'Ravi',
      amountPaise: 1500000,
      date: ago(20),
      dueDate: ago(-100),
    ),
  );
  return app;
}
