import 'package:flutter/material.dart';

import '../explore/app_features.dart';
import '../../common/page_tint.dart';
import '../../common/add_action.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/budget.dart';
import '../../common/book_scope.dart';
import '../../theme.dart';
import '../../common/animated_money.dart';
import '../../common/budget_line.dart';
import '../../common/detail_row.dart';
import '../../common/empty_state.dart';
import '../../common/header_block.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import '../../common/segmented.dart';
import '../../common/sub_page.dart';

import '../budget_editor/budget_editor.dart';
import '../month_plan/month_plan_screen.dart';

class BudgetsScreen extends ConsumerStatefulWidget implements TintedPage {
  const BudgetsScreen({super.key});
  @override
  Color pageTint(BuildContext context) => AppFeature.budgets.color;

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends ConsumerState<BudgetsScreen> {
  static const _periodLabels = {1: 'Monthly', 3: 'Quarterly', 12: 'Yearly'};

  /// Tab key for budgets that cover one date range and do not repeat.
  static const _oneTime = 0;
  int _offset = 0;
  int _period = 1;
  bool _byUsage = false;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final periods = {
      ..._periodLabels,
      for (final budget in app.budgets)
        if (!budget.oneTime && !_periodLabels.containsKey(budget.periodMonths))
          budget.periodMonths: '${budget.periodMonths} months',
      _oneTime: 'One-time',
    };
    final period = periods.containsKey(_period) ? _period : 1;
    final oneTime = period == _oneTime;
    final today = DateUtils.dateOnly(DateTime.now());
    final budgets = app.budgets
        .where(
          (b) => oneTime ? b.oneTime : !b.oneTime && b.periodMonths == period,
        )
        .toList();
    late final DateTime month, end;
    if (oneTime) {
      // One-time budgets each have their own dates; the status card spans
      // from the earliest start to the latest end.
      month = budgets.isEmpty
          ? today
          : budgets
                .map((b) => b.startDate!)
                .reduce((a, b) => a.isBefore(b) ? a : b);
      end = budgets.isEmpty
          ? today
          : budgets
                .map((b) => b.endDate!)
                .reduce((a, b) => a.isAfter(b) ? a : b);
    } else {
      final currentStart = (app.month.month - 1) ~/ period * period + 1;
      month = DateTime(app.month.year, currentStart + _offset * period);
      end = DateTime(month.year, month.month + period, 0);
    }
    final periodTitle = _offset == 0
        ? switch (period) {
            1 => 'This month',
            3 => 'This quarter',
            12 => 'This year',
            _ => 'This period',
          }
        : switch (period) {
            1 => monthYear(month),
            12 => month.year.toString(),
            _ => '${monthYear(month)} – ${monthYear(end)}',
          };
    final transactions = app.transactions;
    final spentOf = {
      for (final b in budgets)
        b.id: budgetSpent(
          b,
          transactions,
          month,
          through: today,
          budgets: app.budgets,
        ),
    };
    final notSetOf = {
      for (final b in budgets)
        b.id: budgetNotSetSpent(
          b,
          transactions,
          month,
          through: today,
          budgets: app.budgets,
        ),
    };
    if (_byUsage) {
      budgets.sort(
        (a, b) => (spentOf[b.id]! / b.limitPaise).compareTo(
          spentOf[a.id]! / a.limitPaise,
        ),
      );
    }
    final asOf = today.isBefore(month)
        ? month
        : today.isAfter(end)
        ? end
        : today;
    final counted = budgetsForTotal(budgets);
    final limit = counted.fold<int>(0, (sum, b) => sum + b.limitPaise);
    final spent = counted.fold<int>(0, (sum, b) => sum + spentOf[b.id]!);
    // Count dates, not hours; local daylight-saving changes can shorten a day.
    DateTime calendarDate(DateTime date) =>
        DateTime.utc(date.year, date.month, date.day);
    final firstDay = calendarDate(month);
    final days = calendarDate(end).difference(firstDay).inDays + 1;
    final elapsed = (calendarDate(asOf).difference(firstDay).inDays + 1).clamp(
      1,
      days,
    );
    final forecast = today.isBefore(month)
        ? 0
        : (spent * days / elapsed).round();
    int having(BudgetStatus status) => budgets
        .where((b) => budgetStatus(spentOf[b.id]!, b.limitPaise) == status)
        .length;
    final visible = app.showBalance;
    final shortTitle = period == 1
        ? monthShort(month.month)
        : period == 12
        ? '${month.year}'
        : '${monthShort(month.month)}–${monthShort(end.month)}';

    return SubPage(
      title: 'Budgets',
      actions: [
        if (!oneTime) ...[
          IconButton(
            tooltip: 'Previous budget period',
            onPressed: () => setState(() => _offset--),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Semantics(
            label: periodTitle,
            excludeSemantics: true,
            child: Text(
              shortTitle,
              style: K.bodyStrong.copyWith(color: K.onTint),
            ),
          ),
          IconButton(
            tooltip: 'Next budget period',
            onPressed: () => setState(() => _offset++),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ],
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segmented<int>(
            options: periods,
            value: period,
            onChanged: (value) => setState(() {
              _period = value;
              _offset = 0;
            }),
          ),
          if (budgets.isNotEmpty) ...[
            const SizedBox(height: K.s4),
            HeaderFigure(
              label: spent > limit ? 'Total overspent' : 'Total left to spend',
              figure: visible
                  ? AnimatedMoney((limit - spent).abs(), style: K.heroAmount)
                  : Text(K.masked, style: K.heroAmount),
              note: visible ? '${money(spent)} of ${money(limit)} spent' : null,
            ),
            if (visible) ...[
              const SizedBox(height: K.s4),
              HeaderBar(spent / limit),
            ],
          ],
        ],
      ),
      tools: [
        if (budgets.length > 1)
          IconButton(
            tooltip: _byUsage ? 'Sort by when added' : 'Sort by amount used',
            isSelected: _byUsage,
            onPressed: () => setState(() => _byUsage = !_byUsage),
            icon: const Icon(Icons.sort_rounded),
          ),
      ],
      add: AddAction(
        label: 'Budget',
        onPressed: () => _edit(context, null, period: period),
      ),
      children: [
        if (period == 1 && app.workspace == 'me') MonthPlanBlock(month: month),
        ...budgets.isEmpty
            ? [
                EmptyState(
                  title: 'No ${periods[period]!.toLowerCase()} budgets',
                  message: oneTime
                      ? 'Set a limit for a trip, a festival or any other '
                            'stretch of days. It does not repeat.'
                      : 'Set a limit for a category or all spending, and see '
                            'how much is safe to spend before the period ends.',
                  icon: Icons.savings_outlined,
                ),
              ]
            : [
                SectionTitle(
                  oneTime ? 'One-time' : periodTitle,
                  note: [
                    for (final (status, words) in const [
                      (BudgetStatus.within, 'on track'),
                      (BudgetStatus.close, 'close'),
                      (BudgetStatus.over, 'over'),
                    ])
                      if (having(status) case final count when count > 0)
                        '$count $words',
                  ].join(', '),
                ),
                for (final budget in budgets)
                  BudgetLine(
                    budget: budget,
                    spent: spentOf[budget.id]!,
                    notSetSpent: notSetOf[budget.id]!,
                    hidden: !visible,
                    onTap: () => _edit(context, budget),
                  ),
                if (visible) ...[
                  const SizedBox(height: K.s2),
                  const SegmentGap(),
                  DetailRow(
                    'Forecasted spend at end',
                    '${money(forecast)} · ${(forecast * 100 / limit).round()}%',
                  ),
                  const SegmentGap(),
                  DetailRow('Expected balance at end', money(limit - forecast)),
                ],
              ],
      ],
    );
  }

  void _edit(BuildContext context, Budget? budget, {int period = 1}) =>
      pushPage(context, BudgetEditor(existing: budget, initialPeriod: period));
}
