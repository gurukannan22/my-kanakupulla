import 'package:flutter/material.dart';

import '../../domain/budget.dart';
import '../screens/explore/app_features.dart';
import '../theme.dart';
import 'category_circle.dart';
import 'full_date.dart';
import 'k_progress.dart';
import 'page_tint.dart';
import 'press_scale.dart';
import 'row_inset.dart';
import 'adaptive_pair.dart';

/// One budget: what it covers, how much is left and a meter.
class BudgetLine extends StatelessWidget {
  const BudgetLine({
    super.key,
    required this.budget,
    required this.spent,
    required this.hidden,
    this.notSetSpent = 0,
    this.onTap,
  });
  final Budget budget;
  final int spent;
  final int notSetSpent;
  final bool hidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final limit = budget.limitPaise;
    final status = budgetStatus(spent, limit);
    final over = status == BudgetStatus.over;
    final large = AdaptivePair.isLarge(context);
    final percent = (spent * 100 / limit).round();
    final color = deepTint(AppFeature.budgets.color);
    final row = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: RowInset.of(context),
        vertical: K.s2 + 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CategoryCircle(
                budget.category ?? '',
                icon: budget.category == null
                    ? Icons.account_balance_wallet_rounded
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: AdaptivePair(
                  primary: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(budget.title, style: K.title),
                      Text(
                        hidden
                            ? 'Amounts hidden'
                            : '${money(spent)} of ${money(limit)}',
                        style: K.small,
                      ),
                      if (budget.oneTime)
                        Text(budgetRange(budget), style: K.small),
                    ],
                  ),
                  secondary: hidden
                      ? const SizedBox.shrink()
                      : Column(
                          crossAxisAlignment: large
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.end,
                          children: [
                            Text(
                              over
                                  ? 'Over by ${money(spent - limit)}'
                                  : '${money(limit - spent)} left',
                              textAlign: large
                                  ? TextAlign.start
                                  : TextAlign.end,
                              style: K.bodyStrong.copyWith(
                                color: over ? K.destructive : K.text,
                              ),
                            ),
                            Text(
                              status == BudgetStatus.close
                                  ? '$percent%, close'
                                  : '$percent%',
                              style: K.small,
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
          if (!hidden) ...[
            const SizedBox(height: 10),
            Semantics(
              label: 'Budget used',
              child: KProgress(
                spent / limit,
                fill: over ? K.destructive : K.pick(paleTint(color), color),
              ),
            ),
            if (!budget.everyone && notSetSpent > 0) ...[
              const SizedBox(height: K.s1),
              Text(
                'Not set: ${money(notSetSpent)} (not counted)',
                style: K.small,
              ),
            ],
          ],
        ],
      ),
    );
    if (onTap == null) return Semantics(container: true, child: row);
    return Semantics(
      button: true,
      hint: 'Edit budget',
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rSm),
        onTap: onTap,
        child: row,
      ),
    );
  }
}

/// "1 Dec – 7 Dec 2026" style label for a one-time budget's dates.
String budgetRange(Budget budget) {
  final a = budget.startDate!, b = budget.endDate!;
  final left = a.year == b.year ? dayMonth(a) : fullDate(a);
  return '$left – ${fullDate(b)}';
}
