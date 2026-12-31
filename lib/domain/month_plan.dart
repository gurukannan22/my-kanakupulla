import 'budget.dart';
import 'insights.dart';
import 'spent_for.dart';
import 'statistics_period.dart';

/// The four parts of a month: money in, less the other three, is what is left.
enum MonthPart { moneyIn, mustPay, setAside, everyday }

/// What a line stands for, which decides its icon and colour.
enum MonthLineKind {
  income,
  bill,
  trackers,
  card,
  loan,
  pledge,
  person,
  goal,
  investment,
  budgets,
  everyday,
}

typedef MonthTotals = ({int moneyIn, int mustPay, int setAside, int everyday});

int leftOf(MonthTotals t) => t.moneyIn - t.mustPay - t.setAside - t.everyday;

/// `2027-02` for any day in February 2027.
String monthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

/// "February", for titles and the reminder.
String monthName(int month) => const [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
][month - 1];

/// Money the owner said will come in, for one [month] or for every month.
class ExpectedIncome {
  const ExpectedIncome({
    required this.id,
    required this.title,
    required this.amount,
    required this.day,
    this.month,
  });
  final String id, title;
  final int amount, day;

  /// A [monthKey], or null for every month.
  final String? month;

  Map<String, Object> toJson() => {
    'title': title,
    'amount': amount,
    'day': day,
    'month': ?month,
  };

  static ExpectedIncome? fromJson(String id, Object? raw) => switch (raw) {
    {
      'title': final String title,
      'amount': final int amount,
      'day': final int day,
    }
        when amount > 0 && day >= 1 && day <= 31 =>
      ExpectedIncome(
        id: id,
        title: title,
        amount: amount,
        day: day,
        month: raw['month'] is String ? raw['month'] as String : null,
      ),
    _ => null,
  };
}

/// Everything the owner chose about planning months. Amounts the app works
/// out by itself are never saved.
class MonthPlans {
  const MonthPlans({
    this.income = const {},
    this.always = const {},
    this.months = const {},
    this.finished = const {},
    this.remindDay,
    this.remindFrom,
  });

  final Map<String, ExpectedIncome> income;

  /// Amounts changed for every month, by [MonthLine.key].
  final Map<String, int> always;

  /// Amounts changed for one month, by [monthKey] and [MonthLine.key].
  final Map<String, Map<String, int>> months;

  /// What each finished plan added up to, to compare with what happened.
  final Map<String, MonthTotals> finished;

  /// Day of the month to plan the next one on. Null when it is off.
  final int? remindDay;

  /// The day the reminder was turned on, so it never asks about older months.
  final DateTime? remindFrom;

  bool get isEmpty =>
      income.isEmpty &&
      always.isEmpty &&
      months.isEmpty &&
      finished.isEmpty &&
      remindDay == null;

  int? changed(String month, String key) => months[month]?[key] ?? always[key];

  MonthPlans _with({
    Map<String, ExpectedIncome>? income,
    Map<String, int>? always,
    Map<String, Map<String, int>>? months,
    Map<String, MonthTotals>? finished,
  }) => MonthPlans(
    income: income ?? this.income,
    always: always ?? this.always,
    months: months ?? this.months,
    finished: finished ?? this.finished,
    remindDay: remindDay,
    remindFrom: remindFrom,
  );

  /// Sets the amount of [key]. A null [amount] goes back to the app's own.
  MonthPlans withAmount(
    String month,
    String key,
    int? amount, {
    required bool everyMonth,
  }) {
    final own = {...?months[month]}..remove(key);
    if (amount != null && !everyMonth) own[key] = amount;
    return _with(
      always: {
        for (final e in always.entries)
          if (e.key != key || (amount != null && !everyMonth)) e.key: e.value,
        if (amount != null && everyMonth) key: amount,
      },
      months: {
        for (final e in months.entries)
          if (e.key != month) e.key: e.value,
        if (own.isNotEmpty) month: own,
      },
    );
  }

  MonthPlans withIncome(ExpectedIncome value) =>
      _with(income: {...income, value.id: value});

  MonthPlans withoutIncome(String id) => _with(income: {...income}..remove(id));

  MonthPlans withFinished(String month, MonthTotals? totals) {
    final next = {...finished}..remove(month);
    if (totals != null) next[month] = totals;
    return _with(finished: next);
  }

  MonthPlans withReminder(int? day, DateTime today) => MonthPlans(
    income: income,
    always: always,
    months: months,
    finished: finished,
    remindDay: day,
    remindFrom: day == null ? null : remindFrom ?? localDay(today),
  );

  Map<String, Object> toJson() => {
    if (income.isNotEmpty)
      'income': income.map((id, v) => MapEntry(id, v.toJson())),
    if (always.isNotEmpty) 'always': always,
    if (months.isNotEmpty) 'months': months,
    if (finished.isNotEmpty)
      'finished': finished.map(
        (month, t) => MapEntry(month, {
          'in': t.moneyIn,
          'pay': t.mustPay,
          'aside': t.setAside,
          'everyday': t.everyday,
        }),
      ),
    'remindDay': ?remindDay,
    if (remindFrom case final from?) 'remindFrom': budgetDay(from),
  };

