import 'package:flutter/material.dart';

import '../explore/app_features.dart';
import '../../common/goal_card.dart';
import '../goal_detail/goal_detail_screen.dart';
import '../../common/page_tint.dart';
import '../../common/push_page.dart';
import '../../common/menu_row.dart';
import '../../common/section_title.dart';
import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../theme.dart';
import '../plan_editor/plan_editor.dart';
import '../planner/investment_goal_link.dart';
import '../../common/full_date.dart';

class InvestmentPaymentsCard extends ConsumerWidget {
  const InvestmentPaymentsCard({super.key, required this.account});

  final LedgerAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final planned = app.investmentPayments(account);
    final funded = app.fundedFixedDepositPrincipal(account) > 0;
    final linkedId = app.goalForFundedDeposit(account);
    final linkedGoal = app.allGoals
        .where((goal) => goal.workspaceId == 'me' && goal.id == linkedId)
        .firstOrNull;
    void edit([PlannerItem? item]) => Navigator.of(context).push<void>(
      SnappyPageRoute(
        tint: PageTint.read(context),
        builder: (_) => PlanEditor(
          PlanType.bill,
          existing: item,
          fundingAccount: item == null ? account : null,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!funded) ...[
          const SectionTitle('Planned payments'),
          for (final plan in planned)
            MenuRow(
              icon: Icons.event_note_rounded,
              color: AppFeature.bills.color,
              title: plan.title,
              subtitle: [
                if (plan.date case final date?) 'Due ${fullDate(date)}',
                if (app.linkedGoalForPlan(plan) case final goal?)
                  'Goal: ${goal.title}',
              ].join(' · '),
              value: app.showBalance ? Text(money(plan.amount)) : null,
              onTap: () => edit(plan),
            ),
          if (planned.isEmpty)
            MenuRow(
              icon: Icons.event_note_rounded,
              color: AppFeature.bills.color,
              title: 'Plan an investment payment',
              onTap: () => edit(),
            ),
        ],
        const SectionTitle('Goal funding'),
        if (linkedGoal != null)
          MenuRow(
            icon: Icons.flag_rounded,
            color: goalColor(app.allGoals, linkedGoal),
            title: linkedGoal.title,
            subtitle: 'Linked to goal',
            onTap: () => pushPage(
              context,
              GoalDetailScreen(id: linkedGoal.id, workspace: 'me'),
            ),
          )
        else
          MenuRow(
            icon: Icons.link_rounded,
            title: 'Link to goal',
            onTap: () => linkInvestmentGoal(context, ref, investment: account),
          ),
      ],
    );
  }
}
