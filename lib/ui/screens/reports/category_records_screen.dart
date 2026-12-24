import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/record_label_chip.dart';
import '../../common/ledger_icons.dart';
import '../../common/header_block.dart';
import '../../common/day_band.dart';
import '../explore/app_features.dart';
import '../../../domain/insights.dart';
import '../../../domain/statistics_period.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';
import '../../common/page_tint.dart';

/// The records behind one category's or label's total.
class CategoryRecordsScreen extends ConsumerWidget implements TintedPage {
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
  Color pageTint(BuildContext context) => category.isEmpty
      ? AppFeature.statistics.color
      : deepTint(
          solidTone(byLabel ? labelTone(category) : categoryTone(category)),
        );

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
    final today = DateUtils.dateOnly(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(
          category.isNotEmpty
              ? category
              : byLabel
              ? 'No label'
              : 'Other',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          HeaderBlock(
            child: HeaderFigure(
              label:
                  '$when, ${found.length} '
                  '${found.length == 1 ? 'record' : 'records'}',
              figure: Text(
                app.showBalance ? planAmount(total) : K.masked,
                style: K.heroAmount,
              ),
            ),
          ),
          if (found.isEmpty)
            const Padding(
              padding: EdgeInsets.all(K.pad),
              child: EmptyState(
                title: 'No records left',
                message: 'They were moved to another category or deleted.',
              ),
            ),
          for (final (i, e) in found.indexed) ...[
            if (i == 0 || !DateUtils.isSameDay(found[i - 1].date, e.date))
              DayBand(label: dayHeader(DateUtils.dateOnly(e.date), today)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: K.pad),
              child: TxRow(e.record, showDate: false),
            ),
          ],
        ],
      ),
    );
  }
}
