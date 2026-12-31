import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/month_plan.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/month_plan.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:flutter_test/flutter_test.dart';

// The plan reads the real clock in a few places, so months follow it.
final _now = DateTime.now();
final _thisMonth = DateTime(_now.year, _now.month);
DateTime _in(int months, [int day = 1]) =>
    DateTime(_now.year, _now.month + months, day, 9);

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  void account(
    String id,
    String icon, {
    AccountKind kind = AccountKind.asset,
    int opening = 0,
    CardDetails? card,
  }) => app.addAccount(
    LedgerAccount(
      id: id,
      name: id,
      kind: kind,
      ownerId: 'me',
      icon: icon,
      openingPaise: opening,
      cardDetails: card,
    ),
  );
  account('hdfc', 'bank', opening: 10000000);
  account('fund', 'invest');
  account('visa', 'card', kind: AccountKind.liability);
  account('bike', 'loan', kind: AccountKind.liability, opening: -5000000);
  addTearDown(app.dispose);
  return app;
}

var _n = 0;
void _record(
  AppController app,
  TransactionKind kind,
  String from,
  String to,
  int rupees,
  DateTime date, {
  String category = 'Other',
  String? title,
}) => app.addTransaction(
  LedgerTransaction(
    id: 'r${_n++}',
    workspaceId: 'me',
    title: title ?? category,
    category: category,
    date: date,
    kind: kind,
    postings: [Posting(from, -rupees * 100), Posting(to, rupees * 100)],
  ),
);

void _pay(AppController app, int rupees, DateTime date) => _record(
  app,
  TransactionKind.income,
  'income',
  'hdfc',
  rupees,
  date,
  category: 'Salary',
);
void _spend(
  AppController app,
  int rupees,
  DateTime date, {
  String from = 'hdfc',
  String category = 'Groceries',
}) => _record(
  app,
  TransactionKind.expense,
  from,
  'expense',
  rupees,
  date,
  category: category,
);

PlannerItem _bill(
  String id,
  int rupees,
  DateTime date, {
  String to = '',
  String from = 'hdfc',
  String note = '',
  int interval = 1,
}) => PlannerItem(
  id: id,
  workspace: 'me',
  type: PlanType.bill,
  title: id,
  amount: rupees * 100,
  date: date,
  account: from,
  destinationAccount: to,
  note: note,
  interval: interval,
);

MonthLine? _line(MonthPlanView view, String key) =>
    view.lines.where((l) => l.key == key).firstOrNull;

