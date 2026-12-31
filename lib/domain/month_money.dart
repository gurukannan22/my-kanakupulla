import 'dart:math' as math;

import 'ledger.dart';

/// Recorded uses of this month's income. Allocations are separate from spending.
typedef MonthMoney = ({
  int spent,
  int debtPaid,
  int invested,
  int saved,
  int left,
});

MonthMoney? monthMoney({
  required Iterable<LedgerTransaction> records,
  required DateTime today,
  required Set<String> cashAccounts,
  required Set<String> loanAccounts,
  required Set<String> investments,
  required String? Function(LedgerTransaction) goalDestination,
  required bool Function(LedgerTransaction) repaidBorrowing,
}) {
  final start = DateTime(today.year, today.month);
  final end = DateTime(today.year, today.month, today.day + 1);
  final month =
      records
          .where((t) => !t.date.isBefore(start) && t.date.isBefore(end))
          .toList()
        ..sort((a, b) {
          final byDate = a.date.compareTo(b.date);
          return byDate == 0 ? a.id.compareTo(b.id) : byDate;
        });
  if (month.isEmpty) return null;
  final expenses = expenseShares(records);
  final reserved = <String, int>{};
  var income = 0, spent = 0, debtPaid = 0, invested = 0;
  for (final record in month) {
    // It used none of this month's money.
    if (record.isOutside && record.kind != TransactionKind.transfer) continue;
    if (record.kind == TransactionKind.income) income += record.amountPaise;
    income += record.depositPayoutInterestPaise;
    spent += expenses[record] ?? 0;
    if (record.balanceAdjustmentPaise != null) continue;

    var cashOut = 0;
    for (final p in record.postings) {
      if (p.amountPaise >= 0 || !cashAccounts.contains(p.accountId)) continue;
      cashOut -= p.amountPaise;
      if (reserved[p.accountId] case final saved?) {
        reserved[p.accountId] = math.max(0, saved + p.amountPaise);
      }
    }
    if (cashOut == 0 || record.kind != TransactionKind.transfer) continue;
    if (repaidBorrowing(record)) {
      debtPaid += cashOut;
      continue;
    }
    final goal = goalDestination(record);
    for (final p in record.postings) {
      if (p.amountPaise <= 0) continue;
      final amount = math.min(cashOut, p.amountPaise);
      if (loanAccounts.contains(p.accountId)) {
        debtPaid += amount;
      } else if (investments.contains(p.accountId)) {
        invested += amount;
      } else if (p.accountId == goal && cashAccounts.contains(p.accountId)) {
        reserved.update(p.accountId, (v) => v + amount, ifAbsent: () => amount);
      } else {
        continue;
      }
      cashOut -= amount;
    }
  }
  final saved = reserved.values.fold(0, (sum, amount) => sum + amount);
  return (
    spent: spent,
    debtPaid: debtPaid,
    invested: invested,
    saved: saved,
    left: income - spent - debtPaid - invested - saved,
  );
}
