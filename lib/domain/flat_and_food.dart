import 'insights.dart';
import 'ledger.dart';
import 'list_split_engine.dart';
import 'lists.dart';
import 'spent_for.dart';
import 'statistics_period.dart';

/// Categories counted in "Living in the flat" (private book, own share only).
const flatCategories = <String>{
  'Rent',
  'Maintenance',
  'Electricity',
  'Utilities',
  'Drinking water',
  'Cooking gas',
  'House help',
};

const groceriesCategory = 'Groceries';
const eatingOutCategories = <String>{'Dining out', 'Food delivery'};

/// Whether [spentFor] counts as the owner's own / household spending
/// (`Me`, `Household`, or `Not set`). Money spent for someone else such as a
/// parent is excluded.
bool isOwnSpending(String? spentFor) {
  final key = spentForKey(spentFor);
  return key.isEmpty || key == 'me' || key == 'household';
}

bool _inCategories(String category, Set<String> allowed) {
  final key = category.trim().toLowerCase();
  return allowed.any((c) => c.toLowerCase() == key);
}

bool isFlatEntry(CashEntry entry) =>
    entry.record.workspaceId == 'me' &&
    entry.expense != 0 &&
    isOwnSpending(entry.spentFor) &&
    _inCategories(entry.category, flatCategories);

bool isGroceriesEntry(CashEntry entry) =>
    entry.record.workspaceId == 'me' &&
    entry.expense != 0 &&
    isOwnSpending(entry.spentFor) &&
    entry.category.trim().toLowerCase() == groceriesCategory.toLowerCase();

bool isEatingOutEntry(CashEntry entry) =>
    entry.record.workspaceId == 'me' &&
    entry.expense != 0 &&
    isOwnSpending(entry.spentFor) &&
    _inCategories(entry.category, eatingOutCategories);

/// Private-book "Living in the flat" and "Groceries for home vs eating out"
/// totals for one [StatSpan], using exact integer paise.
class FlatAndFoodSummary {
  const FlatAndFoodSummary({
    required this.flatPaise,
    required this.groceriesPaise,
    required this.eatingOutPaise,
    required this.flatCount,
    required this.groceriesCount,
    required this.eatingOutCount,
  });

  final int flatPaise, groceriesPaise, eatingOutPaise;
  final int flatCount, groceriesCount, eatingOutCount;

  bool get hasAny =>
      flatCount > 0 || groceriesCount > 0 || eatingOutCount > 0;
}

FlatAndFoodSummary flatAndFoodSummary(
  Iterable<CashEntry> entries,
  StatSpan span,
) {
  var flat = 0, groceries = 0, eatingOut = 0;
  var flatCount = 0, groceriesCount = 0, eatingOutCount = 0;
  for (final e in entries) {
    if (!span.contains(e.date) || e.expense == 0) continue;
    if (isFlatEntry(e)) {
      flat += e.expense;
      flatCount++;
    } else if (isGroceriesEntry(e)) {
      groceries += e.expense;
      groceriesCount++;
    } else if (isEatingOutEntry(e)) {
      eatingOut += e.expense;
      eatingOutCount++;
    }
  }
  return FlatAndFoodSummary(
    flatPaise: flat,
    groceriesPaise: groceries,
    eatingOutPaise: eatingOut,
    flatCount: flatCount,
    groceriesCount: groceriesCount,
    eatingOutCount: eatingOutCount,
  );
}

/// One informational row for a friend-paid, unsettled Split list share.
class RecordedShareGroup {
  const RecordedShareGroup({
    required this.month,
    required this.category,
    required this.amountPaise,
  });

  final DateTime month;
  final String category;
  final int amountPaise;
}

