import 'categories.dart';
import 'ledger.dart';
import 'planner.dart';
import 'spent_for.dart';
import 'statistics.dart';
import 'statistics_period.dart';
import 'tracked_plan.dart';

/// Income or spending counted from one record. Transfers and revaluations
/// never appear; a refund is negative spending on its own date.
class CashEntry {
  const CashEntry(
    this.record,
    this.category, {
    this.income = 0,
    this.expense = 0,
    this.spentFor,
  });
  final LedgerTransaction record;
  final String category;
  final int income, expense;
  final String? spentFor;
  DateTime get date => record.date;
}

/// Reads [transactions] once. Shares and refund categories need every record,
/// so [accounts] narrows the result and not the input.
List<CashEntry> cashEntries(
  Iterable<LedgerTransaction> transactions, {
  Set<String>? accounts,
}) {
  final records = rereadable(transactions);
  final shares = expenseShares(records);
  final names = expenseCategories(records);
  final recipients = expenseSpentFor(records);
  return [
    for (final t in records)
      if (accounts == null ||
          t.postings.any((p) => accounts.contains(p.accountId)))
        if (t.kind == TransactionKind.income)
          CashEntry(t, t.category, income: t.amountPaise)
        else if (t.kind == TransactionKind.expense)
          CashEntry(
            t,
            names[t] ?? t.category,
            expense: shares[t] ?? 0,
            spentFor: recipients[t],
          )
        else if (t.depositPayoutInterestPaise != 0)
          CashEntry(t, 'Interest', income: t.depositPayoutInterestPaise),
  ];
}

typedef Flow = ({int income, int expense, int incomeCount, int expenseCount});

Flow flowIn(Iterable<CashEntry> entries, StatSpan span) {
  var income = 0, expense = 0, incomeCount = 0, expenseCount = 0;
  for (final e in entries) {
    if (!span.contains(e.date)) continue;
    income += e.income;
    expense += e.expense;
    if (e.income != 0) incomeCount++;
    if (e.expense != 0) expenseCount++;
  }
  return (
    income: income,
    expense: expense,
    incomeCount: incomeCount,
    expenseCount: expenseCount,
  );
}

List<Flow> flowsIn(Iterable<CashEntry> entries, List<StatSpan> spans) {
  final list = entries.toList();
  return [for (final span in spans) flowIn(list, span)];
}

/// Adds each value to the ones before it.
List<int> runningTotal(Iterable<int> values) {
  var sum = 0;
  return [for (final v in values) sum += v];
}

/// Change from [before] to [now] in whole percent. Null when there is nothing
/// sensible to compare with.
int? percentChange(int now, int before) =>
    before <= 0 ? null : ((now - before) * 100 / before).round();

/// What spending or income is added up by.
enum StatGroup {
  category('Categories', 'categories', 'Other'),
  label('Labels', 'labels', 'No label'),
  payee('Paid to', 'names', 'No name'),
  recipient('By who', 'people', spentForUnset);

  const StatGroup(this.title, this.noun, this.none);
  final String title, noun;

  /// The name of the group for records without one.
  final String none;
}

typedef GroupStat = ({String name, int amount, int before, int count});

/// Spending or income in [now] by category, largest first, next to [before].
/// By label, a record with two labels counts under both, and a refund without
/// labels lowers those of its purchase. By payee, names that differ only in
/// small words count as one and a refund lowers its purchase's payee.
List<GroupStat> groupStats(
  Iterable<CashEntry> entries,
  StatSpan now,
  StatSpan before, {
  bool income = false,
  StatGroup by = StatGroup.category,
}) {
  final sums = <String, (int, int, int)>{};
  final payees = by == StatGroup.payee ? _Payees(entries) : null;
  final labels = {
    if (by == StatGroup.label)
      for (final e in entries) e.record.id: e.record.labels,
  };
  Set<String> labelsOf(LedgerTransaction t) {
    final own = t.labels.isEmpty ? labels[t.refundOf] ?? t.labels : t.labels;
    return own.isEmpty ? {''} : own.toSet();
  }

  for (final e in entries) {
    final value = income ? e.income : e.expense;
    if (value == 0) continue;
    final current = now.contains(e.date);
    if (!current && !before.contains(e.date)) continue;
    final names = switch (by) {
      StatGroup.category => {e.category.trim()},
      StatGroup.label => labelsOf(e.record),
      StatGroup.payee => {payees!.of(e.record)},
      StatGroup.recipient => {normalizeSpentFor(e.spentFor) ?? ''},
    };
    for (final name in names) {
      final (a, b, n) = sums[name] ?? (0, 0, 0);
      sums[name] = current ? (a + value, b, n + 1) : (a, b + value, n);
    }
  }
  return [
    for (final e in sums.entries)
      if (e.value.$3 > 0)
        (
          name: e.key,
          amount: e.value.$1,
          before: e.value.$2,
          count: e.value.$3,
        ),
  ]..sort((a, b) {
    final byAmount = b.amount.compareTo(a.amount);
    return byAmount != 0 ? byAmount : a.name.compareTo(b.name);
  });
}

