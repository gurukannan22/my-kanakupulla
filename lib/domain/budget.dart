import 'ledger.dart';
import 'spent_for.dart';

/// A category limit, in paise. Null category covers all spending.
///
/// A budget either repeats every [periodMonths] months, or, when [startDate]
/// and [endDate] are both set, covers that one date range only (both days
/// included) and does not repeat.
class Budget {
  const Budget({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.limitPaise,
    this.category,
    this.periodMonths = 1,
    this.startDate,
    this.endDate,
    this.everyone = true,
  }) : assert(limitPaise > 0 && periodMonths > 0),
       assert((startDate == null) == (endDate == null));
  final String id, workspaceId, title;
  final String? category;
  final int limitPaise, periodMonths;
  final DateTime? startDate, endDate;

  /// Whether this budget counts all spending (`true`) or only `For: Me`
  /// (`false`, personal book only). Defaults to `true` so existing budgets
  /// keep their totals.
  final bool everyone;

  bool get oneTime => startDate != null && endDate != null;

  /// Whether everything [other] counts is also counted here.
  bool covers(Budget other) {
    if (workspaceId != other.workspaceId) return false;
    if (!everyone && other.everyone) return false;
    if (category != null &&
        category!.toLowerCase() != other.category?.toLowerCase()) {
      return false;
    }
    if (oneTime != other.oneTime) return false;
    return oneTime
        ? !startDate!.isAfter(other.startDate!) &&
              !endDate!.isBefore(other.endDate!)
        : periodMonths == other.periodMonths;
  }
}

enum BudgetStatus { within, close, over }

/// A budget is close to its limit once nine tenths of it is spent.
BudgetStatus budgetStatus(int spentPaise, int limitPaise) =>
    spentPaise > limitPaise
    ? BudgetStatus.over
    : spentPaise * 10 >= limitPaise * 9
    ? BudgetStatus.close
    : BudgetStatus.within;

/// The budgets that make up one total, so no spending is counted twice: a
/// budget inside a wider one, such as Groceries inside the whole month, is
/// left out. Of two that count the same spending, the lower limit is kept.
List<Budget> budgetsForTotal(List<Budget> budgets) {
  bool replaces(int a, int b) {
    if (!budgets[a].covers(budgets[b])) return false;
    if (!budgets[b].covers(budgets[a])) return true;
    final byLimit = budgets[a].limitPaise.compareTo(budgets[b].limitPaise);
    return byLimit < 0 || (byLimit == 0 && a < b);
  }

  return [
    for (final (i, budget) in budgets.indexed)
      if (!Iterable<int>.generate(budgets.length)
          .any((other) => other != i && replaces(other, i)))
        budget,
  ];
}

/// Calendar day as stored: `yyyy-mm-dd`.
String budgetDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Reads a stored one-time range; both days must be readable and in order,
/// otherwise the budget is treated as repeating.
(DateTime?, DateTime?) parseBudgetRange(Object? start, Object? end) {
  final a = parseBudgetDay(start), b = parseBudgetDay(end);
  if (a == null || b == null || b.isBefore(a)) return (null, null);
  return (a, b);
}

/// Reads a stored budget day; null or unreadable values mean "repeating".
DateTime? parseBudgetDay(Object? value) {
  if (value is! String || value.isEmpty) return null;
  final d = DateTime.tryParse(value);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Transfers and income never consume a spending budget. Shared expenses use
/// the viewer's share, matching the existing monthly summary. When provided,
/// [through] includes the entire named calendar day, not just earlier times.
/// A `Utilities` budget also counts `Electricity` unless another budget in the
/// same workspace covers `Electricity`. A `Me` budget (`everyone == false`)
/// counts only `For: Me` expenses and excludes `Not set`.
int budgetSpent(
  Budget budget,
  Iterable<LedgerTransaction> transactions,
  DateTime month, {
  DateTime? through,
  Iterable<Budget> budgets = const [],
}) => _budgetTotal(
  budget,
  transactions,
  month,
  through: through,
  budgets: budgets,
  onlyNotSet: false,
);

/// Spending matching [budget]'s period and category whose `For` is `Not set`.
/// Shown separately under a `Me` budget, never mixed into its total.
int budgetNotSetSpent(
  Budget budget,
  Iterable<LedgerTransaction> transactions,
  DateTime month, {
  DateTime? through,
  Iterable<Budget> budgets = const [],
}) => budget.everyone || budget.workspaceId != 'me'
    ? 0
    : _budgetTotal(
        budget,
        transactions,
        month,
        through: through,
        budgets: budgets,
        onlyNotSet: true,
      );

int _budgetTotal(
  Budget budget,
  Iterable<LedgerTransaction> transactions,
  DateTime month, {
  DateTime? through,
  Iterable<Budget> budgets = const [],
  required bool onlyNotSet,
}) {
  final period = budget.periodMonths <= 0 ? 1 : budget.periodMonths;
  final cutoff = through == null
      ? null
      : DateTime.utc(through.year, through.month, through.day + 1);
  final entries = rereadable(transactions);
  final shares = expenseShares(entries);
  final target = budget.category?.trim().toLowerCase();
  final categories = target == null ? null : expenseCategories(entries);
  final filterFor = !budget.everyone && budget.workspaceId == 'me';
  final forMap = filterFor ? expenseSpentFor(entries) : null;
  final includeElectricity =
      target == 'utilities' &&
      !budgets.any(
        (other) =>
            other.id != budget.id &&
            other.workspaceId == budget.workspaceId &&
            other.category?.trim().toLowerCase() == 'electricity',
      );
  bool matchesCategory(String? name) {
    if (target == null) return true;
    final key = name?.trim().toLowerCase();
    return key == target || (includeElectricity && key == 'electricity');
  }

  bool matchesFor(LedgerTransaction t) {
    if (!filterFor) return !onlyNotSet;
    final value = spentForKey(forMap?[t]);
    return onlyNotSet ? value.isEmpty : value == 'me';
  }

  DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  bool inPeriod(DateTime date) => budget.oneTime
      ? !day(date).isBefore(day(budget.startDate!)) &&
            !day(date).isAfter(day(budget.endDate!))
      : date.year == month.year &&
            (date.month - 1) ~/ period == (month.month - 1) ~/ period;
  final total = entries
      .where(
        (t) =>
            t.workspaceId == budget.workspaceId &&
            inPeriod(t.date) &&
            t.kind == TransactionKind.expense &&
            (cutoff == null ||
                DateTime.utc(
                  t.date.year,
                  t.date.month,
                  t.date.day,
                ).isBefore(cutoff)) &&
            matchesCategory(categories?[t]) &&
            matchesFor(t),
      )
      .fold(0, (sum, t) => sum + (shares[t] ?? 0));
  return total < 0 ? 0 : total;
}
