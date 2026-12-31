import 'debt.dart';
import 'ledger.dart';
import 'planned_payment.dart';
import 'planner.dart';

/// Income and spending of one month, in paise.
typedef MonthStat = ({DateTime month, int income, int expense});

/// One category in a month, next to what it cost in the month before.
typedef CategoryStat = ({String category, int amount, int before});

/// Net worth at the end of a month.
typedef WorthPoint = ({DateTime month, int worth});

/// Accounts of one sort and their total. Totals are always positive.
typedef WorthGroup = ({String label, int amount, List<AccountShare> accounts});
typedef AccountShare = ({LedgerAccount account, int amount});

typedef BalanceSheet = ({
  List<WorthGroup> owned,
  List<WorthGroup> owed,
  int ownedTotal,
  int owedTotal,
});

DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

/// The last [count] months up to [until], oldest first. Months without any
/// record are kept, so gaps stay visible.
List<MonthStat> monthlySeries(
  Iterable<LedgerTransaction> transactions,
  DateTime until, {
  int count = 6,
}) {
  final records = rereadable(transactions);
  final shares = expenseShares(records);
  final income = <DateTime, int>{}, expense = <DateTime, int>{};
  for (final t in records) {
    final month = _monthOf(t.date);
    final earned =
        (t.kind == TransactionKind.income ? t.amountPaise : 0) +
        t.depositPayoutInterestPaise;
    income[month] = (income[month] ?? 0) + earned;
    expense[month] = (expense[month] ?? 0) + (shares[t] ?? 0);
  }
  return [
    for (var i = count - 1; i >= 0; i--)
      () {
        final month = DateTime(until.year, until.month - i);
        return (
          month: month,
          income: income[month] ?? 0,
          expense: expense[month] ?? 0,
        );
      }(),
  ];
}

/// Typical spending in a month: the mean of the finished months that have
/// records. Null until two such months exist, as one month is not a habit.
int? usualMonthlySpending(Iterable<MonthStat> months, DateTime today) {
  final finished = [
    for (final m in months)
      if (m.month.isBefore(_monthOf(today)) && (m.expense > 0 || m.income > 0))
        m.expense,
  ];
  if (finished.length < 2) return null;
  return (finished.reduce((a, b) => a + b) / finished.length).round();
}

/// Spending by category in [month], largest first. While the month is still
/// running, only the same days of the month before are compared.
List<CategoryStat> categoryStats(
  Iterable<LedgerTransaction> transactions,
  DateTime month, {
  required DateTime today,
}) {
  final records = rereadable(transactions);
  final shares = expenseShares(records);
  final names = expenseCategories(records);
  final current = _monthOf(month);
  final previous = DateTime(month.year, month.month - 1);
  final running = current == _monthOf(today);
  final now = <String, int>{}, before = <String, int>{};
  for (final t in records) {
    final share = shares[t] ?? 0;
    if (share == 0) continue;
    final name = names[t] ?? t.category;
    final at = _monthOf(t.date);
    if (at == current) {
      now[name] = (now[name] ?? 0) + share;
    } else if (at == previous && (!running || t.date.day <= today.day)) {
      before[name] = (before[name] ?? 0) + share;
    }
  }
  return [
    for (final e in now.entries)
      (category: e.key, amount: e.value, before: before[e.key] ?? 0),
  ]..sort((a, b) {
    final byAmount = b.amount.compareTo(a.amount);
    return byAmount != 0 ? byAmount : a.category.compareTo(b.category);
  });
}

/// Net worth at the end of each of the last [count] months, oldest first.
List<WorthPoint> netWorthSeries(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
  DateTime until, {
  int count = 6,
}) {
  final own = [
    for (final a in accounts)
      if (a.isFinancialAccount) a,
  ];
  final ids = {for (final a in own) a.id};
  final first = DateTime(until.year, until.month - count + 1);
  var worth = own.fold<int>(0, (sum, a) => sum + a.openingPaise);
  final changes = <DateTime, int>{};
  for (final t in transactions) {
    var change = 0;
    for (final p in t.postings) {
      if (ids.contains(p.accountId)) change += p.amountPaise;
    }
    if (t.date.isBefore(first)) {
      worth += change;
    } else {
      final month = _monthOf(t.date);
      changes[month] = (changes[month] ?? 0) + change;
    }
  }
  return [
    for (var i = 0; i < count; i++)
      () {
        final month = DateTime(first.year, first.month + i);
        worth += changes[month] ?? 0;
        return (month: month, worth: worth);
      }(),
  ];
}

String _ownedLabel(LedgerAccount a) {
  if (a.kind == AccountKind.liability) return 'Paid in advance';
  if (a.isGoldInvestment || a.icon == 'jewellery') return 'Gold';
  if (a.termDepositType != null) return 'Deposits';
  if (a.icon == 'invest') return 'Investments';
  if (a.icon == 'cash') return 'Cash';
  return 'Bank accounts';
}

String _owedLabel(LedgerAccount a) {
  if (a.kind == AccountKind.asset) return 'Overdrawn accounts';
  return a.icon == 'card' ? 'Credit cards' : 'Loans';
}

