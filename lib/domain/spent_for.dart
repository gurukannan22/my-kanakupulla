import 'ledger.dart';
import 'planner.dart';

/// Built-in "For" values on private expenses and plans.
const spentForMe = 'Me';
const spentForHousehold = 'Household';
const spentForUnset = 'Not set';

/// Maximum characters stored for a custom "For" name.
const spentForNameLimit = 40;

String spentForKey(String? value) => value?.trim().toLowerCase() ?? '';

/// Cleans a saved or typed "For" value. Blank values become null (Not set).
/// Built-in names keep their canonical casing.
String? normalizeSpentFor(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final key = trimmed.toLowerCase();
  if (key == 'me') return spentForMe;
  if (key == 'household') return spentForHousehold;
  final limited = trimmed.runes.length > spentForNameLimit
      ? String.fromCharCodes(trimmed.runes.take(spentForNameLimit)).trim()
      : trimmed;
  return limited.isEmpty ? null : limited;
}

/// All selectable "For" choices: Me, Household, then unique custom names A-Z.
List<String> spentForChoices({
  Iterable<String> saved = const [],
  Iterable<LedgerTransaction> transactions = const [],
  Iterable<PlannerItem> items = const [],
}) {
  final custom = <String, String>{};
  void add(String? raw) {
    final clean = normalizeSpentFor(raw);
    if (clean == null) return;
    final key = spentForKey(clean);
    if (key == 'me' || key == 'household') return;
    custom.putIfAbsent(key, () => clean);
  }

  for (final name in saved) {
    add(name);
  }
  for (final t in transactions) {
    if (t.workspaceId == 'me' && t.visibility == Visibility.private) {
      add(t.spentFor);
    }
  }
  for (final i in items) {
    if (i.workspace == 'me') add(i.spentFor);
  }
  final sorted = custom.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return [
    spentForMe,
    spentForHousehold,
    for (final e in sorted) e.value,
  ];
}

/// Whether the private book has ever used a "For" value other than Me.
bool hasOtherSpentFor(
  Iterable<LedgerTransaction> transactions,
  Iterable<PlannerItem> items,
) {
  bool isOther(String? value) {
    final clean = normalizeSpentFor(value);
    return clean != null && spentForKey(clean) != 'me';
  }

  for (final t in transactions) {
    if (t.workspaceId == 'me' &&
        t.visibility == Visibility.private &&
        isOther(t.spentFor)) {
      return true;
    }
  }
  for (final i in items) {
    if (i.workspace == 'me' && isOther(i.spentFor)) return true;
  }
  return false;
}
