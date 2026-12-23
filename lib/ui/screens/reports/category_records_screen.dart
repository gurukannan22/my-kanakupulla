import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/insights.dart';
import '../../../domain/statistics_period.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/k_card.dart';
import '../../common/money_label.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';

/// The records behind one category's or label's total.
class CategoryRecordsScreen extends ConsumerWidget {
  const CategoryRecordsScreen({
    super.key,
    required this.category,
    required this.span,
    required this.when,
    this.accounts,
    this.income = false,
    this.byLabel = false,
  });

  /// A category, or a label when [byLabel]. Empty stands for none.
  final String category;
  final StatSpan span;

  /// [span] in words.
  final String when;
  final Set<String>? accounts;
  final bool income, byLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    int value(CashEntry e) => income ? e.income : e.expense;
    bool matches(CashEntry e) => !byLabel
        ? e.category.trim() == category
        : category.isEmpty
        ? e.record.labels.isEmpty
        : e.record.labels.contains(category);
    final found = [
      for (final e in cashEntries(app.transactions, accounts: accounts))
        if (value(e) != 0 && span.contains(e.date) && matches(e)) e,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final total = found.fold<int>(0, (sum, e) => sum + value(e));
    return SubPage(
      title: category.isNotEmpty
          ? category
          : byLabel
          ? 'No label'
          : 'Other',
      children: [
        Text(
          '$when, ${found.length} '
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
                for (final (i, e) in found.indexed)
                  TxRow(e.record, showDivider: i < found.length - 1),
              ],
            ),
          ),
      ],
    );
  }
}