/// What the accounts hold and what is owed on them, each largest first. The
/// two totals differ by exactly the net worth.
BalanceSheet balanceSheet(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
) {
  final balances = {
    for (final a in accounts)
      if (a.isFinancialAccount) a.id: a.openingPaise,
  };
  for (final t in transactions) {
    for (final p in t.postings) {
      final held = balances[p.accountId];
      if (held != null) balances[p.accountId] = held + p.amountPaise;
    }
  }
  final owned = <String, List<AccountShare>>{};
  final owed = <String, List<AccountShare>>{};
  for (final a in accounts) {
    final balance = balances[a.id] ?? 0;
    if (balance > 0) {
      (owned[_ownedLabel(a)] ??= []).add((account: a, amount: balance));
    } else if (balance < 0) {
      (owed[_owedLabel(a)] ??= []).add((account: a, amount: -balance));
    }
  }
  List<WorthGroup> grouped(Map<String, List<AccountShare>> all) => [
    for (final e in all.entries)
      (
        label: e.key,
        amount: e.value.fold(0, (sum, s) => sum + s.amount),
        accounts: e.value..sort((a, b) => b.amount.compareTo(a.amount)),
      ),
  ]..sort((a, b) => b.amount.compareTo(a.amount));
  int total(List<WorthGroup> groups) =>
      groups.fold(0, (sum, g) => sum + g.amount);
  final have = grouped(owned), owe = grouped(owed);
  return (
    owned: have,
    owed: owe,
    ownedTotal: total(have),
    owedTotal: total(owe),
  );
}

/// Open amounts between people. Accounts do not hold these, so net worth does
/// not count them.
({int toGet, int toPay}) openWithPeople(
  Iterable<Debt> debts, {
  required DateTime today,
}) {
  var toGet = 0, toPay = 0;
  for (final debt in debts) {
    if (debt.isClosed) continue;
    if (debt.kind == DebtKind.lent) {
      toGet += debt.owedOn(today);
    } else {
      toPay += debt.owedOn(today);
    }
  }
  return (toGet: toGet, toPay: toPay);
}

/// Each date up to [until] on which [bill] is still to be paid, overdue ones
/// included. Follows the plan's own repeat rule, also when counted in days.
List<({PlannerItem item, DateTime date, int amount})> occurrencesUntil(
  PlannerItem bill,
  DateTime until, {
  bool Function(PlannerItem occurrence)? include,
}) {
  final due = <({PlannerItem item, DateTime date, int amount})>[];
  var next = bill;
  for (var step = 0; step < 400; step++) {
    final date = next.date;
    if (next.done || date == null) break;
    if (paymentDay(date).isAfter(paymentDay(until))) break;
    if (include?.call(next) ?? true) {
      due.add((item: bill, date: date, amount: next.amount));
    }
    if (!next.repeats) break;
    final following = next.advance();
    if (following.date == null || !following.date!.isAfter(date)) break;
    next = following;
  }
  return due;
}

/// Cost of planned bills up to [until], overdue ones included.
int upcomingBills(Iterable<PlannerItem> items, DateTime until) => [
  for (final bill in items)
    if (bill.type == PlanType.bill) ...occurrencesUntil(bill, until),
].fold(0, (sum, d) => sum + d.amount);

/// Largest value rounded up to a step that reads well on an axis.
int axisTop(int paise) {
  if (paise <= 0) return 100;
  var step = 100;
  while (step * 10 < paise) {
    step *= 10;
  }
  for (final times in const [1, 2, 3, 4, 5, 6, 8, 10]) {
    if (step * times >= paise) return step * times;
  }
  return step * 10;
}

/// Bottom and top of an axis for values that need not start at zero. The steps
/// are at least a tenth of the largest value, so a small change looks small
/// and the two ends never read the same.
({int low, int high}) axisRange(List<int> values) {
  var least = values.first, most = values.first;
  for (final v in values) {
    if (v < least) least = v;
    if (v > most) most = v;
  }
  final largest = most.abs() > least.abs() ? most.abs() : least.abs();
  final wanted = [
    100,
    (largest / 10).ceil(),
    ((most - least) / 2).ceil(),
  ].reduce((a, b) => a > b ? a : b);
  var step = 100;
  while (step < wanted) {
    // 1, 2, 5, 10, 20, 50 …
    step = '$step'.startsWith('2') ? step ~/ 2 * 5 : step * 2;
  }
  var low = (least / step).floor() * step;
  var high = (most / step).ceil() * step;
  if (low == high) {
    high += step;
    if (low > 0) low -= step;
  }
  return (low: low, high: high);
}

/// Short rupee text for chart axes: ₹900, ₹25K, ₹1.5L, ₹2Cr.
String shortRupees(int paise) {
  final sign = paise < 0 ? '−' : '';
  final rupees = paise.abs() / 100;
  String cut(double v) {
    final text = v.toStringAsFixed(v < 100 ? 1 : 0);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  if (rupees >= 9995000) return '$sign₹${cut(rupees / 10000000)}Cr';
  if (rupees >= 99950) return '$sign₹${cut(rupees / 100000)}L';
  if (rupees >= 1000) return '$sign₹${cut(rupees / 1000)}K';
  return '$sign₹${rupees.round()}';
}
