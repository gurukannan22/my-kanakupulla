import 'categories.dart';
import 'insights.dart';
import 'ledger.dart';
import 'planned_payment.dart';
import 'spent_for.dart';
import 'statistics_period.dart';

bool isPersonalReviewEntry(CashEntry entry) =>
    entry.record.workspaceId == 'me' &&
    entry.record.visibility == Visibility.private &&
    spentForKey(entry.spentFor) == 'me';

String mattersToMeKey(String category) => 'matters-to-me:$category';

Map<String, int> spendingToReview(
  Iterable<LedgerTransaction> records,
  DateTime today,
) {
  final totals = <String, int>{};
  final span = StatSpan(DateTime(today.year, today.month), today);
  for (final entry in cashEntries(records)) {
    final category = categoryInfo(entry.category);
    if (category == null ||
        !isPersonalReviewEntry(entry) ||
        !span.contains(entry.date) ||
        entry.expense == 0) {
      continue;
    }
    final optional =
        category.group == CategoryGroup.shopping ||
        category.group == CategoryGroup.fun ||
        const {
          'Dining out',
          'Food delivery',
          'Tea and snacks',
        }.contains(category.name);
    if (optional && spendingNeed(category.name) == SpendingNeed.want) {
      totals.update(
        category.name,
        (amount) => amount + entry.expense,
        ifAbsent: () => entry.expense,
      );
    }
  }
  totals.removeWhere((_, amount) => amount <= 0);
  return totals;
}

enum MoneyNextStep { debt, buffer, save }

MoneyNextStep? nextMoneyStep({
  required DateTime today,
  required Iterable<LedgerTransaction> records,
  required bool showBalance,
  required bool waitingForReview,
  required bool hasOpenGap,
  required bool missingDues,
  required int cashAfterDues,
  required int monthLeft,
  required bool Function() costlyDebt,
}) {
  const minimumSpare = 100000; // ₹1,000
  const smallBuffer = 500000; // ₹5,000
  if (!showBalance ||
      waitingForReview ||
      hasOpenGap ||
      missingDues ||
      cashAfterDues < minimumSpare ||
      monthLeft < minimumSpare) {
    return null;
  }
  final day = paymentDay(today);
  if (!records.any((t) {
    final age = day.difference(paymentDay(t.date.toLocal())).inDays;
    return age >= 0 && age <= 7;
  })) {
    return null;
  }
  if (costlyDebt()) return MoneyNextStep.debt;
  return cashAfterDues < smallBuffer
      ? MoneyNextStep.buffer
      : MoneyNextStep.save;
}
