/// Home sections the owner can reorder and hide, keyed by the names stored in
/// `AppController.homeOrder` and `hiddenSections`, in their default order.
const homeSectionTitles = <String, String>{
  'Accounts': 'My accounts',
  'Credit cards': 'Credit cards',
  'Loans': 'Loans',
  'Investments': 'Investments',
  'Quick actions': 'Quick actions',
  'Spending breakdown': 'Expenses structure',
  'Recent transactions': 'Last records overview',
  'Net worth': 'Balance Trend',
  'Upcoming planned payments': 'Upcoming Planned Payments',
  'Monthly summary': 'Cash flow',
};

/// Dashboard cards; kept for the titles the cards and settings already use.
final homeCardTitles = {
  for (final key in [
    'Spending breakdown',
    'Recent transactions',
    'Net worth',
    'Upcoming planned payments',
    'Monthly summary',
  ])
    key: homeSectionTitles[key]!,
};

/// The saved order with unknown keys dropped and new sections appended in
/// their default place, so an update never loses a section.
List<String> orderedHomeSections(List<String> saved) {
  final known = <String>[];
  for (final key in saved) {
    if (homeSectionTitles.containsKey(key) && !known.contains(key)) {
      known.add(key);
    }
  }
  final defaults = homeSectionTitles.keys.toList();
  for (final (i, key) in defaults.indexed) {
    if (known.contains(key)) continue;
    // Insert after the nearest earlier default that is already placed.
    var at = 0;
    for (var j = i - 1; j >= 0; j--) {
      final before = known.indexOf(defaults[j]);
      if (before >= 0) {
        at = before + 1;
        break;
      }
    }
    known.insert(at, key);
  }
  return known;
}