/// Finds who a record was paid to. Every spelling of one name reads as its
/// newest one.
class _Payees {
  _Payees(Iterable<CashEntry> entries) {
    for (final e in entries) {
      _names[e.record.id] = e.record.payeeName;
      if (e.record.refundOf != null || e.record.payeeName.isEmpty) continue;
      final key = _key(e.record.payeeName);
      final held = _newest[key];
      if (held == null || e.date.isAfter(held.date)) _newest[key] = e.record;
    }
  }
  final _names = <String, String>{}, _keys = <String, String>{};
  final _newest = <String, LedgerTransaction>{};

  String _key(String name) => _keys.putIfAbsent(name, () => titleKey(name));

  String of(LedgerTransaction t) {
    final name = _names[t.refundOf] ?? t.payeeName;
    if (name.isEmpty) return '';
    return _newest[_key(name)]?.payeeName ?? name;
  }
}

/// The spending in [span] that [groupStats] counts under [name].
List<CashEntry> entriesOf(
  Iterable<CashEntry> entries,
  StatSpan span,
  String name, {
  bool income = false,
  StatGroup by = StatGroup.category,
}) {
  final payees = by == StatGroup.payee ? _Payees(entries) : null;
  return [
    for (final e in entries)
      if ((income ? e.income : e.expense) != 0 && span.contains(e.date))
        if (switch (by) {
          StatGroup.category => e.category.trim() == name,
          StatGroup.label when name.isEmpty => e.record.labels.isEmpty,
          StatGroup.label => e.record.labels.contains(name),
          StatGroup.payee => payees!.of(e.record) == name,
          StatGroup.recipient => (normalizeSpentFor(e.spentFor) ?? '') == name,
        })
          e,
  ];
}

/// How much more or less was spent on a category than before.
typedef SpendingMove = ({String name, int change, int now, int before});

/// The categories that moved spending the most, largest change first. One that
/// stopped completely counts too.
List<SpendingMove> spendingMoves(
  Iterable<CashEntry> entries,
  StatSpan now,
  StatSpan before,
) {
  final list = entries.toList();
  final sums = {
    for (final g in groupStats(list, before, now)) g.name: (g.before, g.amount),
    for (final g in groupStats(list, now, before)) g.name: (g.amount, g.before),
  };
  return [
    for (final MapEntry(key: name, value: (a, b)) in sums.entries)
      if (a != b) (name: name, change: a - b, now: a, before: b),
  ]..sort((a, b) {
    final bySize = b.change.abs().compareTo(a.change.abs());
    return bySize != 0 ? bySize : a.name.compareTo(b.name);
  });
}

/// How free a person is to skip a cost.
enum SpendingNeed {
  must('Must', 'Rent, bills, health and other costs you cannot skip'),
  need('Need', 'Everyday living, where the amount is partly up to you'),
  want('Want', 'Nice to have, and the first place to cut back');

  const SpendingNeed(this.label, this.meaning);
  final String label, meaning;
}

const _must = {
  'Rent', 'Shared flat', 'Utilities', 'Electricity', 'Cooking gas', //
  'Drinking water', 'Maintenance', 'Health', 'Medicines', 'Insurance', 'Taxes',
  'Mobile & internet', 'Documents & fees', 'Bank charges', 'Education',
};
const _need = {
  'Groceries', 'Office lunch', 'House help', 'Home', 'Repairs', 'Transport', //
  'Travel home', 'Cab and auto', 'Fuel', 'Vehicle care', 'Parking and tolls',
  'Family', 'Kids', 'Weddings & functions', 'Pets', 'Personal care', 'Clothes',
  'Work expenses',
};

/// Null for a category the app cannot place, so it is never guessed.
SpendingNeed? spendingNeed(String category) {
  final text = category.toLowerCase();
  if (text.contains('interest') || text.contains('emi')) {
    return SpendingNeed.must;
  }
  final name = categoryLike(category)?.name;
  if (name == null) return null;
  if (_must.contains(name)) return SpendingNeed.must;
  return _need.contains(name) ? SpendingNeed.need : SpendingNeed.want;
}

/// Money that can be spent today: bank accounts and cash.
bool isSpendable(LedgerAccount a) =>
    a.kind == AccountKind.asset && !a.isInvestmentAccount;

