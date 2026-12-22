import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/k_card.dart';
import '../../common/money_label.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';

/// The records behind one category's total in a month.
class CategoryRecordsScreen extends ConsumerWidget {
  const CategoryRecordsScreen({
    super.key,
    required this.category,
    required this.month,
  });
  final String category;
  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final records = app.transactions;
    final names = expenseCategories(records);
    final shares = expenseShares(records);
    final found = [
      for (final t in records)
        if (names[t] == category &&
            t.date.year == month.year &&
            t.date.month == month.month)
          t,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final total = found.fold<int>(0, (sum, t) => sum + (shares[t] ?? 0));
    return SubPage(
      title: category.isEmpty ? 'Other' : category,
      children: [
        Text(
          '${monthYear(month)}, ${found.length} '
          '${found.length == 1 ? 'record' : 'records'}',
          style: K.body,
        ),
        const SizedBox(height: K.s1),
        MoneyLabel(app.showBalance ? planAmount(total) : K.masked, style: K.h1),
        const SizedBox(height: K.s4),
        if (found.isEmpty)
          const EmptyState(
            title: 'No records left',
            message: 'They were moved to another category or deleted.',
          )
        else
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, t) in found.indexed)
                  TxRow(t, showDivider: i < found.length - 1),
              ],
            ),
          ),
      ],
    );
  }
}
