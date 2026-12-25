import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/device_services.dart';
import '../../../application/dues.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/app_services.dart';
import '../../common/gold_weight_dialog.dart';
import 'planned_transfer_dialog.dart';
import '../../common/control_animation.dart';
import '../../common/choice_dialog.dart';
import '../../common/undo_snack.dart';
import '../entry_form/entry_form_screen.dart';

class RecordPlannedPaymentButton extends ConsumerWidget {
  const RecordPlannedPaymentButton({super.key, required this.item});
  final PlannerItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final confirm = app.needsPlanConfirmation(item);
    final transfer = item.isTransfer;
    final label = transfer
        ? (confirm ? 'Confirm transfer' : 'Record transfer')
        : item.type == PlanType.bill
        ? 'Record payment'
        : 'Use template';
    return TextButton(
      onPressed: () => recordPlannedPayment(context, ref, item),
      child: Text(label),
    );
  }
}

/// Asks what is still open about [item], then records its payment.
Future<void> recordPlannedPayment(
  BuildContext context,
  WidgetRef ref,
  PlannerItem item,
) async {
  final app = ref.read(bookControllerProvider);
  final device = ref.read(deviceServicesProvider);
  final confirm = app.needsPlanConfirmation(item);
  final transfer = item.isTransfer;

  final messenger = ScaffoldMessenger.of(context);
  LedgerTransaction? match, otherSide;
  DateTime? paidOn;
  int? paidAmount;
  var separately = false;
  if (confirm) {
    if (item.payment.variableAmount) {
      paidAmount = await amountDialog(
        context,
        'Actual amount paid',
        initial: app.showBalance && item.amount > 0 ? item.amount : null,
      );
      if (paidAmount == null || !context.mounted) return;
    }
    final choice = await showSnappyDialog<PlannedTransferChoice>(
      context: context,
      builder: (_) => PlannedTransferDialog(
        accounts: app.ledger.accountsFor(item.workspace),
        matches: app.plannedTransferMatches(item, paidAmount: paidAmount),
        showAmounts: app.showBalance,
        transfer: transfer,
      ),
    );
    if (choice == null || !context.mounted) return;
    match = choice.match;
    separately = match == null;
    if (separately) {
      final today = DateUtils.dateOnly(DateTime.now());
      final due = DateUtils.dateOnly(item.date!);
      paidOn = await showDatePicker(
        context: context,
        helpText: transfer ? 'Transfer date' : 'Payment date',
        initialDate: due.isAfter(today) ? today : due,
        firstDate: due.isBefore(DateTime(1900)) ? due : DateTime(1900),
        lastDate: today,
      );
      if (paidOn == null || !context.mounted) return;
    } else if (transfer) {
      final options = app.plannedTransferOtherSide(
        item,
        match,
        paidAmount: paidAmount,
      );
      if (options.isNotEmpty) {
        final other = await showSnappyDialog<PlannedTransferChoice>(
          context: context,
          builder: (_) => PlannedTransferDialog(
            accounts: app.ledger.accountsFor(item.workspace),
            matches: options,
            showAmounts: app.showBalance,
            otherSide: true,
          ),
        );
        if (other == null || !context.mounted) return;
        otherSide = other.match;
      }
    }
  }
  int? goldMg;
  if (app.linkedGoalForPlan(item)?.isGold == true) {
    final weight = await goldWeightDialog(context, optional: true);
    if (weight == null || !context.mounted) return;
    if (weight > 0) goldMg = weight;
  }
  final ok = app.recordPlan(
    item,
    match: match,
    otherSide: otherSide,
    paidOn: paidOn,
    paidAmount: paidAmount,
    goldMg: goldMg,
    recordSeparately: separately,
  );
  if (ok && item.type == PlanType.bill) {
    final next = app.items.where((i) => i.id == item.id).firstOrNull;
    if (device != null) refreshReminder(device, item, next).ignore();
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        ok
            ? (match != null
                  ? 'Payment matched'
                  : transfer
                  ? 'Transfer recorded'
                  : 'Expense recorded')
            : 'Check the payment date, amount and accounts.',
      ),
    ),
  );
}

/// Clears the reminders of the date just paid and sets the next ones.
Future<void> refreshReminder(
  DeviceServices device,
  PlannerItem paid,
  PlannerItem? next,
) async {
  await device.cancelReminder(paid);
  if (next != null && !next.done && next.payment.remindDays != null) {
    await device.scheduleReminder(next);
  }
}

/// Actions for moving this month's planned money without recording the bill.
class PlannedPaymentAlternatives extends ConsumerWidget {
  const PlannedPaymentAlternatives({super.key, required this.item});
  final PlannerItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final device = ref.read(deviceServicesProvider);
    final now = DateTime.now();
    if (!app.canSkipPlanThisMonth(item, now)) return const SizedBox.shrink();
    final source = app.bankAndCashAccounts
        .where((a) => a.id == item.account)
        .firstOrNull;
    final cash = source == null
        ? 0
        : accountBalanceOn(source, app.transactions, now);
    final loans = [
      for (final a in app.activeAccounts)
        if (a.kind == AccountKind.liability &&
            a.icon == 'loan' &&
            a.id != item.destinationAccount &&
            accountBalanceOn(a, app.transactions, now) < 0)
          a,
    ];
    PlannerItem? current() =>
        app.items.where((i) => i.id == item.id).firstOrNull;
    VoidCallback? skip() {
      final undo = app.skipPlanThisMonth(item);
      if (undo == null) return null;
      final next = current();
      if (device != null) refreshReminder(device, item, next).ignore();
      return () {
        undo();
        if (device != null && next != null && identical(current(), item)) {
          refreshReminder(device, next, item).ignore();
        }
      };
    }

    return Wrap(
      children: [
        TextButton(
          onPressed: () {
            final undo = skip();
            if (undo != null) {
              showUndo(
                ScaffoldMessenger.of(context),
                'Skipped this month',
                undo,
              );
            }
          },
          child: const Text('Skip this month'),
        ),
        if (source != null &&
            app.showBalance &&
            cash > 0 &&
            item.amount > 0 &&
            loans.isNotEmpty)
          TextButton(
            onPressed: () async {
              final loan = await showChoiceDialog(
                context,
                title: 'Pay a loan instead',
                choices: loans,
                label: (loan) => loan.name,
              );
              if (loan == null ||
                  !context.mounted ||
                  !app.canSkipPlanThisMonth(item, DateTime.now())) {
                return;
              }
              final records = app.transactions;
              final today = DateTime.now();
              final amount = math.min(
                item.amount,
                math.min(
                  accountBalanceOn(source, records, today),
                  -accountBalanceOn(loan, records, today),
                ),
              );
              if (amount <= 0) return;
              await openEntryForm(
                context,
                EntryKind.transfer,
                accountId: source.id,
                toAccountId: loan.id,
                amountPaise: amount,
                afterSave: (record) =>
                    record.workspaceId == 'me' &&
                        record.kind == TransactionKind.transfer &&
                        record.postings.any(
                          (p) => p.accountId == loan.id && p.amountPaise > 0,
                        )
                    ? skip()
                    : null,
              );
            },
            child: const Text('Pay a loan instead'),
          ),
      ],
    );
  }
}