/// What [accounts] held together at the end of each span.
List<int> balancesAt(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
  List<StatSpan> spans,
) {
  final ids = {for (final a in accounts) a.id};
  final opening = accounts.fold<int>(0, (sum, a) => sum + a.openingPaise);
  final changes = [
    for (final t in transactions)
      for (final p in t.postings)
        if (ids.contains(p.accountId)) (t.date, p.amountPaise),
  ];
  return [
    for (final span in spans)
      changes.fold(opening, (sum, c) {
        final (date, paise) = c;
        return localDay(date).isAfter(span.last) ? sum : sum + paise;
      }),
  ];
}

/// One date on which a plan asks for money.
typedef DuePayment = ({PlannerItem item, DateTime date, int amount});

/// Every payment due up to [until], overdue ones first. Follows each plan's
/// own repeat rule. A card statement counts once.
List<DuePayment> duePayments(
  Iterable<PlannerItem> items,
  DateTime until, {
  bool Function(PlannerItem occurrence)? include,
}) => [
  for (final item in items)
    if (item.type == PlanType.bill)
      ...occurrencesUntil(item, until, include: include)
    else if (item.repaymentCardId != null)
      if (!item.done &&
          item.amount > 0 &&
          item.date != null &&
          !localDay(item.date!).isAfter(localDay(until)) &&
          (include?.call(item) ?? true))
        (item: item, date: item.date!, amount: item.amount),
]..sort((a, b) => a.date.compareTo(b.date));

/// The category a plan's payment will be recorded under.
String planCategory(PlannerItem item, Map<String, LedgerAccount> accounts) {
  final destination = accounts[item.destinationAccount];
  if (destination != null && destination.kind == AccountKind.liability) {
    return destination.icon == 'card' ? 'Card bills' : 'Loan repayments';
  }
  if (item.isTransfer) {
    return destination != null && isSpendable(destination)
        ? 'Own transfers'
        : 'Savings and investments';
  }
  return item.note.trim().isEmpty ? 'Other' : item.note.trim();
}

/// Where the bank and cash balance is heading. Every estimate is null when
/// there is too little history, and is then left out of [end].
class CashForecast {
  const CashForecast({
    required this.start,
    required this.planned,
    required this.everyday,
    required this.income,
    required this.incomeOn,
    required this.days,
    required this.cardDebt,
  });
  final int start, planned;
  final int? everyday, income;
  final DateTime? incomeOn;

  /// Expected balance at the end of today and of each day after it.
  final List<({DateTime day, int balance})> days;

  /// Owed on cards beyond the card payments already planned.
  final int cardDebt;

  int get end => days.last.balance;
  ({DateTime day, int balance}) get lowest =>
      days.reduce((a, b) => b.balance < a.balance ? b : a);
}

/// Fewest days of records needed before a usual spending rate means anything.
const _historyNeeded = 14;

/// Looks [length] days ahead: money held, less planned payments that leave the
/// bank or cash and the usual everyday spending, plus the usual income.
/// [plannedRecords] were created by a plan, so they are not everyday spending.
CashForecast cashForecast({
  required List<LedgerAccount> accounts,
  required List<LedgerTransaction> transactions,
  required List<PlannerItem> items,
  required Set<String> plannedRecords,
  required DateTime today,
  int length = 30,
}) {
  final now = DateTime(today.year, today.month, today.day);
  DateTime ahead(int days) => DateTime(now.year, now.month, now.day + days);
  final byId = {for (final a in accounts) a.id: a};
  final cash = accounts.where(isSpendable).toList();
  final cashIds = {for (final a in cash) a.id};
  final start = cash.fold<int>(
    0,
    (sum, a) => sum + accountBalance(a, transactions),
  );

  // Planned payments that really take money out of the bank or cash.
  final leaving = <DateTime, int>{};
  var planned = 0, plannedOnCards = 0;
  for (final due in duePayments(items, ahead(length))) {
    final source = byId[due.item.account];
    if (source != null && !isSpendable(source)) continue;
    final target = byId[due.item.destinationAccount];
    if (target != null && isSpendable(target)) continue;
    if (target != null && target.icon == 'card') plannedOnCards += due.amount;
    final day = due.date.isBefore(now) ? now : localDay(due.date);
    leaving[day] = (leaving[day] ?? 0) + due.amount;
    planned += due.amount;
  }

  final entries = cashEntries(transactions, accounts: cashIds);
  final past = [
    for (final e in entries)
      if (!localDay(e.date).isAfter(now)) e,
  ];

  int? perDay;
  if (past.isNotEmpty) {
    final first = past
        .map((e) => localDay(e.date))
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final from = first.isAfter(ahead(-89)) ? first : ahead(-89);
    final window = StatSpan(from, now);
    if (window.days >= _historyNeeded) {
      final fromPlans = {
        ...plannedRecords,
        for (final i in items)
          if (i.recordId != null) i.recordId!,
      };
      final spent = past
          .where(
            (e) => window.contains(e.date) && !fromPlans.contains(e.record.id),
          )
          .fold<int>(0, (sum, e) => sum + e.expense);
      perDay = spent <= 0 ? 0 : (spent / window.days).round();
    }
  }

  final expected = _expectedIncome(past, now, ahead(length));
  final days = <({DateTime day, int balance})>[];
  var balance = start - (leaving[now] ?? 0);
  days.add((day: now, balance: balance));
  for (var i = 1; i <= length; i++) {
    final day = ahead(i);
    balance -= (leaving[day] ?? 0) + (perDay ?? 0);
    if (expected != null && expected.day == day) balance += expected.amount;
    days.add((day: day, balance: balance));
  }

  final owed = accounts
      .where((a) => a.kind == AccountKind.liability && a.icon == 'card')
      .fold<int>(0, (sum, a) {
        final held = accountBalance(a, transactions);
        return held < 0 ? sum - held : sum;
      });
  return CashForecast(
    start: start,
    planned: planned,
    everyday: perDay == null ? null : perDay * length,
    income: expected?.amount,
    incomeOn: expected?.day,
    days: days,
    cardDebt: owed > plannedOnCards ? owed - plannedOnCards : 0,
  );
}

