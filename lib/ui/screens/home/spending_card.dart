import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/statistics_period.dart';
import '../../common/book_scope.dart';
import '../../common/category_circle.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/ledger_icons.dart';
import '../../common/money_label.dart';
import '../../common/row_inset.dart';
import '../../theme.dart';

/// Where this month's money went: one bar split by category, then a row for
/// each.
class SpendingCard extends ConsumerWidget {
  const SpendingCard({super.key, this.most});

  /// Rows to show; every category when null.
  final int? most;

  /// Slices beyond this share the last one, so each stays wide enough to see.
  static const _slices = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final transactions = app.transactions;
    final month = app.month;
    final now = DateTime.now();
    final today = localDay(now);
    final shares = expenseShares(transactions);
    final categories = expenseCategories(transactions);
    final byCategory = <String, int>{};
    for (final t in transactions) {
      if (t.kind != TransactionKind.expense) continue;
      final day = localDay(t.date);
      if (day.isAfter(today) ||
          day.year != month.year ||
          day.month != month.month) {
        continue;
      }
      byCategory.update(
        categories[t]!,
        (v) => v + (shares[t] ?? 0),
        ifAbsent: () => (shares[t] ?? 0),
      );
    }
    if (byCategory.isEmpty) {
      return const EmptyState(
        title: 'Nothing spent yet',
        message: 'Expenses you add this month will show up here.',
      );
    }
    final net = byCategory.values.fold<int>(0, (sum, amount) => sum + amount);
    final entries = byCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (sum, e) => sum + e.value);
    // A running month is compared with the same days of the month before.
    final period = StatPeriod(
      StatRange.month,
      now.year == month.year && now.month == month.month
          ? now
          : DateTime(month.year, month.month + 1, 0),
    );
    int spentIn(StatSpan span) => transactions
        .where(
          (t) =>
              t.kind == TransactionKind.expense &&
              !localDay(t.date).isAfter(today) &&
              span.contains(t.date),
        )
        .fold<int>(0, (sum, t) => sum + (shares[t] ?? 0));
    final prevTotal = spentIn(period.previous);
    final change = month.isAfter(today) || !app.showBalance || prevTotal <= 0
        ? null
        : ((spentIn(period.span) - prevTotal) * 100 / prevTotal).round();
    final rows = most == null ? entries : entries.take(most!).toList();
    final inset = RowInset.of(context);
    Widget padded(Widget child) => Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: child,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        padded(
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SnappySwitcher(
              child: MoneyLabel(
                [
                  '${app.showBalance ? money(net) : K.masked} this month',
                  if (change != null)
                    '${change > 0
                        ? '+'
                        : change < 0
                        ? '−'
                        : ''}${change.abs()}% vs ${_days(period.previous)}',
                ].join(' · '),
                key: ValueKey((app.showBalance, net)),
                style: K.small,
              ),
            ),
          ),
        ),
        const SizedBox(height: K.s3),
        if (entries.isEmpty)
          padded(
            Text(
              net < 0
                  ? 'Refunds exceeded spending this month.'
                  : 'No net spending to chart this month.',
              style: K.small,
            ),
          )
        else ...[
          padded(_SplitBar(entries, total: total, slices: _slices)),
          const SizedBox(height: K.s2),
          for (final e in rows)
            _CategoryLine(
              e.key,
              amount: app.showBalance ? money(e.value) : null,
              percent: (e.value * 100 / total).round(),
            ),
          if (net != total) ...[
            const SizedBox(height: K.s2),
            padded(
              Text(
                'Refunds reduce the total. Only categories with net spending are shown.',
                style: K.small,
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// "last month", or its first days such as "1–24 Nov".
String _days(StatSpan span) =>
    span.last.day == DateTime(span.last.year, span.last.month + 1, 0).day
    ? 'last month'
    : span.last.day == 1
    ? '1 ${monthShort(span.last.month)}'
    : '1–${span.last.day} ${monthShort(span.last.month)}';

class _SplitBar extends StatelessWidget {
  const _SplitBar(this.entries, {required this.total, required this.slices});
  final List<MapEntry<String, int>> entries;
  final int total, slices;

  @override
  Widget build(BuildContext context) {
    final shown = entries.take(slices).toList();
    final rest = entries.skip(slices).fold<int>(0, (s, e) => s + e.value);
    final parts = [
      for (final e in shown) (solidTone(categoryTone(e.key)), e.value),
      if (rest > 0) (K.muted, rest),
    ];
    return ExcludeSemantics(
      child: SizedBox(
        height: 16,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (color, value)) in parts.indexed) ...[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                // A sliver at least two hundredths wide.
                flex: (value * 1000 ~/ total).clamp(20, 1000),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(K.rXs),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryLine extends StatelessWidget {
  const _CategoryLine(this.category, {this.amount, required this.percent});
  final String category;

  /// Null while amounts are hidden.
  final String? amount;
  final int percent;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: RowInset.of(context),
        vertical: K.s2,
      ),
      child: Row(
        children: [
          CategoryCircle(category),
          const SizedBox(width: 14),
          Expanded(
            child: Text(category.isEmpty ? 'Other' : category, style: K.title),
          ),
          const SizedBox(width: K.s3),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (amount != null)
                Text(
                  amount!,
                  style: K.amount.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              Text('$percent%', style: K.small),
            ],
          ),
        ],
      ),
    ),
  );
}
