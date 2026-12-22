import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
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

class PlanHub extends ConsumerWidget {
  const PlanHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 92),
      children: [
        MenuGroup(
          title: 'Money planning',
          borderColor: K.border,
          children: [
            MenuRow(
              icon: Icons.flag_outlined,
              color: const Color(0xffd44d7a),
              title: 'Goals',
              onTap: () => openGoals(context),
            ),
            MenuRow(
              icon: Icons.pie_chart_outline,
              color: const Color(0xffcc8824),
              title: 'Budgets',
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
                onTap: () => pushPage(context, PlannerScreen(type)),
              ),
          ],
        ),
      ],
    );
  }
}
