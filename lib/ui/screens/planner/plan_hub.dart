import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/budget.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/book_scope.dart';
import '../../common/full_date.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../add_goal/add_goal_screen.dart';
import '../budgets/budgets_screen.dart';
import '../goals/goals_screen.dart';
import '../lists/lists_screen.dart';
import '../trackers/trackers_screen.dart';
import 'plan_presentation.dart';
import 'planner_screen.dart';
import '../../common/reveal.dart';

void openGoals(BuildContext context) => pushPage(
  context,
  Scaffold(
    appBar: AppBar(title: const Text('Goals')),
    body: const GoalsScreen(),
    floatingActionButton: FloatingActionButton(
      tooltip: 'Add goal',
      onPressed: () => openAddGoal(context),
      child: const Icon(Icons.add),
    ),
  ),
);

/// What the tracker needs from the user, or what comes next.
String trackerSummary(AppController app, DateTime today) {
  final tracked = app.items.where((i) => i.isTracked);
  if (tracked.isEmpty) return 'Renewals, recharges and medicines';
  final waiting = tracked.where((i) {
    final status = i.trackerStatus(today);
    return status != TrackerStatus.active && status != TrackerStatus.stopped;
  }).length;
  return switch (waiting) {
    0 => 'Nothing due soon',
    1 => '1 needs attention',
    _ => '$waiting need attention',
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

/// Which budgets need a look now. Finished one-time budgets are left out.
String budgetSummary(AppController app, DateTime now) {
  final today = DateUtils.dateOnly(now);
  final current = app.budgets
      .where(
        (b) =>
            !b.oneTime ||
            !DateUtils.dateOnly(b.startDate!).isAfter(today) &&
                !DateUtils.dateOnly(b.endDate!).isBefore(today),
      )
      .toList();
  if (current.isEmpty) return 'Set a limit for what you spend';
  final transactions = app.transactions;
  var over = 0, near = 0;
  for (final budget in current) {
    final spent = budgetSpent(budget, transactions, today, through: today);
    if (spent > budget.limitPaise) {
      over++;
    } else if (spent * 10 >= budget.limitPaise * 9) {
      near++;
    }
  }
  if (over > 0) return '$over over the limit';
  if (near > 0) return '$near close to the limit';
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

class PlanHub extends ConsumerWidget {
  const PlanHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    return RevealGroup(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 92),
        children: revealAll([
          MenuGroup(
            title: 'Money planning',
            borderColor: K.border,
            children: [
              MenuRow(
                icon: Icons.flag_outlined,
                color: const Color(0xffd44d7a),
                title: 'Goals',
                subtitle: goalSummary(app),
                onTap: () => openGoals(context),
              ),
              MenuRow(
                icon: Icons.pie_chart_outline,
                color: const Color(0xffcc8824),
                title: 'Budgets',
                subtitle: budgetSummary(app, today),
                onTap: () => pushPage(context, const BudgetsScreen()),
              ),
              for (final type in [PlanType.bill])
                MenuRow(
                  icon: planIcons[type]!,
                  color: planColors[type],
                  title: planLabels[type]!,
                  subtitle: billSummary(app),
                  onTap: () => pushPage(context, PlannerScreen(type)),
                ),
              MenuRow(
                icon: Icons.event_repeat_rounded,
                color: K.lilac.fg,
                title: 'Subscriptions and refills',
                subtitle: trackerSummary(app, today),
                onTap: () => pushPage(context, const TrackersScreen()),
              ),
            ],
          ),
          const SizedBox(height: 22),
          MenuGroup(
            title: 'Lists and records',
            borderColor: K.border,
            children: [
              MenuRow(
                icon: Icons.checklist_rounded,
                color: K.sage.fg,
                title: 'Lists',
                subtitle: listSummary(app),
                onTap: () => pushPage(context, const ListsScreen()),
              ),
              for (final type in [
                PlanType.warranty,
                PlanType.receipt,
                PlanType.loan,
                PlanType.card,
                PlanType.investment,
              ])
                MenuRow(
                  icon: planIcons[type]!,
                  color: planColors[type],
                  title: planLabels[type]!,
                  subtitle: savedSummary(app, type),
                  onTap: () => pushPage(context, PlannerScreen(type)),
                ),
            ],
          ),
        ]),
      ),
    );
  }
}