/// Informational breakdown of the owner's share on bills a friend paid that
/// have not yet been settled in [list]. Never added to ledger spending.
List<RecordedShareGroup> friendPaidUnsettledShares({
  required AppList list,
  required String? meMemberId,
  required Iterable<ListEntry> entries,
  required List<ListEntryShare> Function(String entryId) sharesForEntry,
  required Iterable<ListPayment> payments,
}) {
  if (list.isTogether || list.isSettled || meMemberId == null) {
    return const [];
  }
  final allEntries = entries.toList();
  final byId = {for (final e in allEntries) e.id: e};

  // Amount already repaid by me to each friend (FIFO against oldest bills).
  final repaidTo = <String, int>{};
  for (final p in payments) {
    if (p.fromMemberId == meMemberId) {
      repaidTo[p.toMemberId] = (repaidTo[p.toMemberId] ?? 0) + p.amountPaise;
    }
  }

  // Friend-paid entries linked to no personal transaction, oldest first.
  final friendEntries =
      [
        for (final e in allEntries)
          if (e.linkedTransactionId == null &&
              e.payerMemberId != null &&
              e.payerMemberId!.isNotEmpty &&
              e.payerMemberId != meMemberId)
            e,
      ]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate == 0 ? a.id.compareTo(b.id) : byDate;
      });

  // Net my share per friend-paid expense (refunds reduce the original bill).
  final netByEntry = <String, int>{};
  for (final e in friendEntries) {
    final myShare = sharesForEntry(e.id)
        .where((s) => s.memberId == meMemberId && s.included)
        .fold<int>(0, (sum, s) => sum + s.sharePaise);
    if (myShare <= 0) continue;
    if (e.isRefund) {
      final target = e.refundOfEntryId;
      if (target != null && byId.containsKey(target)) {
        netByEntry[target] = (netByEntry[target] ?? 0) - myShare;
      }
      continue;
    }
    netByEntry[e.id] = (netByEntry[e.id] ?? 0) + myShare;
  }

  final totals = <(DateTime, String), int>{};
  for (final e in friendEntries) {
    if (e.isRefund) continue;
    var owed = netByEntry[e.id] ?? 0;
    if (owed <= 0) continue;
    final friend = e.payerMemberId!;
    final credit = repaidTo[friend] ?? 0;
    if (credit > 0) {
      final applied = credit < owed ? credit : owed;
      owed -= applied;
      repaidTo[friend] = credit - applied;
    }
    if (owed <= 0) continue;
    final month = DateTime(e.date.year, e.date.month);
    final category = e.category.trim().isEmpty ? 'Other' : e.category.trim();
    totals[(month, category)] = (totals[(month, category)] ?? 0) + owed;
  }

  return [
    for (final MapEntry(key: (month, category), value: amount) in totals.entries)
      RecordedShareGroup(month: month, category: category, amountPaise: amount),
  ]..sort((a, b) {
    final byMonth = b.month.compareTo(a.month);
    if (byMonth != 0) return byMonth;
    final byAmount = b.amountPaise.compareTo(a.amountPaise);
    return byAmount != 0 ? byAmount : a.category.compareTo(b.category);
  });
}

/// Key stored in `hiddenSections` when the owner dismisses the Home food tip
/// for [date]'s month. Reuses `app_meta['hidden']` with no DB version change.
String foodTipHiddenKey(DateTime date) =>
    'food-tip:${date.year}-${date.month.toString().padLeft(2, '0')}';

/// Minimum amounts before comparing groceries with eating out on Home.
const _minEatingOutPaise = 50000; // ₹500
const _minEatingOutLeadPaise = 30000; // ₹300 higher than groceries
const _staleRecordDays = 7;

/// Returns this month's groceries vs eating out comparison when eating out is
/// clearly higher, or null when it should stay hidden.
({int groceriesPaise, int eatingOutPaise})? homeFoodTip({
  required Iterable<LedgerTransaction> transactions,
  required DateTime today,
  required bool showBalance,
  required bool together,
  required int waitingCaptures,
  required Set<String> hiddenSections,
}) {
  if (together || !showBalance || waitingCaptures > 0) return null;
  if (hiddenSections.contains(foodTipHiddenKey(today))) return null;

  final list = rereadable(transactions);
  if (list.isEmpty) return null;
  final day = localDay(today);
  final latest = list
      .map((t) => localDay(t.date))
      .where((d) => !d.isAfter(day))
      .fold<DateTime?>(
        null,
        (best, d) => best == null || d.isAfter(best) ? d : best,
      );
  if (latest == null || day.difference(latest).inDays > _staleRecordDays) {
    return null;
  }

  final span = StatSpan(DateTime(day.year, day.month), day);
  final summary = flatAndFoodSummary(cashEntries(list), span);
  if (summary.groceriesPaise <= 0 ||
      summary.eatingOutPaise < _minEatingOutPaise) {
    return null;
  }
  if (summary.eatingOutPaise < summary.groceriesPaise + _minEatingOutLeadPaise ||
      summary.eatingOutPaise * 2 < summary.groceriesPaise * 3) {
    return null;
  }
  return (
    groceriesPaise: summary.groceriesPaise,
    eatingOutPaise: summary.eatingOutPaise,
  );
}
