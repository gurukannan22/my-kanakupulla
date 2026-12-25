import 'list_split_engine.dart';
import 'lists.dart';
import 'statistics_period.dart';

/// Totals the household's recorded shares in the calendar month, including
/// archived lists and former members. Refunds reduce their own month's total.
({int spentPaise, bool incomplete, String? unlinkedListName})
togetherBudgetSpending({
  required DateTime month,
  required DateTime today,
  required String memberId,
  required String? partnerId,
  required Iterable<AppList> lists,
  required Iterable<ListMember> members,
  required Iterable<ListEntry> entries,
  required Iterable<ListEntryShare> shares,
}) {
  final splitLists = {
    for (final list in lists)
      if (list.isTogether && list.isSplit) list.id: list,
  };
  final through = localDay(today);
  final monthEntries = {
    for (final entry in entries)
      if (splitLists.containsKey(entry.listId) &&
          entry.date.year == month.year &&
          entry.date.month == month.month &&
          !localDay(entry.date).isAfter(through))
        entry.id: entry,
  };
  if (monthEntries.isEmpty) {
    return (spentPaise: 0, incomplete: false, unlinkedListName: null);
  }

  String? accountOf(ListMember member) =>
      member.accountUserId ?? (member.isMe ? memberId : null);
  final linkedPartnerId = partnerId == 'partner' ? null : partnerId;

  final membersById = {
    for (final member in members) (member.listId, member.id): member,
  };
  final accountsByList = <String, Set<String>>{};
  for (final member in membersById.values) {
    final account = accountOf(member);
    if (!member.isKitty && account != null) {
      accountsByList.putIfAbsent(member.listId, () => {}).add(account);
    }
  }
  var spentPaise = 0;
  var incomplete = false;
  final unlinkedLists = <String>{};
  for (final share in shares) {
    final entry = monthEntries[share.entryId];
    if (entry == null || !share.included || share.sharePaise == 0) continue;
    final member = membersById[(entry.listId, share.memberId)];
    if (member == null || member.isKitty) {
      incomplete = true;
    } else {
      final account = accountOf(member);
      final accounts = accountsByList[entry.listId];
      if (account != null &&
          (account == memberId || account == linkedPartnerId)) {
        spentPaise += entry.isRefund ? -share.sharePaise : share.sharePaise;
      } else if (account == null &&
          (accounts == null ||
              linkedPartnerId == null ||
              !accounts.contains(memberId) ||
              !accounts.contains(linkedPartnerId))) {
        incomplete = true;
        unlinkedLists.add(entry.listId);
      }
    }
  }
  final listId = (unlinkedLists.toList()..sort()).firstOrNull;
  return (
    spentPaise: spentPaise,
    incomplete: incomplete,
    unlinkedListName: splitLists[listId]?.name,
  );
}
