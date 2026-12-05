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
/// the viewer's share, matching the existing monthly summary.
int budgetSpent(
  Budget budget,
  Iterable<LedgerTransaction> transactions,
  DateTime month,
) {
  final period = budget.periodMonths <= 0 ? 1 : budget.periodMonths;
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
            (budget.category == null ||
                categories?[t]?.toLowerCase() ==
                    budget.category!.toLowerCase()),
      )
      .fold(0, (sum, t) => sum + (shares[t] ?? 0));
  return total < 0 ? 0 : total;
}
