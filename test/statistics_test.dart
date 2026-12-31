import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/statistics.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction record(
  String id,
  DateTime date,
  int paise, {
  TransactionKind kind = TransactionKind.expense,
  String category = 'Groceries',
  String from = 'bank',
  String to = 'expense',
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  category: category,
  date: date,
  kind: kind,
  postings: kind == TransactionKind.income
      ? [Posting(from, paise), Posting('income', -paise)]
      : [Posting(from, -paise), Posting(to, paise)],
);

LedgerAccount account(
  String id,
  String icon, {
  int opening = 0,
  AccountKind kind = AccountKind.asset,
}) => LedgerAccount(
  id: id,
  name: id,
  kind: kind,
  ownerId: 'me',
  icon: icon,
  openingPaise: opening,
);

void main() {
  final today = DateTime(2026, 12, 10);
  final records = [
    record(
      'salary',
      DateTime(2026, 11, 1),
      5000000,
      kind: TransactionKind.income,
    ),
    record('nov-early', DateTime(2026, 11, 5), 100000),
    record('nov-late', DateTime(2026, 11, 25), 300000),
    record('sep', DateTime(2026, 9, 3), 200000),
    record('dec', DateTime(2026, 12, 2), 150000),
    record('dec-food', DateTime(2026, 12, 3), 250000, category: 'Eating out'),
    record(
      'move',
      DateTime(2026, 12, 4),
      900000,
      kind: TransactionKind.transfer,
      category: 'Transfer',
      to: 'card',
    ),
  ];

  test('monthly series keeps empty months and leaves transfers out', () {
    final series = monthlySeries(records, today, count: 4);
    expect([for (final m in series) m.month.month], [9, 10, 11, 12]);
    expect([for (final m in series) m.expense], [200000, 0, 400000, 400000]);
    expect([for (final m in series) m.income], [0, 0, 5000000, 0]);
    // October has no records, so it does not pull the usual amount down.
    expect(usualMonthlySpending(series, today), 300000);
    expect(usualMonthlySpending(series.skip(2), today), isNull);
  });

  test('a running month is compared with the same days of the last one', () {
    final now = categoryStats(records, today, today: today);
    expect(now.first.category, 'Eating out');
    expect(now.last, (category: 'Groceries', amount: 150000, before: 100000));
    final past = categoryStats(
      records,
      DateTime(2026, 12),
      today: DateTime(2027, 1, 2),
    );
    expect(past.last.before, 400000);
  });

  test('assets less liabilities is the net worth', () {
    final accounts = [
      account('bank', 'bank', opening: 1000000),
      account('cash', 'cash', opening: 50000),
      account('gold', 'gold', opening: 700000),
      account('card', 'card', opening: -1200000, kind: AccountKind.liability),
      account('home', 'loan', opening: -9000000, kind: AccountKind.liability),
    ];
    final sheet = balanceSheet(accounts, records);
    expect(
      [for (final g in sheet.owned) g.label],
      ['Bank accounts', 'Gold', 'Cash'],
    );
    expect([for (final g in sheet.owed) g.label], ['Loans', 'Credit cards']);
    expect(sheet.owed.last.amount, 300000);
    expect(sheet.ownedTotal - sheet.owedTotal, netWorth(accounts, records));
    final worth = netWorthSeries(accounts, records, today, count: 3);
    expect(worth.last.worth, netWorth(accounts, records));
    expect(worth.first.worth, worth.last.worth - 5000000 + 800000);
  });

  test('open amounts between people leave closed ones out', () {
    Debt debt(String id, DebtKind kind, DebtStatus status) => Debt(
      id: id,
      workspaceId: 'me',
      kind: kind,
      person: id,
      amountPaise: 100000,
      repaidPaise: 25000,
      date: today,
      status: status,
    );
    expect(
      openWithPeople(today: DateTime(2026, 12, 25), [
        debt('a', DebtKind.lent, DebtStatus.active),
        debt('b', DebtKind.borrowed, DebtStatus.active),
        debt('c', DebtKind.lent, DebtStatus.repaid),
      ]),
      (toGet: 75000, toPay: 75000),
    );
  });

  test('upcoming bills follow monthly and day-based repeats', () {
    PlannerItem bill(String id, {int interval = 0, int everyDays = 0}) =>
        PlannerItem(
          id: id,
          workspace: 'me',
          type: PlanType.bill,
          title: id,
          amount: 10000,
          date: DateTime(2026, 12, 12),
          interval: interval,
          payment: PlannedPayment(everyDays: everyDays),
        );
    final until = DateTime(2027, 1, 9);
    expect(upcomingBills([bill('once')], until), 10000);
    expect(upcomingBills([bill('monthly', interval: 1)], until), 10000);
    // 12, 19 and 26 December, then 2 and 9 January.
    expect(upcomingBills([bill('weekly', everyDays: 7)], until), 50000);
  });

  test('axis text stays short', () {
    expect(axisTop(0), 100);
    expect(axisTop(4100000), 5000000);
    expect(shortRupees(90000), '₹900');
    expect(shortRupees(2500000), '₹25K');
    expect(shortRupees(15000000), '₹1.5L');
    expect(shortRupees(-2000000000), '−₹2Cr');
  });

  test('a small change in net worth looks small', () {
    final near = axisRange([10000000, 10050000]);
    expect(near.low, lessThanOrEqualTo(10000000));
    expect(near.high, greaterThanOrEqualTo(10050000));
    expect(near.high - near.low, greaterThanOrEqualTo(1000000));
  });

  test('the axis ends hold every value and never read the same', () {
    for (final values in [
      [0],
      [0, 0],
      [500000, 500000],
      [-700000, -700000],
      [-300000, 900000],
      [12345678, 12399999],
      [1, 98765432100],
    ]) {
      final (:low, :high) = axisRange(values);
      expect(values.every((v) => v >= low && v <= high), isTrue);
      expect(high, greaterThan(low), reason: '$values');
      expect(shortRupees(low), isNot(shortRupees(high)), reason: '$values');
    }
  });
}