void main() {
  test('an upcoming month starts from income, bills, savings and spending', () {
    final app = _book();
    for (var back = 1; back <= 3; back++) {
      _pay(app, 62000, _in(-back, 2));
      _spend(app, 9000, _in(-back, 10));
    }
    app
      ..saveItem(_bill('Rent', 12000, _in(1, 5), note: 'Rent'))
      ..saveItem(_bill('Bike EMI', 4500, _in(1, 5), to: 'bike'))
      ..saveItem(_bill('SIP', 3000, _in(1, 7), to: 'fund'))
      ..saveItem(_bill('On card', 700, _in(1, 9), from: 'visa'));
    final view = app.monthPlan(_in(1))!;
    expect(view.totals, (
      moneyIn: 6200000,
      mustPay: 1650000,
      setAside: 300000,
      everyday: 900000,
    ));
    expect(view.left, 6200000 - 1650000 - 300000 - 900000);
    expect(_line(view, usualIncomeKey)!.title, 'Salary');
    // A bill charged to a card is paid with a later card bill.
    expect(_line(view, 'plan-On card'), isNull);
  });

  test('a paid bill stays in the total and is counted once', () {
    final app = _book();
    app.saveItem(_bill('Rent', 12000, _thisMonth, note: 'Rent'));
    expect(app.recordPlan(app.items.single, paidOn: _now), isTrue);
    final line = _line(app.monthPlan(_now)!, 'plan-Rent')!;
    expect((line.amount, line.done, line.settled), (1200000, 1200000, true));
    expect(app.monthPlan(_now)!.total(MonthPart.everyday), 0);
    // Next month asks for it again.
    expect(_line(app.monthPlan(_in(1))!, 'plan-Rent')!.done, 0);
  });

  test('a bill inside a budget and card spending are not counted twice', () {
    final budget = Budget(
      id: 'home',
      workspaceId: 'me',
      title: 'Home',
      limitPaise: 2000000,
    );
    final app = _book();
    // Half of last month's spending went on the card.
    _spend(app, 3000, _in(-1, 4));
    _spend(app, 3000, _in(-1, 5), from: 'visa');
    app
      ..saveBudget(budget)
      ..saveItem(_bill('Rent', 12000, _in(1, 5), note: 'Rent'));
    final view = app.monthPlan(_in(1))!;
    // 20,000 less the rent leaves 8,000, and half of that is paid from bank.
    expect(_line(view, 'budgets')!.amount, 400000);
    expect(_line(view, 'plan-Rent')!.amount, 1200000);
  });

  test('spending outside every budget is still expected', () {
    final app = _book();
    _spend(app, 2000, _in(-1, 4));
    _spend(app, 900, _in(-1, 5), category: 'Fuel');
    app.saveBudget(
      const Budget(
        id: 'food',
        workspaceId: 'me',
        title: 'Food',
        category: 'Groceries',
        limitPaise: 250000,
      ),
    );
    final view = app.monthPlan(_in(1))!;
    expect(_line(view, 'budgets')!.amount, 250000);
    expect(_line(view, 'everyday')!.amount, 90000);
  });

  test('a card costs what is usually paid until its bill is known', () {
    final app = _book();
    for (var back = 1; back <= 3; back++) {
      _record(
        app,
        TransactionKind.transfer,
        'hdfc',
        'visa',
        6000,
        _in(-back, 12),
      );
    }
    final next = _line(app.monthPlan(_in(1))!, 'card-visa')!;
    expect((next.amount, next.estimated), (600000, true));
    // Once it is paid this month, the real payment is used.
    _record(app, TransactionKind.transfer, 'hdfc', 'visa', 4000, _thisMonth);
    final now = _line(app.monthPlan(_now)!, 'card-visa')!;
    expect((now.amount, now.settled), (400000, true));
  });

  test('a goal with a date and money borrowed from a person are included', () {
    final app = _book();
    app
      ..addGoal(
        Goal(
          id: 'trip',
          workspaceId: 'me',
          title: 'Trip',
          savedPaise: 0,
          targetPaise: 1200000,
          detail: '',
          targetDate: _in(3, 20),
        ),
      )
      ..addDebt(
        Debt(
          id: 'd',
          workspaceId: 'me',
          kind: DebtKind.borrowed,
          person: 'Karthik',
          amountPaise: 500000,
          date: _in(-1),
          dueDate: _in(1, 8),
        ),
      );
    final view = app.monthPlan(_in(1))!;
    // Four months from this one to the date.
    expect(_line(view, 'goal-trip')!.amount, 300000);
    expect(_line(view, 'debt-d')!.amount, 500000);
    expect(_line(app.monthPlan(_now)!, 'debt-d'), isNull);
  });

  test(
    'interest on money borrowed from a person is part of paying it back',
    () {
      final app = _book();
      app.addDebt(
        Debt(
          id: 'd',
          workspaceId: 'me',
          kind: DebtKind.borrowed,
          person: 'Karthik',
          amountPaise: 1000000,
          date: _in(-2),
          dueDate: _in(1, 1),
          interest: const DebtInterest(200, InterestPer.month),
        ),
      );
      // Three whole months at 2% a month.
      expect(_line(app.monthPlan(_in(1))!, 'debt-d')!.amount, 1060000);

      final due = app.debts.single.interestDue(_now);
      expect(
        app.repayDebt(app.debts.single, due + 100000, accountId: 'hdfc'),
        isTrue,
      );
      final view = app.monthPlan(_now)!;
      expect(_line(view, 'debt-d')!.done, due + 100000);
      expect(_line(view, 'everyday')?.done ?? 0, 0);
    },
  );

  test('expected income is found by who paid it', () {
    final app = _book();
    app.saveMonthPlans(
      app.monthPlans.withIncome(
        const ExpectedIncome(
          id: 'rent',
          title: 'Tenant',
          amount: 900000,
          day: 5,
        ),
      ),
    );
    app.addTransaction(
      LedgerTransaction(
        id: 'paid',
        workspaceId: 'me',
        title: 'January and part of last month',
        payee: 'Tenant',
        category: 'Other',
        date: _now,
        kind: TransactionKind.income,
        postings: const [Posting('income', -500000), Posting('hdfc', 500000)],
      ),
    );
    expect(_line(app.monthPlan(_now)!, 'income-rent')!.done, 500000);
  });

  test('an amount can change for one month or for every month', () {
    final app = _book();
    app.saveItem(_bill('SIP', 3000, _in(1, 7), to: 'fund'));
    int sip(int month) => _line(app.monthPlan(_in(month))!, 'plan-SIP')!.amount;
    void change(int? amount, {required bool every}) => app.changeMonthPlans(
      app.monthPlans.withAmount(
        monthKey(_in(1)),
        'plan-SIP',
        amount,
        everyMonth: every,
      ),
      _in(1),
    );
    change(500000, every: false);
    expect((sip(1), sip(2)), (500000, 300000));
    change(400000, every: true);
    expect((sip(1), sip(2)), (400000, 400000));
    change(null, every: false);
    expect((sip(1), sip(2)), (300000, 300000));
    // No record or planned payment is touched.
    expect(app.items.single.amount, 300000);
    expect(app.transactions, isEmpty);
  });

  test('changing one month keeps the amount of the other months', () {
    var plans = const MonthPlans().withAmount(
      '2027-02',
      'a',
      10,
      everyMonth: true,
    );
    plans = plans.withAmount('2027-03', 'a', 20, everyMonth: false);
    expect(plans.changed('2027-02', 'a'), 10);
    expect(plans.changed('2027-03', 'a'), 20);
  });

  test('income added by hand is matched and never counted twice', () {
    final app = _book();
    for (var back = 1; back <= 3; back++) {
      _pay(app, 60000, _in(-back, 2));
    }
    app.saveMonthPlans(
      app.monthPlans
          .withIncome(
            const ExpectedIncome(
              id: 'pay',
              title: 'Salary',
              amount: 6000000,
              day: 1,
            ),
          )
          .withIncome(
            ExpectedIncome(
              id: 'extra',
              title: 'Tuition',
              amount: 500000,
              day: 20,
              month: monthKey(_now),
            ),
          ),
    );
    expect(app.monthPlan(_in(1))!.total(MonthPart.moneyIn), 6000000);
    expect(app.monthPlan(_now)!.total(MonthPart.moneyIn), 6500000);
    _pay(app, 60500, _thisMonth);
    final view = app.monthPlan(_now)!;
    expect(view.total(MonthPart.moneyIn), 6550000);
    expect(_line(view, 'income-pay')!.settled, isTrue);
    expect(_line(view, 'income-extra')!.settled, isFalse);
  });

  test('a salary a little under the usual one is not still awaited', () {
    final app = _book();
    for (var back = 1; back <= 3; back++) {
      _pay(app, 60000, _in(-back, 2));
    }
    _pay(app, 58000, _thisMonth);
    expect(app.monthPlan(_now)!.total(MonthPart.moneyIn), 5800000);
  });

  test('a finished month keeps its plan next to what happened', () {
    final app = _book();
    _pay(app, 50000, _in(-1, 2));
    _spend(app, 7000, _in(-1, 6));
    const planned = (
      moneyIn: 5000000,
      mustPay: 0,
      setAside: 0,
      everyday: 600000,
    );
    app.saveMonthPlans(app.monthPlans.withFinished(monthKey(_in(-1)), planned));
    final view = app.monthPlan(_in(-1))!;
    expect((view.past, view.planned), (true, planned));
    expect(view.left, 4300000);
    // A finished plan follows later changes; a past one stays as it was.
    app.finishMonthPlan(_in(-1));
    expect(app.monthPlan(_in(-1))!.planned, planned);
  });

  test('the reminder waits for the chosen day and until the plan is done', () {
    var plans = const MonthPlans().withReminder(25, DateTime(2027, 1, 1));
    DateTime? on(int month, int day) =>
        plans.waiting(DateTime(2027, month, day));
    // Turned on in January, so January itself is never asked about.
    expect(on(1, 24), isNull);
    expect(on(1, 25), DateTime(2027, 2));
    // It stays into the month until the next one is due.
    expect(on(2, 10), DateTime(2027, 2));
    expect(on(2, 25), DateTime(2027, 3));
    final days = plans.remindersFrom(DateTime(2027, 1, 20), days: 7);
    expect([for (final r in days) r.day.day], [25, 26, 27]);
    plans = plans.withFinished('2027-02', (
      moneyIn: 1,
      mustPay: 0,
      setAside: 0,
      everyday: 0,
    ));
    expect(on(2, 10), isNull);
    expect(on(2, 25), DateTime(2027, 3));
  });

  test('the 31st uses the last day of a shorter month', () {
    final plans = const MonthPlans().withReminder(31, DateTime(2027, 1, 1));
    expect(plans.reminderFor(DateTime(2027, 3)), DateTime(2027, 2, 28));
    expect(plans.waiting(DateTime(2027, 2, 27)), DateTime(2027, 2));
    expect(plans.waiting(DateTime(2027, 2, 28)), DateTime(2027, 3));
  });

  test('damaged saved values are left out', () {
    final plans = MonthPlans.fromJson({
      'income': {
        'a': 'x',
        'b': {'title': 'B', 'amount': -1, 'day': 1},
      },
      'always': {'k': 'text', 'ok': 5},
      'months': {'2027-02': 3},
      'finished': {
        '2027-01': {'in': 1},
      },
      'remindDay': 45,
    });
    expect(plans.toJson(), {
      'always': {'ok': 5},
    });
  });

  test('Together has no month plan', () {
    final app = _book();
    expect(app.monthPlan(_now), isNotNull);
    app.setWorkspace('together');
    if (app.workspace == 'together') expect(app.monthPlan(_now), isNull);
  });
}
