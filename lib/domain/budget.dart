import 'ledger.dart';

/// A monthly category limit, in paise. Null category covers all spending.
class Budget {
  const Budget({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.limitPaise,
    this.category,
    this.periodMonths = 1,
  }) : assert(limitPaise > 0 && periodMonths > 0);
  final String id, workspaceId, title;
  final String? category;
  final int limitPaise, periodMonths;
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
  final entries = transactions.toList();
  final shares = expenseShares(entries);
  final categories = budget.category == null
      ? null
      : expenseCategories(entries);
  final total = entries
      .where(
        (t) =>
            t.workspaceId == budget.workspaceId &&
            t.date.year == month.year &&
            (t.date.month - 1) ~/ period == (month.month - 1) ~/ period &&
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
