import 'package:flutter/material.dart';

import '../../../domain/planner.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../add_goal/add_goal_screen.dart';
import '../budgets/budgets_screen.dart';
import '../goals/goals_screen.dart';
import '../lists/lists_screen.dart';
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

class PlanHub extends StatelessWidget {
  const PlanHub({super.key});

  @override
  Widget build(BuildContext context) => ListView(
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
              onTap: () => pushPage(context, PlannerScreen(type)),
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
