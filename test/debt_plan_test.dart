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
  DateTime? due,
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
  due: due,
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
      tester.view.physicalSize = Size(800, scale > 1 ? 14000 : 4600);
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
      expect(find.text('Not in this plan'), findsOneWidget);

      await tester.tap(find.text('Set monthly amount'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, '30000');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.debtPlan.monthly, 3000000);
      expect(find.text('Debt-free by'), findsOneWidget);
      expect(
        find.text('Anything extra goes to SBI Card first'),
        findsOneWidget,
      );
      await _capture(tester, 'plan-$name');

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
      expect(find.textContaining('42% a year ·'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tester.tap(find.widgetWithText(MenuRow, 'Asha · Chain').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Asha · Chain'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan payoff'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, '10000');
      await tester.pumpAndSettle();
      expect(find.text('Cleared by'), findsOneWidget);
      await _capture(tester, 'pledge-$name');
      expect(tester.takeException(), isNull);
    });
  }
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
