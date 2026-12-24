import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/budget.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/book_scope.dart';
import '../../common/full_date.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import 'upcoming_bill.dart';
import '../../shell/tab_page.dart';
import '../explore/app_features.dart';
import '../explore/feature_tile.dart';
import '../goals/goals_screen.dart';
import 'planner_screen.dart';
import '../../common/reveal.dart';
import '../../common/section_title.dart';
import '../../common/workspace_switch.dart';

void openGoals(BuildContext context) => pushPage(context, const GoalsScreen());

/// Tracked plans that are due, late or missing a date.
int trackersWaiting(AppController app, DateTime today) =>
    app.items.where((i) => i.isTracked).where((i) {
      final status = i.trackerStatus(today);
      return status != TrackerStatus.active && status != TrackerStatus.stopped;
    }).length;

/// What the tracker needs from the user, or what comes next.
String trackerSummary(AppController app, DateTime today) {
  final tracked = app.items.where((i) => i.isTracked);
  if (tracked.isEmpty) return 'Renewals, recharges and medicines';
  return switch (trackersWaiting(app, today)) {
    0 => 'Nothing due soon',
    1 => '1 needs attention',
    final waiting => '$waiting need attention',
  };
}

/// The next planned payment that the tracker does not already cover.
String billSummary(AppController app) {
  final next =
      app.items
          .where((i) => i.type == PlanType.bill && !i.done && i.date != null)
          .toList()
        ..sort((a, b) => a.date!.compareTo(b.date!));
  return next.isEmpty
      ? 'Rent, bills and EMIs'
      : 'Next: ${next.first.title}, ${fullDate(next.first.date!)}';
}

/// How many goals are still being saved for.
String goalSummary(AppController app) {
  final goals = app.goals;
  if (goals.isEmpty) return 'Save for a trip, a phone or a home';
  final active = goals.where((g) => g.active).length;
  final reached = goals.where((g) => g.completed).length;
  return [
    if (active > 0) '$active active',
    if (reached > 0) '$reached reached',
    if (active == 0 && reached == 0) 'All paused',
  ].join(', ');
}

/// Budgets running today. Finished one-time budgets are left out.
List<Budget> _currentBudgets(AppController app, DateTime today) => app.budgets
    .where(
      (b) =>
          !b.oneTime ||
          !DateUtils.dateOnly(b.startDate!).isAfter(today) &&
              !DateUtils.dateOnly(b.endDate!).isBefore(today),
    )
    .toList();

/// The budgets running today that have reached [status].
List<Budget> _budgetsAt(AppController app, DateTime now, BudgetStatus status) {
  final today = DateUtils.dateOnly(now);
  final transactions = app.transactions;
  return [
    for (final b in _currentBudgets(app, today))
      if (budgetStatus(
            budgetSpent(b, transactions, today, through: today),
            b.limitPaise,
          ) ==
          status)
        b,
  ];
}

int budgetsOver(AppController app, DateTime now) =>
    _budgetsAt(app, now, BudgetStatus.over).length;

/// Which budgets need a look now.
String budgetSummary(AppController app, DateTime now) {
  final current = _currentBudgets(app, DateUtils.dateOnly(now));
  if (current.isEmpty) return 'Set a limit for what you spend';
  for (final (status, words) in const [
    (BudgetStatus.over, 'over the limit'),
    (BudgetStatus.close, 'close to the limit'),
  ]) {
    switch (_budgetsAt(app, now, status)) {
      case []:
        break;
      case [final one]:
        return '${one.title} $words';
      case final many:
        return '${many.length} $words';
    }
  }
  return current.length == 1
      ? 'Within the limit'
      : 'All ${current.length} within the limit';
}

String listSummary(AppController app) {
  final open = app.allLists.where((l) => !l.isArchived && !l.isSettled).length;
  return open == 0 ? 'Shopping and split bills' : '$open open';
}

/// A count for kept records; nothing when there are none.
String? savedSummary(AppController app, PlanType type) {
  final count = app.items.where((i) => i.type == type && !i.done).length;
  return count == 0 ? null : '$count saved';
}

/// The next few dated payments and renewals, soonest first.
List<PlannerItem> comingUp(AppController app, {int limit = 3}) {
  final items =
      app.items
          .where(
            (i) =>
                i.type == PlanType.bill &&
                !i.done &&
                !i.payment.dateUnknown &&
                i.date != null &&
                !app.planPastMaturity(i),
          )
          .toList()
        ..sort((a, b) => a.date!.compareTo(b.date!));
  return items.take(limit).toList();
}

class PlanHub extends ConsumerWidget {
  const PlanHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final next = comingUp(app);
    const first = [
      AppFeature.budgets,
      AppFeature.goals,
      AppFeature.bills,
      AppFeature.trackers,
      AppFeature.debts,
      AppFeature.goldLoans,
      AppFeature.lists,
      AppFeature.warranties,
    ];
    const groups = [FeatureGroup.plan, FeatureGroup.owed, FeatureGroup.keep];
    return TabPage(
      title: 'Plan',
      body: RevealGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, K.s8),
          children: revealAll([
            const WorkspaceSwitch(),
            const FeatureGrid(first),
            const SizedBox(height: K.s5),
            if (next.isNotEmpty) ...[
              SectionTitle(
                'Coming up',
                action: 'See all',
                onAction: () =>
                    pushPage(context, const PlannerScreen(PlanType.bill)),
              ),
              for (final item in next) UpcomingBill(item),
              const SizedBox(height: K.s5),
            ],
            FeatureRows(
              title: 'Also here',
              features: [
                for (final f in AppFeature.values)
                  if (groups.contains(f.group) && !first.contains(f)) f,
              ],
            ),
          ]),
        ),
      ),
    );
  }
}
