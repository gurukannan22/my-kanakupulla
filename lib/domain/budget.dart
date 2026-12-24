import 'ledger.dart';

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
  }) : assert(limitPaise > 0 && periodMonths > 0),
       assert((startDate == null) == (endDate == null));
  final String id, workspaceId, title;
  final String? category;
  final int limitPaise, periodMonths;
  final DateTime? startDate, endDate;

  bool get oneTime => startDate != null && endDate != null;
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
int budgetSpent(
  Budget budget,
  Iterable<LedgerTransaction> transactions,
  DateTime month, {
  DateTime? through,
}) {
  final period = budget.periodMonths <= 0 ? 1 : budget.periodMonths;
  final cutoff = through == null
      ? null
      : DateTime.utc(through.year, through.month, through.day + 1);
  final entries = rereadable(transactions);
  final shares = expenseShares(entries);
  final categories = budget.category == null
      ? null
      : expenseCategories(entries);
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
            (budget.category == null ||
                categories?[t]?.toLowerCase() ==
                    budget.category!.toLowerCase()),
      )
      .fold(0, (sum, t) => sum + (shares[t] ?? 0));
  return total < 0 ? 0 : total;
}
