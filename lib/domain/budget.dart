import 'ledger.dart';

/// A monthly category limit, in paise. Null category covers all spending.
class Budget {
  const Budget({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.limitPaise,
    this.category,
  }) : assert(limitPaise > 0);
  final String id, workspaceId, title;
  final String? category;
  final int limitPaise;
}

/// Transfers and income never consume a spending budget. Shared expenses use
/// the viewer's share, matching the existing monthly summary.
int budgetSpent(
  Budget budget,
  Iterable<LedgerTransaction> transactions,
  DateTime month,
) => transactions
    .where(
      (t) =>
          t.workspaceId == budget.workspaceId &&
          t.date.year == month.year &&
          t.date.month == month.month &&
          t.kind == TransactionKind.expense &&
          (budget.category == null ||
              t.category.toLowerCase() == budget.category!.toLowerCase()),
    )
    .fold(0, (sum, t) => sum + t.mySharePaise);
