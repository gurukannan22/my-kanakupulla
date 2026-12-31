import 'package:flutter/material.dart';

import '../explore/app_features.dart';
import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/gold_weight.dart';
import '../../../domain/ledger.dart';
import '../../common/amount_dialog.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../common/gold_weight_dialog.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../add_goal/add_goal_screen.dart';
import '../record_editor/transaction_details.dart';
import '../planner/investment_goal_link.dart';
import 'goal_actions.dart';
import 'goal_path_section.dart';
import 'goal_purchases.dart';
import '../../common/full_date.dart';
import '../../common/header_block.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import '../../common/add_action.dart';
import '../../common/goal_card.dart';

import '../../common/page_tint.dart';
import '../../common/dialog_actions.dart';

class GoalDetailScreen extends ConsumerWidget implements TintedPage {
  const GoalDetailScreen({
    super.key,
    required this.id,
    required this.workspace,
  });

  final String id, workspace;

  @override
  Color pageTint(BuildContext context) {
    final goals = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(bookControllerProvider).allGoals;
    final goal = goals
        .where((g) => g.id == id && g.workspaceId == workspace)
        .firstOrNull;
    return goal == null ? AppFeature.goals.color : goalColor(goals, goal);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final goal = ref
        .watch(bookGoalsProvider)
        .where((goal) => goal.id == id && goal.workspaceId == workspace)
        .firstOrNull;
    if (goal == null) {
      return const SubPage(
        title: 'Goal',
        children: [Text('This goal is unavailable.')],
      );
    }
    final weekly = goal.weeklyTargetPaise(DateTime.now());
    final percent = '${(goal.progress * 100).floor()}%';
    final contributions = app.goalContributions(goal);
    final accounts = workspace == 'me'
        ? app.ledger.accountsFor('me')
        : const <LedgerAccount>[];
    final linkedPlans = app
        .itemsFor(workspace)
        .where((item) => app.goalForPlan(item) == goal.id);
    final fundingAccountIds = {
      for (final contribution in contributions) contribution.link.toAccountId,
      for (final plan in linkedPlans) plan.destinationAccount,
      for (final account in accounts)
        if (app.goalForFundedDeposit(account) == goal.id) account.id,
    };
    final fundingAccounts = accounts.where(
      (a) => fundingAccountIds.contains(a.id),
    );
    String nameFor(String id) =>
        accounts.where((a) => a.id == id).firstOrNull?.name ??
        'Account unavailable';
    String quantity(int amount) =>
        goal.isGold ? goldWeight(amount) : money(amount, showPaise: true);
    return SubPage(
      title: goal.title,
      actions: [
        IconButton(
          tooltip: 'Delete goal',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: () => deleteGoalFlow(context, app, goal),
        ),
      ],
      tools: [
        IconButton(
          tooltip: 'Edit goal',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => openAddGoal(context, existing: goal),
        ),
      ],
      add: goal.active && !goal.completed
          ? AddAction(
              label: goal.isGold ? 'Add gold' : 'Add savings',
              tooltip: goal.isGold ? 'Add gold' : 'Add savings',
              onPressed: () async {
                final amount = goal.isGold
                    ? await goldWeightDialog(context, optional: false)
                    : await amountDialog(
                        context,
                        'Add savings',
                        maximum: goal.remainingPaise,
                      );
                if (amount != null && context.mounted) {
                  app.contribute(goal, amount);
                }
              },
            )
          : null,
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeaderFigure(
            label: 'Saved',
            figure: Text(
              !app.showBalance
                  ? K.masked
                  : goal.isGold
                  ? goldWeight(goal.savedUnits)
                  : money(
                      goal.savedUnits,
                      showPaise: goal.savedUnits % 100 != 0,
                    ),
              style: K.heroAmount,
            ),
            note: app.showBalance
                ? '$percent of ${goal.isGold ? goldWeight(goal.targetUnits) : money(goal.targetUnits, showPaise: goal.targetUnits % 100 != 0)}'
                : 'Amounts hidden',
          ),
          if (app.showBalance) ...[
            const SizedBox(height: K.s4),
            Semantics(
              label: 'Goal progress',
              value: percent,
              excludeSemantics: true,
              child: HeaderBar(goal.progress),
            ),
          ],
        ],
      ),
      children: [
        SectionTitle(
          'Goal progress',
          note: goal.completed
              ? 'Reached'
              : goal.paused
              ? 'Paused'
              : 'Active',
        ),
        ...divided([
          if (app.showBalance) ...[
            if (!goal.completed)
              DetailRow('Remaining', quantity(goal.remainingUnits)),
            if (weekly != null)
              DetailRow(
                'Weekly savings target',
                money(weekly, showPaise: true),
              ),
          ],
          if (goal.targetDate case final date?)
            DetailRow('Target date', fullDate(date)),
          if (goal.reachedDate case final date?)
            DetailRow('Reached on', fullDate(date)),
          if (goal.detail.isNotEmpty) DetailRow('Notes', goal.detail),
        ]),
        if (goal.active) GoalPathSection(goal),
        if (fundingAccounts.isNotEmpty ||
            (goal.workspaceId == 'me' && goal.active)) ...[
          const SizedBox(height: K.s3),
          SectionTitle(
            'Funding accounts',
            action: goal.workspaceId == 'me' && goal.active
                ? 'Link investment'
                : null,
            onAction: () => linkInvestmentGoal(context, ref, goal: goal),
          ),
          if (fundingAccounts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
              child: Text(
                'Link a deposit, fund or gold plan that saves for this goal.',
                style: K.small,
              ),
            ),
          for (final account in fundingAccounts)
            MenuRow(
              icon: Icons.account_balance_rounded,
              leading: AccountBadge(account, size: 42),
              title: account.name,
              subtitle: switch (app.depositPayout(account)) {
                final payout? =>
                  'Payout received in ${nameFor(payout.postings.firstWhere((p) => p.amountPaise > 0).accountId)}',
                null when app.isMatured(account) => 'Awaiting deposit payout',
                null when app.accountMaturity(account) != null =>
                  'Matures ${fullDate(app.accountMaturity(account)!)}',
                _ => 'Linked to this goal',
              },
              onTap: () => pushPage(
                context,
                AccountDetailScreen(
                  accountId: account.id,
                  workspaceId: workspace,
                ),
              ),
            ),
        ],
        if (contributions.isNotEmpty) ...[
          const SizedBox(height: K.s3),
          const SectionTitle('Contribution history'),
          for (final entry in contributions)
            MenuRow(
              icon: Icons.savings_rounded,
              leading: const CircleAvatar(
                radius: 21,
                backgroundColor: Color(0xff188558),
                child: Icon(
                  Icons.savings_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              title: entry.transfer.title,
              subtitle:
                  '${fullDate(entry.transfer.date)} · ${nameFor(entry.link.toAccountId)}',
              value: app.showBalance
                  ? Text(
                      goal.isGold && entry.link.goldMg != null
                          ? goldWeight(entry.link.goldMg!)
                          : money(entry.transfer.amountPaise, showPaise: true),
                      style: K.amount,
                    )
                  : null,
              onTap: () => showTransactionDetails(context, entry.transfer),
            ),
        ],
        if (goal.completed && !goal.isGold && workspace == 'me')
          GoalPurchases(goal: goal),
        if (!goal.completed) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => app.setGoalPaused(goal, !goal.paused),
            icon: Icon(
              goal.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            label: Text(goal.paused ? 'Resume goal' : 'Pause goal'),
          ),
          TextButton.icon(
            onPressed: () async {
              final accepted = await showSnappyDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Mark goal as reached?'),
                  content: const Text(
                    'The goal will move to Reached and keep its current saved amount.',
                  ),
                  actions: [
                    DialogActions(
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          child: const Text('Mark reached'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
              if (context.mounted && accepted == true) {
                app.markGoalReached(goal);
              }
            },
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Mark as reached'),
          ),
        ],
      ],
    );
  }
}
