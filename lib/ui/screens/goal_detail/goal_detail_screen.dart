import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/gold_weight.dart';
import '../../../domain/ledger.dart';
import '../../common/amount_dialog.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../common/gold_weight_dialog.dart';
import '../../common/k_card.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../add_goal/add_goal_screen.dart';
import '../record_editor/transaction_details.dart';
import '../planner/investment_goal_link.dart';
import 'goal_actions.dart';
import 'goal_purchases.dart';
import '../../common/full_date.dart';

class GoalDetailScreen extends ConsumerWidget {
  const GoalDetailScreen({
    super.key,
    required this.id,
    required this.workspace,
    required this.tone,
  });

  final String id, workspace;
  final Tone tone;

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
          tooltip: 'Edit goal',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => openAddGoal(context, existing: goal),
        ),
        IconButton(
          tooltip: 'Delete goal',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => deleteGoalFlow(context, app, goal),
        ),
      ],
      eyebrow: goal.completed
          ? 'Reached'
          : goal.paused
          ? 'Paused'
          : 'Active',
      children: [
        KCard(
          child: Column(
            children: [
              if (app.showBalance)
                SizedBox.square(
                  dimension: 150,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: goal.progress),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) =>
                            CircularProgressIndicator(
                              value: value,
                              strokeWidth: 9,
                              strokeCap: StrokeCap.round,
                              color: tone.fg,
                              backgroundColor: K.hover,
                              semanticsLabel: 'Goal progress',
                              semanticsValue: percent,
                            ),
                      ),
                      Center(child: Text(percent, style: K.h1)),
                    ],
                  ),
                )
              else
                const Text('Amounts hidden'),
              const SizedBox(height: 16),
              if (app.showBalance) ...[
                DetailRow('Saved', quantity(goal.savedUnits)),
                DetailRow('Target', quantity(goal.targetUnits)),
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
            ],
          ),
        ),
        if (goal.workspaceId == 'me' && goal.active) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => linkInvestmentGoal(context, ref, goal: goal),
            icon: const Icon(Icons.link),
            label: const Text('Link investment'),
          ),
        ],
        if (fundingAccounts.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Funding accounts', style: K.bodyStrong),
          for (final account in fundingAccounts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: AccountBadge(account, size: 32),
              title: Text(account.name),
              subtitle: Text(switch (app.depositPayout(account)) {
                final payout? =>
                  'Payout received in ${nameFor(payout.postings.firstWhere((p) => p.amountPaise > 0).accountId)}',
                null when app.isMatured(account) => 'Awaiting deposit payout',
                null when app.accountMaturity(account) != null =>
                  'Matures ${fullDate(app.accountMaturity(account)!)}',
                _ => 'Linked to this goal',
              }),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                SnappyPageRoute<void>(
                  builder: (_) => AccountDetailScreen(
                    accountId: account.id,
                    workspaceId: workspace,
                  ),
                ),
              ),
            ),
        ],
        if (contributions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Contribution history', style: K.bodyStrong),
          for (final entry in contributions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(entry.transfer.title),
              subtitle: AccountCaption(
                accounts: accounts.where((a) => a.id == entry.link.toAccountId),
                caption: Text(
                  '${fullDate(entry.transfer.date)} · ${nameFor(entry.link.toAccountId)}',
                ),
              ),
              trailing: app.showBalance
                  ? Text(
                      goal.isGold && entry.link.goldMg != null
                          ? goldWeight(entry.link.goldMg!)
                          : money(entry.transfer.amountPaise, showPaise: true),
                    )
                  : null,
              onTap: () => showTransactionDetails(context, entry.transfer),
            ),
        ],
        if (goal.completed && !goal.isGold && workspace == 'me')
          GoalPurchases(goal: goal),
        if (!goal.completed) ...[
          const SizedBox(height: 16),
          if (goal.active)
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: Text(goal.isGold ? 'Add gold' : 'Add savings'),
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
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => app.setGoalPaused(goal, !goal.paused),
            icon: Icon(
              goal.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            label: Text(goal.paused ? 'Resume goal' : 'Pause goal'),
          ),
          TextButton.icon(
            onPressed: () async {
              final accepted = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Mark goal as reached?'),
                  content: const Text(
                    'The goal will move to Reached and keep its current saved amount.',
                  ),
                  actions: [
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
