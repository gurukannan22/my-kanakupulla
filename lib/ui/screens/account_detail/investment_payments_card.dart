import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../common/k_card.dart';
import '../../theme.dart';
import '../plan_editor/plan_editor.dart';
import '../planner/investment_goal_link.dart';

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
    final dates = MaterialLocalizations.of(context);
    void edit([PlannerItem? item]) => Navigator.of(context).push<void>(
      SnappyPageRoute(
        builder: (_) => PlanEditor(
          PlanType.bill,
          existing: item,
          fundingAccount: item == null ? account : null,
        ),
      ),
    );

    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            funded ? 'Goal funding' : 'Planned payments',
            style: K.bodyStrong,
          ),
          if (planned.isEmpty && !funded)
            TextButton.icon(
              onPressed: () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Plan an investment payment'),
            ),
          if (linkedGoal != null)
            Text('Linked to ${linkedGoal.title}')
          else
            OutlinedButton.icon(
              onPressed: () =>
                  linkInvestmentGoal(context, ref, investment: account),
              icon: const Icon(Icons.link),
              label: const Text('Link to goal'),
            ),
          for (final plan in planned)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(plan.title),
              subtitle: Text(
                [
                  if (plan.date case final date?)
                    'Due ${dates.formatMediumDate(date)}',
                  if (app.linkedGoalForPlan(plan) case final goal?)
                    'Goal: ${goal.title}',
                ].join(' · '),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => edit(plan),
            ),
        ],
      ),
    );
  }
}