  factory MonthPlans.fromJson(Object? raw) {
    if (raw is! Map) return const MonthPlans();
    Map<String, int> amounts(Object? value) => {
      if (value is Map)
        for (final e in value.entries)
          if (e.key is String && e.value is int && (e.value as int) >= 0)
            e.key as String: e.value as int,
    };
    final income = raw['income'],
        months = raw['months'],
        finished = raw['finished'],
        day = raw['remindDay'];
    final reminds = day is int && day >= 1 && day <= 31;
    return MonthPlans(
      income: {
        if (income is Map)
          for (final e in income.entries)
            if (e.key case final String id)
              id: ?ExpectedIncome.fromJson(id, e.value),
      },
      always: amounts(raw['always']),
      months: {
        if (months is Map)
          for (final e in months.entries)
            if (e.key is String)
              if (amounts(e.value) case final own when own.isNotEmpty)
                e.key as String: own,
      },
      finished: {
        if (finished is Map)
          for (final e in finished.entries)
            if ((e.key, e.value) case (
              final String month,
              {
                'in': final int moneyIn,
                'pay': final int mustPay,
                'aside': final int setAside,
                'everyday': final int everyday,
              },
            ))
              month: (
                moneyIn: moneyIn,
                mustPay: mustPay,
                setAside: setAside,
                everyday: everyday,
              ),
      },
      remindDay: reminds ? day : null,
      remindFrom: reminds ? parseBudgetDay(raw['remindFrom']) : null,
    );
  }

  /// When to plan [month]: the chosen day of the month before it, or that
  /// month's last day when it is shorter.
  DateTime? reminderFor(DateTime month) {
    final day = remindDay;
    if (day == null) return null;
    final last = DateTime(month.year, month.month, 0);
    return DateTime(last.year, last.month, day < last.day ? day : last.day);
  }

  /// The month still waiting to be planned, or null. It stays until its plan
  /// is finished or the next month's day comes.
  DateTime? waiting(DateTime now) {
    final today = localDay(now), from = remindFrom;
    for (final ahead in const [1, 0]) {
      final month = DateTime(today.year, today.month + ahead);
      final on = reminderFor(month);
      if (on == null || on.isAfter(today)) continue;
      if (from != null && on.isBefore(from)) return null;
      return finished.containsKey(monthKey(month)) ? null : month;
    }
    return null;
  }

  /// Days to send a notification on, one for each month and day: every day
  /// from the chosen one until the plan is finished, up to [days] ahead.
  List<({DateTime month, DateTime day})> remindersFrom(
    DateTime now, {
    int days = 40,
  }) {
    final today = localDay(now);
    return [
      for (var i = 0; i <= days; i++)
        if (DateTime(today.year, today.month, today.day + i) case final day)
          if (waiting(day) case final month?) (month: month, day: day),
    ];
  }
}

/// One line of the plan.
class MonthLine {
  const MonthLine({
    required this.key,
    required this.part,
    required this.kind,
    required this.title,
    required this.usual,
    this.done = 0,
    this.settled = false,
    this.changedTo,
    this.day,
    this.count = 1,
    this.estimated = false,
    this.category,
    this.accountId,
    this.incomeId,
  });

  final String key, title;
  final MonthPart part;
  final MonthLineKind kind;

  /// What the app expects for the month, [done] included.
  final int usual;

  /// Received, paid, moved or spent so far.
  final int done;

  /// Nothing more is expected this month.
  final bool settled;

  /// The owner's own amount, when it replaces [usual].
  final int? changedTo;
  final DateTime? day;

  /// How many payments or budgets it adds up.
  final int count;
  final bool estimated;
  final String? category, accountId, incomeId;

  int get amount {
    if (settled) return done;
    final planned = changedTo ?? usual;
    return planned > done ? planned : done;
  }

  MonthLine withAmount(int amount) => MonthLine(
    key: key,
    part: part,
    kind: kind,
    title: title,
    usual: usual,
    done: done,
    settled: settled,
    changedTo: amount,
    day: day,
    count: count,
    estimated: estimated,
    category: category,
    accountId: accountId,
    incomeId: incomeId,
  );
}

class MonthPlanView {
  const MonthPlanView({
    required this.month,
    required this.lines,
    required this.past,
    required this.current,
    this.planned,
    this.short,
  });
  final DateTime month;
  final List<MonthLine> lines;

  /// Over, so every amount is what really happened.
  final bool past;
  final bool current;

  /// What the finished plan added up to.
  final MonthTotals? planned;

  /// The first account that runs out before a payment this month.
  final ({String account, String payment, int amount, DateTime day})? short;

