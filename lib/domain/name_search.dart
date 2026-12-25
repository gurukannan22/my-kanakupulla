/// How well [name] answers what is being typed: 0 when it starts with it, 1
/// when one of its words does, null when neither.
int? nameMatch(String name, String typed) {
  final query = typed.trim().toLowerCase();
  final words = name.trim().toLowerCase();
  if (query.isEmpty || words.isEmpty) return null;
  if (words.startsWith(query)) return 0;
  return words.split(RegExp(r'[\s,./()&-]+')).any((w) => w.startsWith(query))
      ? 1
      : null;
}

/// The [items] whose name answers [typed], best first and otherwise in the
/// order given. Each name shows once, and never one that is already typed in
/// full or in [skip].
List<T> matchNames<T>(
  Iterable<T> items,
  String typed, {
  required String Function(T) nameOf,
  bool Function(T)? also,
  Iterable<String> skip = const [],
  int limit = 4,
}) {
  final query = typed.trim().toLowerCase();
  if (query.isEmpty) return const [];
  final seen = {query, for (final name in skip) name.trim().toLowerCase()};
  final starts = <T>[], words = <T>[];
  for (final item in items) {
    final name = nameOf(item);
    final match =
        nameMatch(name, query) ?? (also?.call(item) ?? false ? 1 : null);
    if (match == null || !seen.add(name.trim().toLowerCase())) continue;
    (match == 0 ? starts : words).add(item);
  }
  return [...starts, ...words].take(limit).toList();
}