int _median(List<int> values) {
  final sorted = [...values]..sort();
  final middle = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[middle]
      : ((sorted[middle - 1] + sorted[middle]) / 2).round();
}

/// The usual month's income on its usual day, from the last three finished
/// months. Two of them must have income, as one month is not a habit.
({DateTime day, int amount})? _expectedIncome(
  List<CashEntry> past,
  DateTime now,
  DateTime until,
) {
  final totals = <int>[], paydays = <int>[];
  var thisMonth = 0;
  for (var back = 0; back <= 3; back++) {
    final month = DateTime(now.year, now.month - back);
    final earned = [
      for (final e in past)
        if (e.income > 0 &&
            e.date.year == month.year &&
            e.date.month == month.month)
          e,
    ];
    final total = earned.fold<int>(0, (sum, e) => sum + e.income);
    if (back == 0) {
      thisMonth = total;
    } else if (total > 0) {
      totals.add(total);
      paydays.add(
        earned.reduce((a, b) => b.income > a.income ? b : a).date.day,
      );
    }
  }
  if (totals.length < 2) return null;
  final usual = _median(totals), payday = _median(paydays);
  DateTime on(int year, int month) {
    final last = DateTime(year, month + 1, 0);
    return payday > last.day ? last : DateTime(year, month, payday);
  }

  // Already paid this month, or the usual day has gone by.
  var day = on(now.year, now.month);
  if (thisMonth * 2 >= usual || !day.isAfter(now)) {
    day = on(now.year, now.month + 1);
  }
  return day.isAfter(until) ? null : (day: day, amount: usual);
}

typedef CardUse = ({LedgerAccount account, int owed, int? limit});

/// What is owed on every card next to its limit, most used first.
List<CardUse> cardUse(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
) {
  double part(CardUse c) =>
      c.limit == null || c.limit == 0 ? -1 : c.owed / c.limit!;
  return [
    for (final a in accounts)
      if (a.kind == AccountKind.liability && a.icon == 'card')
        () {
          final held = accountBalance(a, transactions);
          return (
            account: a,
            owed: held < 0 ? -held : 0,
            limit: a.cardDetails?.limitPaise,
          );
        }(),
  ]..sort((a, b) => part(b).compareTo(part(a)));
}

typedef DebtLoad = ({
  List<({PlannerItem item, int monthly})> repayments,
  int monthly,
  int? income,
});

/// Regular loan and card instalments a month, next to a usual month's income.
DebtLoad debtLoad(
  Iterable<PlannerItem> items,
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
  DateTime today,
) {
  final byId = {for (final a in accounts) a.id: a};
  final repayments = [
    for (final item in items)
      if (item.type == PlanType.bill &&
          !item.done &&
          item.repeats &&
          byId[item.destinationAccount]?.kind == AccountKind.liability)
        (item: item, monthly: (item.yearlyCost / 12).round()),
  ]..sort((a, b) => b.monthly.compareTo(a.monthly));
  final entries = cashEntries(transactions);
  final months = [
    for (var back = 1; back <= 3; back++)
      flowIn(
        entries,
        StatSpan(
          DateTime(today.year, today.month - back),
          DateTime(today.year, today.month - back + 1, 0),
        ),
      ).income,
  ].where((v) => v > 0).toList();
  // Until a month has finished, this month's income is the best there is.
  final running = flowIn(
    entries,
    StatSpan(DateTime(today.year, today.month), today),
  ).income;
  return (
    repayments: repayments,
    monthly: repayments.fold(0, (sum, r) => sum + r.monthly),
    income: months.isNotEmpty
        ? _median(months)
        : running > 0
        ? running
        : null,
  );
}
