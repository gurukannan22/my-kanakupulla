import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/record_label_chip.dart';
import '../../common/ledger_icons.dart';
import '../../common/header_block.dart';
import '../../common/day_band.dart';
import '../explore/app_features.dart';
import '../../../domain/flat_and_food.dart';
import '../../../domain/insights.dart';
import '../../../domain/money_review.dart';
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
    this.by = StatGroup.category,
    this.title,
    this.categories,
    this.ownOnly = false,
    this.reviewOnly = false,
  });

  /// The category, label or payee, as [by] says. Empty stands for none.
  final String category;
  final StatSpan span;

  /// [span] in words.
  final String when;
  final Set<String>? accounts;
  final bool income;
  final StatGroup by;

  /// Optional override for grouped views such as "Living in the flat".
  final String? title;
  final Set<String>? categories;
  final bool ownOnly;
  final bool reviewOnly;

  @override
  Color pageTint(BuildContext context) =>
      categories != null ||
          category.isEmpty ||
          by == StatGroup.payee ||
          by == StatGroup.recipient
      ? AppFeature.statistics.color
      : deepTint(
          solidTone(
            by == StatGroup.label
                ? labelTone(category)
                : categoryTone(category),
          ),
        );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    int value(CashEntry e) => income ? e.income : e.expense;
    final all = cashEntries(app.transactions, accounts: accounts);
    final found =
        (categories == null
              ? entriesOf(all, span, category, income: income, by: by)
              : [
                  for (final e in all)
                    if (value(e) != 0 &&
                        span.contains(e.date) &&
                        (!ownOnly || isOwnSpending(e.spentFor)) &&
                        (!reviewOnly || isPersonalReviewEntry(e)) &&
                        categories!.any(
                          (c) =>
                              c.toLowerCase() ==
                              e.category.trim().toLowerCase(),
                        ))
                      e,
                ])
          ..sort((a, b) => b.date.compareTo(a.date));
    final total = found.fold<int>(0, (sum, e) => sum + value(e));
    final today = DateUtils.dateOnly(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(title ?? (category.isEmpty ? by.none : category)),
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