  bool get finished => planned != null;

  List<MonthLine> of(MonthPart part) => [
    for (final line in lines)
      if (line.part == part) line,
  ];

  int total(MonthPart part) =>
      of(part).fold(0, (sum, line) => sum + line.amount);

  MonthTotals get totals => (
    moneyIn: total(MonthPart.moneyIn),
    mustPay: total(MonthPart.mustPay),
    setAside: total(MonthPart.setAside),
    everyday: total(MonthPart.everyday),
  );

  int get left => leftOf(totals);

  MonthPlanView withLine(MonthLine changed) => MonthPlanView(
    month: month,
    past: past,
    current: current,
    planned: planned,
    short: short,
    lines: [for (final l in lines) l.key == changed.key ? changed : l],
  );
}

/// Whether [budget] counts spending on [category] that was for [spentFor].
bool budgetCounts(
  Budget budget,
  String category,
  String? spentFor,
  Iterable<Budget> all,
) {
  if (!budget.everyone && spentForKey(spentFor) != 'me') return false;
  final target = budget.category?.trim().toLowerCase();
  if (target == null) return true;
  final key = category.trim().toLowerCase();
  return key == target ||
      (target == 'utilities' &&
          key == 'electricity' &&
          !all.any((b) => b.category?.trim().toLowerCase() == 'electricity'));
}

/// The three finished months before [month].
List<StatSpan> finishedBefore(DateTime month, {int count = 3}) => [
  for (var back = 1; back <= count; back++)
    StatSpan(
      DateTime(month.year, month.month - back),
      DateTime(month.year, month.month - back + 1, 0),
    ),
];

/// Everyday spending of a month, from bank and cash only. What goes on a card
/// is paid with a later card bill, so counting it here would count it twice.
///
/// [entries] leave out payments that have a line of their own. [bills] are
/// the month's planned payments, which a budget may already include.
({int budgets, int budgetsSpent, int other, int otherSpent}) everydayMoney({
  required StatSpan month,
  required List<StatSpan> before,
  required Iterable<CashEntry> entries,
  required bool Function(CashEntry entry) fromCash,
  required List<Budget> budgets,
  required Iterable<({String category, String? spentFor, int amount})> bills,
}) {
  bool covered(String category, String? spentFor) =>
      budgets.any((b) => budgetCounts(b, category, spentFor, budgets));
  var budgetsSpent = 0, otherSpent = 0;
  var pastCash = 0, pastCard = 0, pastOther = 0;
  final active = <StatSpan>{};
  for (final e in entries) {
    if (e.expense == 0) continue;
    final inBudget = covered(e.category, e.spentFor), cash = fromCash(e);
    if (month.contains(e.date)) {
      if (!cash) continue;
      inBudget ? budgetsSpent += e.expense : otherSpent += e.expense;
      continue;
    }
    for (final span in before) {
      if (!span.contains(e.date)) continue;
      active.add(span);
      if (inBudget) {
        cash ? pastCash += e.expense : pastCard += e.expense;
      } else if (cash) {
        pastOther += e.expense;
      }
      break;
    }
  }
  int atLeastZero(int value) => value < 0 ? 0 : value;
  final limit = budgets.fold(0, (sum, b) => sum + b.limitPaise);
  final inside = bills
      .where((b) => covered(b.category, b.spentFor))
      .fold(0, (sum, b) => sum + b.amount);
  final free = atLeastZero(limit - inside);
  final cash = atLeastZero(pastCash), card = atLeastZero(pastCard);
  return (
    budgets: cash + card == 0 ? free : (free * cash / (cash + card)).round(),
    budgetsSpent: atLeastZero(budgetsSpent),
    other: active.isEmpty
        ? 0
        : atLeastZero((pastOther / active.length).round()),
    otherSpent: atLeastZero(otherSpent),
  );
}

/// The middle month's income of [before] and the day most of it came. Null
/// unless two of them had income, as one month is not a habit.
({int amount, int day, bool salary})? usualIncome(
  Iterable<CashEntry> entries,
  List<StatSpan> before,
) {
  final list = entries.toList();
  final totals = <int>[], days = <int>[];
  var salary = true;
  for (final span in before) {
    final earned = [
      for (final e in list)
        if (e.income > 0 && span.contains(e.date)) e,
    ];
    if (earned.isEmpty) continue;
    totals.add(earned.fold(0, (sum, e) => sum + e.income));
    days.add(
      localDay(earned.reduce((a, b) => b.income > a.income ? b : a).date).day,
    );
    salary &= earned.every((e) => e.category.toLowerCase() == 'salary');
  }
  if (totals.length < 2) return null;
  totals.sort();
  days.sort();
  final middle = (totals.length - 1) ~/ 2;
  return (
    amount: totals.length.isOdd
        ? totals[middle]
        : ((totals[middle] + totals[middle + 1]) / 2).round(),
    day: days[middle],
    salary: salary,
  );
}
