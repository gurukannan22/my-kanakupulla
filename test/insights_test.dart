import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/statistics_period.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction record(
  String id,
  DateTime date,
  int paise, {
  TransactionKind kind = TransactionKind.expense,
  String category = 'Groceries',
  String from = 'bank',
  String to = 'expense',
  List<String> labels = const [],
  String? refundOf,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  category: category,
  date: date,
  kind: kind,
  labels: labels,
  refundOf: refundOf,
  postings: kind == TransactionKind.income || refundOf != null
      ? [
          Posting(from, paise),
          Posting(refundOf != null ? 'expense' : 'income', -paise),
        ]
      : [Posting(from, -paise), Posting(to, paise)],
);

LedgerAccount account(
  String id,
  String icon, {
  AccountKind kind = AccountKind.asset,
  int opening = 0,
  int? limit,
}) => LedgerAccount(
  id: id,
  name: id,
  kind: kind,
  ownerId: 'me',
  icon: icon,
  openingPaise: opening,
  cardDetails: limit == null ? null : CardDetails(limitPaise: limit),
);

PlannerItem bill(
  String id,
  DateTime date,
  int amount, {
  String from = 'bank',
  String to = '',
  String note = '',
  int interval = 1,
}) => PlannerItem(
  id: id,
  workspace: 'me',
  type: PlanType.bill,
  title: id,
  amount: amount,
  date: date,
  note: note,
  account: from,
  destinationAccount: to,
  interval: interval,
  payment: const PlannedPayment(),
);

void main() {
  group('periods', () {
    test('days compare with the same number of days before', () {
      final p = StatPeriod(StatRange.week, DateTime(2026, 3, 3, 18));
      expect(p.span, StatSpan(DateTime(2026, 2, 25), DateTime(2026, 3, 3)));
      expect(
        p.previous,
        StatSpan(DateTime(2026, 2, 18), DateTime(2026, 2, 24)),
      );
      expect(p.lastYear!.start, DateTime(2025, 2, 25));
      expect(p.buckets.length, 7);
    });

    test('a running month compares with the same days, even a short month', () {
      final p = StatPeriod(StatRange.month, DateTime(2026, 3, 31));
      expect(p.span.start, DateTime(2026, 3));
      expect(p.previous, StatSpan(DateTime(2026, 2), DateTime(2026, 2, 28)));
    });

    test('months and weeks are cut whole, and the last part may be short', () {
      final months = StatPeriod(StatRange.months6, DateTime(2026, 2, 10));
      expect(months.buckets.first.start, DateTime(2025, 9));
      expect(months.buckets.last.last, DateTime(2026, 2, 10));
      expect(months.buckets.length, 6);
      expect(months.previous.last, DateTime(2025, 8, 10));
      final weeks = StatPeriod(StatRange.weeks12, DateTime(2026, 2, 10));
      expect(weeks.buckets.length, 12);
      expect(weeks.buckets.every((b) => b.days == 7), isTrue);
      final year = StatPeriod(StatRange.year, DateTime(2026, 2, 10));
      expect(year.buckets.length, 12);
      expect(year.lastYear, isNull);
    });
  });

  final today = DateTime(2026, 6, 15);
  final month = StatPeriod(StatRange.month, today);

  test('totals leave transfers out and take refunds off spending', () {
    final entries = cashEntries([
      record('pay', DateTime(2026, 6), 900000, kind: TransactionKind.income),
      record('shop', DateTime(2026, 6, 2), 100000),
      record('back', DateTime(2026, 6, 4), 40000, refundOf: 'shop'),
      record(
        'move',
        DateTime(2026, 6, 5),
        500000,
        kind: TransactionKind.transfer,
        to: 'rd',
      ),
    ]);
    final flow = flowIn(entries, month.span);
    expect((flow.income, flow.expense), (900000, 60000));
    expect((flow.incomeCount, flow.expenseCount), (1, 2));
  });

  test('an account filter keeps the refund linked to its purchase', () {
    final entries = cashEntries(
      [
        record('shop', DateTime(2026, 6, 2), 100000, category: 'Clothes'),
        record(
          'back',
          DateTime(2026, 6, 4),
          40000,
          from: 'card',
          refundOf: 'shop',
          category: '',
        ),
      ],
      accounts: {'card'},
    );
    expect(entries.single.category, 'Clothes');
    expect(entries.single.expense, -40000);
  });

  test('groups compare with the period before, by category or label', () {
    final entries = cashEntries([
      record('a', DateTime(2026, 6, 2), 100000, labels: ['Trip', 'Home']),
      record('b', DateTime(2026, 5, 2), 50000),
      record('c', DateTime(2026, 5, 20), 70000),
      record('d', DateTime(2026, 6, 3), 30000, category: 'Fuel'),
    ]);
    final byCategory = groupStats(entries, month.span, month.previous);
    expect(byCategory.first, (
      name: 'Groceries',
      amount: 100000,
      before: 50000,
      count: 1,
    ));
    expect(byCategory.last.name, 'Fuel');
    final byLabel = groupStats(
      entries,
      month.span,
      month.previous,
      by: StatGroup.label,
    );
    expect(
      {for (final g in byLabel) g.name: g.amount},
      {'Trip': 100000, 'Home': 100000, '': 30000},
    );
    expect(percentChange(150, 100), 50);
    expect(percentChange(150, 0), isNull);
  });

  test('need follows the category and is never guessed', () {
    expect(spendingNeed('Rent'), SpendingNeed.must);
    expect(spendingNeed('Loan interest'), SpendingNeed.must);
    expect(spendingNeed('Groceries'), SpendingNeed.need);
    expect(spendingNeed('Dining out'), SpendingNeed.want);
    expect(spendingNeed(''), isNull);
    expect(spendingNeed('Qwerty'), isNull);
  });

  test('balances are read at the end of each part', () {
    final p = StatPeriod(StatRange.week, today);
    final values = balancesAt(
      [account('bank', 'bank', opening: 1000)],
      [
        record('old', DateTime(2026, 5), 100),
        record('new', DateTime(2026, 6, 14, 22), 200),
      ],
      p.buckets,
    );
    expect(values, [900, 900, 900, 900, 900, 700, 700]);
  });

  group('forecast', () {
    final accounts = [
      account('bank', 'bank', opening: 5000000),
      account('rd', 'rd'),
      account('card', 'card', kind: AccountKind.liability, opening: -300000),
    ];
    List<LedgerTransaction> history() => [
      for (var m = 3; m <= 5; m++)
        record(
          'pay$m',
          DateTime(2026, m, 28),
          4000000,
          kind: TransactionKind.income,
        ),
      for (var d = 0; d < 90; d++)
        record('day$d', DateTime(2026, 6, 15 - d), 10000),
      record('rent', DateTime(2026, 6, 1), 1500000),
    ];

    test('adds up bills, everyday spending and the usual income', () {
      final f = cashForecast(
        accounts: accounts,
        transactions: history(),
        items: [
          bill('rent', DateTime(2026, 7, 1), 1500000, note: 'Rent'),
          bill('rd', DateTime(2026, 6, 20), 200000, to: 'rd'),
          bill('late', DateTime(2026, 6, 10), 50000, interval: 0),
          // Paid by card, so the bank does not move.
          bill('ott', DateTime(2026, 6, 25), 20000, from: 'card'),
        ],
        plannedRecords: {'rent'},
        today: today,
      );
      expect(f.planned, 1500000 + 200000 + 50000);
      expect(f.everyday, 10000 * 30);
      expect(f.income, 4000000);
      expect(f.incomeOn, DateTime(2026, 6, 28));
      expect(f.end, f.start - f.planned - f.everyday! + f.income!);
      expect(f.lowest.day, DateTime(2026, 6, 27));
      expect(f.cardDebt, 300000);
      expect(f.days.length, 31);
    });

    test('says nothing about habits with too little history', () {
      final f = cashForecast(
        accounts: accounts,
        transactions: [record('one', DateTime(2026, 6, 14), 10000)],
        items: const [],
        plannedRecords: const {},
        today: today,
      );
      expect(f.everyday, isNull);
      expect(f.income, isNull);
      expect(f.end, f.start);
    });

    test('income already received this month is expected next month', () {
      final f = cashForecast(
        accounts: accounts,
        transactions: [
          for (var m = 3; m <= 6; m++)
            record(
              'pay$m',
              DateTime(2026, m, 5),
              4000000,
              kind: TransactionKind.income,
            ),
        ],
        items: const [],
        plannedRecords: const {},
        today: today,
      );
      expect(f.incomeOn, DateTime(2026, 7, 5));
    });
  });

  test('cards and instalments', () {
    final accounts = [
      account('bank', 'bank'),
      account(
        'a',
        'card',
        kind: AccountKind.liability,
        opening: -1000,
        limit: 10000,
      ),
      account(
        'b',
        'card',
        kind: AccountKind.liability,
        opening: -5000,
        limit: 10000,
      ),
      account('c', 'card', kind: AccountKind.liability, opening: -9000),
      account('home', 'loan', kind: AccountKind.liability, opening: -90000),
    ];
    expect(cardUse(accounts, const []).map((c) => c.account.id), [
      'b',
      'a',
      'c',
    ]);
    final load = debtLoad(
      [
        bill('emi', DateTime(2026, 7, 1), 2000, to: 'home'),
        bill('rent', DateTime(2026, 7, 1), 9000),
      ],
      accounts,
      [record('p', DateTime(2026, 5, 1), 10000, kind: TransactionKind.income)],
      today,
    );
    expect((load.monthly, load.income), (2000, 10000));
    expect(
      planCategory(load.repayments.single.item, {
        for (final a in accounts) a.id: a,
      }),
      'Loan repayments',
    );
  });
}
