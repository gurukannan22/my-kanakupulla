import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/choice_dialog.dart';
import '../../common/app_services.dart';
import '../../theme.dart';
import '../plan_editor/plan_editor.dart';
import '../../common/full_date.dart';
import '../../common/dialog_actions.dart';

Future<void> linkInvestmentGoal(
  BuildContext context,
  WidgetRef ref, {
  LedgerAccount? investment,
  Goal? goal,
}) async {
  final app = ref.read(bookControllerProvider);
  bool compatible(LedgerAccount account, Goal target) =>
      !target.isGold || account.isGoldInvestment;
  void showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  if (investment == null) {
    final accounts = app
        .activeAccountsFor('me')
        .where(
          (account) =>
              app.isInvestmentHolding(account) &&
              (!app.isMatured(account) ||
                  app.fundedFixedDepositPrincipal(account) > 0) &&
              compatible(account, goal!),
        );
    if (accounts.isEmpty) {
      showMessage(
        goal!.isGold
            ? 'Add a gold investment before linking it to this goal.'
            : 'Add an investment before linking it to this goal.',
      );
      return;
    }
    investment = await showChoiceDialog(
      context,
      title: 'Choose an investment',
      choices: accounts,
      label: (account) => account.name,
      leading: (account) => AccountBadge(account, size: 36),
    );
  } else {
    final account = investment;
    final goals = app.allGoals.where(
      (target) =>
          target.workspaceId == 'me' &&
          target.active &&
          compatible(account, target),
    );
    if (goals.isEmpty) {
      showMessage('Create a compatible personal goal first.');
      return;
    }
    goal = await showChoiceDialog(
      context,
      title: 'Choose a goal',
      choices: goals,
      label: (goal) => goal.title,
    );
  }
  if (!context.mounted || investment == null || goal == null) return;

  final plans = app.investmentPayments(investment);
  final principal = app.fundedFixedDepositPrincipal(investment);
  if (principal > 0) {
    final linked = app.goalForFundedDeposit(investment);
    if (linked == goal.id) {
      showMessage('This fixed deposit is already linked to this goal.');
      return;
    }
    final device = ref.read(deviceServicesProvider);
    final amount = app.showBalance
        ? ' of ${money(principal, showPaise: true)}'
        : '';
    final confirmed = await showSnappyDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Link funded fixed deposit?'),
        content: Text(
          'Count the recorded principal$amount toward ${goal!.title}. '
          'No new payment will be created.'
          '${plans.isEmpty ? '' : ' Pending funding plans for this deposit will be marked complete.'}',
        ),
        actions: [
          DialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Link fixed deposit'),
              ),
            ],
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    if (app.linkFundedDeposit(
      investment,
      goal,
      expectedPrincipal: principal,
      expectedPayments: plans,
    )) {
      for (final plan in plans) {
        device?.cancelReminder(plan).catchError((_) {});
      }
      showMessage('Fixed deposit linked.');
    } else {
      showMessage(
        'Check that the funding is unchanged and is not linked to another goal.',
      );
    }
    return;
  }
  PlannerItem? existing;
  if (plans.length == 1) {
    existing = plans.single;
  } else if (plans.isNotEmpty) {
    existing = await showChoiceDialog(
      context,
      title: 'Choose a planned payment',
      choices: plans,
      label: (plan) => plan.title,
      detail: (plan) => [
        if (plan.date case final date?) fullDate(date),
        if (app.linkedGoalForPlan(plan) case final target?) target.title,
      ].join(' · '),
    );
    if (!context.mounted || existing == null) return;
  }
  final previousWorkspace = app.workspace;
  if (previousWorkspace != 'me') app.setWorkspace('me');
  try {
    await Navigator.of(context).push<void>(
      SnappyPageRoute(
        builder: (_) => PlanEditor(
          PlanType.bill,
          existing: existing,
          fundingAccount: investment,
          initialGoalId: goal!.id,
        ),
      ),
    );
  } finally {
    if (app.workspace == 'me' && previousWorkspace != 'me') {
      app.setWorkspace(previousWorkspace);
    }
  }
}
