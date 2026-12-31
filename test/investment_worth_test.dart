import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/investment_worth.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/statistics_period.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 6, 15);

LedgerAccount fund({
  String id = 'fund',
  String icon = 'invest',
  int opening = 0,
}) => LedgerAccount(
  id: id,
  name: id,
  kind: AccountKind.asset,
  ownerId: 'me',
  icon: icon,
  openingPaise: opening,
);

LedgerTransaction move(
  String id,
  DateTime date,
  List<Posting> postings, {
  TransactionKind kind = TransactionKind.transfer,
  String category = 'Transfer',
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  category: category,
  date: date,
  kind: kind,
  postings: postings,
);

LedgerTransaction pay(
  String id,
  DateTime date,
  int paise, {
  String to = 'fund',
}) => move(id, date, [Posting('bank', -paise), Posting(to, paise)]);

LedgerTransaction revalue(DateTime date, int paise, {String on = 'fund'}) =>
    move('value-$on-$date', date, [
      Posting(on, paise),
      Posting('equity', -paise),
    ], category: 'Valuation adjustment');

PlannerItem valuation(
  DateTime date,
  int amount, {
  int basis = 0,
  String on = 'fund',
}) => PlannerItem(
  id: 'v$date',
  workspace: 'me',
  type: PlanType.investment,
  title: 'v',
  amount: amount,
  basis: basis,
  date: date,
  account: on,
);

InvestmentWorth read(
  LedgerAccount account,
  List<LedgerTransaction> transactions, {
  List<PlannerItem> items = const [],
  List<DateTime>? days,
}) => investmentWorths(
  accounts: [account],
  transactions: transactions,
  items: items,
  days: days ?? [today],
  today: today,
).single;

void main() {
  test('money put in and growth are told apart, day by day', () {
    final w = read(
      fund(opening: 10000),
      [
        pay('sip', DateTime(2026, 6, 5, 22), 5000),
        revalue(DateTime(2026, 6, 10), 3000),
      ],
      days: [DateTime(2026, 6, 4), DateTime(2026, 6, 5), today],
    );
    expect(w.values, [10000, 15000, 18000]);
    expect(w.putIn, [10000, 15000, 15000]);
    expect(w.growth, 3000);
    expect(w.recentGrowth, 3000);
    expect(w.percent, 20);
    expect(w.lastValued, DateTime(2026, 6, 10));
  });

  test('taking money out is not a loss, and percent uses all put in', () {
    final w = read(fund(), [
      pay('in', DateTime(2026, 1, 1), 10000),
      revalue(DateTime(2026, 2, 1), 10000),
      pay('out', DateTime(2026, 3, 1), -9000),
    ]);
    expect((w.value, w.invested, w.growth), (11000, 1000, 10000));
    expect(w.percent, 100);
  });

  test(
    'kept interest and charges are growth, other income is money put in',
    () {
      LedgerTransaction record(String category, int paise) => move(
        category,
        DateTime(2026, 5, 1),
        [
          Posting('fund', paise),
          Posting(paise > 0 ? 'income' : 'expense', -paise),
        ],
        kind: paise > 0 ? TransactionKind.income : TransactionKind.expense,
        category: category,
      );
      final w = read(fund(opening: 10000), [
        record('Dividends', 700),
        record('Bank charges', -200),
        record('Gift received', 1000),
        record('Gold & jewellery', -400),
      ]);
      expect((w.value, w.invested, w.growth), (11100, 10600, 500));
    },
  );

  test('a matured deposit keeps the interest it paid out', () {
    final payout = move('payout', DateTime(2026, 6, 1), const [
      Posting('fd', -10000),
      Posting('fund', 10700),
      Posting('income', -700),
    ]);
    final fd = read(fund(id: 'fd', icon: 'fd', opening: 10000), [payout]);
    expect((fd.value, fd.growth, fd.used), (0, 700, true));
    // The interest was earned by the deposit, not where it went.
    expect(read(fund(), [payout]).growth, 0);
  });

  group('valuations', () {
    test('the total contributed corrects an opening balance', () {
      final w = read(
        fund(opening: 12000),
        [
          pay('sip', DateTime(2026, 6, 12), 1000),
          revalue(DateTime(2026, 6, 10), 500),
        ],
        items: [valuation(DateTime(2026, 6, 10), 12500, basis: 9000)],
        days: [DateTime(2026, 6, 1), today],
      );
      expect(w.putIn, [9000, 10000]);
      expect((w.value, w.growth, w.recentGrowth), (13500, 3500, 500));
      expect(w.waiting, isNull);
    });

    test('money never recorded arrives with the valuation, not as growth', () {
      final w = read(
        fund(),
        [revalue(DateTime(2026, 6, 10), 6000)],
        items: [valuation(DateTime(2026, 6, 10), 6000, basis: 5000)],
        days: [DateTime(2026, 6, 1), today],
      );
      expect(w.values, [0, 6000]);
      expect(w.putIn, [0, 5000]);
      expect((w.recentGrowth, w.percent), (1000, 20));
    });

    test('one that was only saved waits and changes nothing', () {
      final saved = valuation(DateTime(2026, 6, 10), 6000, basis: 9000);
      final w = read(fund(opening: 5000), [], items: [saved]);
      expect(w.waiting, saved);
      expect((w.value, w.growth, w.lastValued), (5000, 0, null));
      // An older one is of no use once a newer value was set.
      final later = read(
        fund(opening: 5000),
        [revalue(DateTime(2026, 6, 12), 100)],
        items: [saved],
      );
      expect(later.waiting, isNull);
    });

    test('one with a date to come is left out', () {
      final w = read(
        fund(opening: 5000),
        [],
        items: [valuation(DateTime(2026, 7, 1), 6000)],
      );
      expect(w.waiting, isNull);
    });

    test('go out of date, but not for deposits', () {
      expect(read(fund(opening: 100), []).staleOn(today), isTrue);
      expect(read(fund(icon: 'fd', opening: 100), []).staleOn(today), isFalse);
      final fresh = read(fund(opening: 100), [
        revalue(DateTime(2026, 6, 1), 5),
      ]);
      expect(fresh.staleOn(today), isFalse);
      expect(fresh.staleOn(DateTime(2026, 8, 1)), isTrue);
    });
  });

  test('gains and losses add up apart', () {
    final totals = InvestmentTotals(
      investmentWorths(
        accounts: [
          fund(id: 'a', opening: 100),
          fund(id: 'b', opening: 200),
        ],
        transactions: [
          revalue(DateTime(2026, 6, 1), 30, on: 'a'),
          revalue(DateTime(2026, 6, 1), -50, on: 'b'),
        ],
        items: const [],
        days: [DateTime(2026, 5, 1), today],
        today: today,
      ),
    );
    expect(totals.values, [300, 280]);
    expect(totals.putIn, [300, 300]);
    expect((totals.gains, totals.losses, totals.held), (30, 50, 280));
    expect(InvestmentTotals(const []).values, isEmpty);
  });

  test('the reasons add up to the change in net worth', () {
    final accounts = [fund(id: 'bank', icon: 'bank'), fund()];
    final records = [
      move('pay', DateTime(2026, 6, 2), const [
        Posting('bank', 5000),
        Posting('income', -5000),
      ], kind: TransactionKind.income),
      move('shop', DateTime(2026, 6, 3), const [
        Posting('bank', -1200),
        Posting('expense', 1200),
      ], kind: TransactionKind.expense),
      pay('sip', DateTime(2026, 6, 4), 2000),
      revalue(DateTime(2026, 6, 5), 300),
      move('lent', DateTime(2026, 6, 6), const [
        Posting('bank', -400),
        Posting('equity', 400),
      ]),
      revalue(DateTime(2026, 5, 5), 999),
    ];
    final span = StatSpan(DateTime(2026, 6), today);
    final why = worthChange(accounts, records, span, investments: {'fund'});
    expect(why, (earned: 5000, spent: 1200, revalued: 300, other: -400));
    final worth = balancesAt(accounts, records, [
      StatSpan(DateTime(2026, 5, 31), DateTime(2026, 5, 31)),
      span,
    ]);
    expect(
      why.earned - why.spent + why.revalued + why.other,
      worth[1] - worth[0],
    );
  });

  group('spending', () {
    LedgerTransaction spend(
      String id,
      String title,
      DateTime date,
      int paise, {
      String category = 'Groceries',
      String? refundOf,
    }) => LedgerTransaction(
      id: id,
      workspaceId: 'me',
      title: 'Weekly shop',
      payee: title,
      category: category,
      date: date,
      kind: TransactionKind.expense,
      refundOf: refundOf,
      postings: refundOf == null
          ? [Posting('bank', -paise), Posting('expense', paise)]
          : [Posting('bank', paise), Posting('expense', -paise)],
    );
    final now = StatSpan(DateTime(2026, 6), today);
    final before = StatSpan(DateTime(2026, 5), DateTime(2026, 5, 15));

    test('payees join their spellings and refunds', () {
      final entries = cashEntries([
        spend('1', 'BIG BAZAAR', DateTime(2026, 6, 1), 500),
        spend('2', 'Big Bazaar', DateTime(2026, 6, 4), 300),
        spend(
          '3',
          'Refund · Big Bazaar',
          DateTime(2026, 6, 5),
          100,
          refundOf: '2',
        ),
        spend('4', 'Tea stall', DateTime(2026, 6, 5), 20),
      ]);
      final groups = groupStats(entries, now, before, by: StatGroup.payee);
      expect(
        [for (final g in groups) (g.name, g.amount)],
        [('Big Bazaar', 700), ('Tea stall', 20)],
      );
      expect(
        entriesOf(entries, now, 'Big Bazaar', by: StatGroup.payee),
        hasLength(3),
      );
    });

    test('what changed includes a category that stopped', () {
      final moves = spendingMoves(
        cashEntries([
          spend('1', 'a', DateTime(2026, 5, 2), 900, category: 'Travel'),
          spend('2', 'b', DateTime(2026, 5, 2), 100),
          spend('3', 'c', DateTime(2026, 6, 2), 400),
          spend('4', 'd', DateTime(2026, 5, 3), 50, category: 'Fuel'),
          spend('5', 'e', DateTime(2026, 6, 3), 50, category: 'Fuel'),
        ]),
        now,
        before,
      );
      expect(moves, [
        (name: 'Travel', change: -900, now: 0, before: 900),
        (name: 'Groceries', change: 300, now: 400, before: 100),
      ]);
    });
  });
}
