import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/dues.dart';
import '../../../domain/flat_and_food.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money_review.dart';
import '../../../domain/statistics_period.dart';
import '../../common/book_scope.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../common/undo_snack.dart';
import '../../theme.dart';
import '../debt_plan/debt_plan_screen.dart';
import '../goals/goals_screen.dart';
import '../reports/category_records_screen.dart';
import '../reports/reports_screen.dart';

class MoneyReviewRow extends ConsumerWidget {
  const MoneyReviewRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    if (app.together || !app.showBalance) return const SizedBox.shrink();
    final today = DateUtils.dateOnly(DateTime.now());
    final records = app.transactions;
    final review = spendingToReview(records, today);
    final hasReview =
        review.isNotEmpty ||
        app.hiddenSections.any((key) => key.startsWith('matters-to-me:'));
    final gap = app.openBalanceGap != null;
    final waiting =
        app.capturesToReview.isNotEmpty || app.pendingReviewCount > 0;
    final payday = app.moneyTillPayday(today);
    final missing =
        (payday?.missing.isNotEmpty ?? false) ||
        app.activeAccounts.any(
          (a) => a.icon == 'card' && a.cardDetails?.paymentDue == null,
        );
    final month = app.personalMonthMoney(today);
    final cash =
        payday?.left ??
        netWorth(app.bankAndCashAccounts, recordsToday(records));
    final spare = cash - (month?.saved ?? 0);
    final step = nextMoneyStep(
      today: today,
      records: records,
      showBalance: app.showBalance,
      waitingForReview: waiting,
      hasOpenGap: gap,
      missingDues: missing,
      cashAfterDues: spare,
      monthLeft: math.min(month?.left ?? 0, spare),
      costlyDebt: () => app.hasCostlyDebt(today),
    );
    final foodKept =
        app.hiddenSections.contains(mattersToMeKey('Dining out')) ||
        app.hiddenSections.contains(mattersToMeKey('Food delivery'));
    final food =
        step != null || gap || waiting || missing || spare < 100000 || foodKept
        ? null
        : homeFoodTip(
            transactions: records,
            today: today,
            showBalance: true,
            together: false,
            waitingCaptures: 0,
            hiddenSections: app.hiddenSections,
          );
    if (!hasReview && step == null && food == null) {
      return const SizedBox.shrink();
    }
    void openReview() => pushPage(context, const SpendingReviewScreen());
    final title = switch (step) {
      MoneyNextStep.debt => 'Review costly debt',
      MoneyNextStep.buffer => 'Keep a small cash buffer',
      MoneyNextStep.save => 'Save or invest for a goal',
      null =>
        food == null
            ? 'Spending to review'
            : 'Eating out ${money(food.eatingOutPaise)} vs ${money(food.groceriesPaise)} groceries this month.',
    };
    return MenuRow(
      icon: Icons.account_balance_wallet_outlined,
      title: title,
      onTap: switch (step) {
        MoneyNextStep.debt => () => pushPage(context, const DebtPlanScreen()),
        MoneyNextStep.buffer ||
        MoneyNextStep.save => () => pushPage(context, const GoalsScreen()),
        null =>
          food == null
              ? openReview
              : () => pushPage(context, const ReportsScreen()),
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasReview && (step != null || food != null))
            IconButton(
              tooltip: 'Spending to review',
              onPressed: openReview,
              icon: const Icon(Icons.receipt_long_outlined),
            ),
          if (food != null)
            IconButton(
              tooltip: 'Hide tip for this month',
              onPressed: () => app.setHidden(foodTipHiddenKey(today), true),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }
}

class SpendingReviewScreen extends ConsumerWidget {
  const SpendingReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    final totals = app.together || !app.showBalance
        ? <String, int>{}
        : spendingToReview(app.transactions, today);
    final kept = [
      if (!app.together && app.showBalance)
        for (final key in app.hiddenSections)
          if (key.startsWith('matters-to-me:'))
            key.substring('matters-to-me:'.length),
    ]..sort();
    final rows = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return SubPage(
      title: 'Spending to review',
      children: [
        for (final row in rows)
          if (!kept.contains(row.key))
            MenuRow(
              icon: Icons.receipt_long_outlined,
              title: row.key,
              subtitle: money(row.value),
              onTap: () => pushPage(
                context,
                CategoryRecordsScreen(
                  category: row.key,
                  categories: {row.key},
                  reviewOnly: true,
                  span: StatSpan(DateTime(today.year, today.month), today),
                  when: 'This month',
                ),
              ),
              trailing: IconButton(
                tooltip: 'Matters to me · ${row.key}',
                icon: const Icon(Icons.favorite_border),
                onPressed: () {
                  final key = mattersToMeKey(row.key);
                  app.setHidden(key, true);
                  showUndo(
                    ScaffoldMessenger.of(context),
                    'Kept out of review',
                    () => app.setHidden(key, false),
                  );
                },
              ),
            ),
        if (kept.isNotEmpty) const SectionTitle('Matters to me'),
        for (final name in kept)
          MenuRow(
            icon: Icons.favorite_outline,
            title: name,
            trailing: TextButton(
              onPressed: () => app.setHidden(mattersToMeKey(name), false),
              child: const Text('Review again'),
            ),
          ),
      ],
    );
  }
}
