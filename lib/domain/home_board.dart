import 'budget.dart';
import 'dues.dart';
import 'ledger.dart';
import 'lists.dart';
import 'money.dart';

/// Which home screen widget. The names are also in `AppWidgets.kt`.
enum HomeWidget { add, left, due, shopping }

/// What a tap on a widget opens, and the category or list it was about.
enum WidgetPage { expense, income, category, repeat, budgets, dues, shopping }

typedef WidgetRequest = ({WidgetPage page, String value});

/// An item ticked or cleared on the shopping widget while the app was closed.
typedef WidgetTick = ({String list, String item, bool ticked});

/// Rows kept for a tall widget. A short one shows fewer.
const boardRows = 8;

/// Everything the home screen widgets draw. With [amounts] off, no amount is
/// put in it, so none is ever kept where a widget could show it.
Map<String, Object?> homeBoard({
  required DateTime now,
  required bool amounts,
  required List<String> categories,
  required LedgerTransaction? repeat,
  required Iterable<Budget> budgets,
  required Iterable<LedgerTransaction> records,
  required Iterable<Due> dues,
  required Iterable<AppList> lists,
  required List<ListItem> Function(String listId) itemsOf,
}) => {
  'categories': categories.take(4).toList(),
  'repeat': repeat == null
      ? null
      : repeat.title.trim().isEmpty
      ? repeat.category
      : repeat.title.trim(),
  'budget': _budget(now, amounts, budgets, records),
  'dues': [
    for (final due in dues.take(boardRows))
      {
        'title': due.card?.name ?? due.pledge?.title ?? due.plan!.title,
        'date': budgetDay(due.date.toLocal()),
        if (amounts && (due.amount ?? 0) > 0)
          'amount': '${due.estimated ? 'Est. ' : ''}${money(due.amount!)}',
      },
  ],
  'shopping': _shopping(lists, itemsOf),
};

/// This month's budgets together, without counting spending twice.
Map<String, Object?>? _budget(
  DateTime now,
  bool amounts,
  Iterable<Budget> budgets,
  Iterable<LedgerTransaction> records,
) {
  final monthly = budgetsForTotal([
    for (final b in budgets)
      if (!b.oneTime && b.periodMonths == 1) b,
  ]);
  if (monthly.isEmpty) return null;
  final limit = monthly.fold(0, (sum, b) => sum + b.limitPaise);
  final spent = monthly.fold(
    0,
    (sum, b) =>
        sum + budgetSpent(b, records, now, through: now, budgets: budgets),
  );
  return {
    'used': spent * 100 ~/ limit,
    'over': spent > limit,
    'until': budgetDay(DateTime(now.year, now.month + 1, 0)),
    if (amounts) 'left': limit - spent,
  };
}

/// The shopping list used last.
Map<String, Object?>? _shopping(
  Iterable<AppList> lists,
  List<ListItem> Function(String listId) itemsOf,
) {
  final open = [
    for (final list in lists)
      if (list.isShopping && list.status == ListStatus.active) list,
  ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  if (open.isEmpty) return null;
  final list = open.first;
  return {
    'id': list.id,
    'name': list.name,
    'items': [
      for (final item in itemsOf(list.id))
        if (item.state != ShoppingItemState.notFound)
          {
            'id': item.id,
            'name': item.name,
            'ticked': item.state == ShoppingItemState.picked,
          },
    ],
  };
}
