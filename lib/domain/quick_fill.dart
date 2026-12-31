import 'ledger.dart';
import 'name_search.dart';
import 'record_tags.dart';

/// An expense the owner keeps adding, filled in the way it was last time.
typedef UsualExpense = ({
  String title,
  String category,
  int amountPaise,
  String accountId,
  int times,
});

/// Labels worth offering first: those used with [category], then the ones used
/// most, then the newest, then the owner's labels no record uses yet. Labels
/// hidden in [tags] are left out.
List<String> labelSuggestions(
  Iterable<LedgerTransaction> history, {
  String category = '',
  Iterable<String> chosen = const [],
  RecordTags? tags,
  int? limit,
}) {
  final skip = {for (final l in chosen) l.trim().toLowerCase()};
  final here = category.trim().toLowerCase();
  final found = <String, ({String name, int near, int times, DateTime last})>{};
  for (final t in history) {
    final near = here.isNotEmpty && t.category.trim().toLowerCase() == here;
    for (final raw in t.labels) {
      final name = raw.trim();
      final key = name.toLowerCase();
      if (name.isEmpty || skip.contains(key)) continue;
      if (tags?.hidesLabel(name) ?? false) continue;
      final seen = found[key];
      final newer = seen == null || t.date.isAfter(seen.last);
      found[key] = (
        name: newer ? name : seen.name,
        near: (seen?.near ?? 0) + (near ? 1 : 0),
        times: (seen?.times ?? 0) + 1,
        last: newer ? t.date : seen.last,
      );
    }
  }
  final ranked = found.values.toList()
    ..sort((a, b) {
      if (a.near != b.near) return b.near.compareTo(a.near);
      if (a.times != b.times) return b.times.compareTo(a.times);
      final last = b.last.compareTo(a.last);
      return last != 0 ? last : a.name.compareTo(b.name);
    });
  final names = [
    for (final l in ranked) l.name,
    if (tags != null)
      for (final name in tags.ownNames(TagKind.label))
        if (!found.containsKey(tagKey(name)) &&
            !skip.contains(tagKey(name)) &&
            !tags.hidesLabel(name))
          name,
  ];
  return names.take(limit ?? names.length).toList();
}

/// Everyday expenses added at least three times in the last 60 days.
///
/// Splits, refunds, foreign amounts and records tied to a list or debt are left
/// out, because repeating them needs more than a title and an amount.
List<UsualExpense> usualExpenses(
  Iterable<LedgerTransaction> history, {
  required DateTime now,
  Set<String>? accounts,
  Set<String> skipTitles = const {},
  int limit = 4,
}) {
  final since = now.subtract(const Duration(days: 60));
  final skip = {for (final t in skipTitles) t.trim().toLowerCase()};
  final groups = <String, List<LedgerTransaction>>{};
  for (final t in history) {
    if (t.kind != TransactionKind.expense ||
        t.split != null ||
        t.refundOf != null ||
        t.foreignAmount != null ||
        t.linkedListId != null ||
        t.date.isBefore(since) ||
        t.date.isAfter(now)) {
      continue;
    }
    final key = t.title.trim().toLowerCase();
    if (key.isEmpty || skip.contains(key)) continue;
    groups.putIfAbsent(key, () => []).add(t);
  }
  final usual = <UsualExpense>[];
  for (final records in groups.values) {
    if (records.length < 3) continue;
    final last = records.reduce((a, b) => b.date.isBefore(a.date) ? a : b);
    final paid = last.postings.where((p) => p.amountPaise < 0).toList();
    if (paid.length != 1) continue;
    final account = paid.single.accountId;
    if (accounts != null && !accounts.contains(account)) continue;
    usual.add((
      title: last.title.trim(),
      category: last.category,
      amountPaise: -paid.single.amountPaise,
      accountId: account,
      times: records.length,
    ));
  }
  usual.sort((a, b) {
    final times = b.times.compareTo(a.times);
    return times != 0 ? times : a.title.compareTo(b.title);
  });
  return usual.take(limit).toList();
}

/// Notes already used on records of this [kind] that answer what is typed,
/// newest first. Notes the app filled in from the category are left out.
List<String> noteSuggestions(
  Iterable<LedgerTransaction> history,
  String typed, {
  required TransactionKind kind,
  int limit = 4,
}) {
  if (typed.trim().isEmpty) return const [];
  final used = [
    for (final t in history)
      if (t.kind == kind &&
          t.balanceAdjustmentPaise == null &&
          t.note.isNotEmpty)
        t,
  ]..sort((a, b) => b.date.compareTo(a.date));
  return [
    for (final t in matchNames(
      used,
      typed,
      nameOf: (t) => t.note,
      limit: limit,
    ))
      t.note,
  ];
}

/// Everyone paid or received from before, newest first and each name once.
List<String> usedPayees(Iterable<LedgerTransaction> history) {
  final named = [
    for (final t in history)
      if (t.payeeName.isNotEmpty) t,
  ]..sort((a, b) => b.date.compareTo(a.date));
  final seen = <String>{};
  return [
    for (final t in named)
      if (seen.add(t.payeeName.toLowerCase())) t.payeeName,
  ];
}
