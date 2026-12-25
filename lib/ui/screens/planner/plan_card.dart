import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../application/device_services.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/account_identity.dart';
import '../../common/amount_dialog.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/dialog_actions.dart';
import '../../common/k_badge.dart';
import '../../common/money_label.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../common/row_actions.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import '../plan_editor/plan_editor.dart';
import '../trackers/tracker_detail_screen.dart';
import 'plan_presentation.dart';
import 'record_planned_payment_button.dart';
import 'upcoming_bill.dart';

/// Finished, or a deposit payment left over after the term ended.
bool isPlanClosed(AppController app, PlannerItem item) =>
    item.done || app.planPastMaturity(item);

/// Opens a saved plan where it can be changed.
void openPlan(BuildContext context, PlannerItem item) => pushPage<void>(
  context,
  item.isTracked
      ? TrackerDetailScreen(item.id)
      : PlanEditor(item.type, existing: item),
);

/// Saved entries of [type], the nearest date first.
List<PlannerItem> savedPlans(AppController app, PlanType type, String space) =>
    app.itemsFor(space).where((i) => i.type == type).toList()..sort(
      (a, b) => (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)),
    );

/// The account a statement or valuation belongs to, if it is still there.
String? _home(PlannerItem item) => switch (item.type) {
  PlanType.card => item.repaymentCardId,
  PlanType.investment when item.account.isNotEmpty => item.account,
  _ => null,
};

/// Card statements or investment valuations saved for [account].
List<PlannerItem> plansOnAccount(
  AppController app,
  PlanType type,
  LedgerAccount account,
  String space,
) => savedPlans(app, type, space).where((i) => _home(i) == account.id).toList();

/// When the next unpaid statement of a card is due, in words.
String? statementDue(AppController app, LedgerAccount card, String space) {
  final due = plansOnAccount(
    app,
    PlanType.card,
    card,
    space,
  ).where((i) => !i.done).firstOrNull?.date;
  if (due == null) return null;
  final today = DateUtils.dateOnly(DateTime.now());
  final day = DateUtils.dateOnly(due);
  final label = planDateLabel(day, now: today);
  return day.isBefore(today)
      ? 'Statement overdue since $label'
      : day == today
      ? 'Statement due today'
      : 'Statement due $label';
}

/// Statements or valuations saved without an account, or whose account no
/// longer shows them.
List<PlannerItem> plansWithoutAccount(
  AppController app,
  PlanType type,
  String space,
) {
  final homes = {
    for (final a in app.ledger.accountsFor(space))
      if (type == PlanType.card ? a.icon == 'card' : app.isInvestmentHolding(a))
        a.id,
  };
  return savedPlans(
    app,
    type,
    space,
  ).where((i) => !homes.contains(_home(i))).toList();
}

/// One saved plan with what can be done about it now.
class PlanCard extends ConsumerWidget {
  const PlanCard(
    this.item, {
    super.key,
    this.showAccount = true,
    this.readOnly = false,
  });
  final PlannerItem item;

  /// Off on the page of the account it belongs to.
  final bool showAccount;

  /// Set for an entry of the book that is not open.
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final device = ref.watch(deviceServicesProvider);
    final type = item.type;
    final today = DateUtils.dateOnly(DateTime.now());
    final itemClosed = isPlanClosed(app, item);
    final sourceAccount = item.account.isNotEmpty
        ? app.accounts.where((a) => a.id == item.account).firstOrNull
        : null;
    final destinationAccount = item.destinationAccount.isNotEmpty
        ? app.accounts.where((a) => a.id == item.destinationAccount).firstOrNull
        : null;
    final boundRepaymentCard = item.repaymentCardId != null
        ? app.activeAccounts
              .where((a) => a.id == item.repaymentCardId)
              .firstOrNull
        : null;

    final accountLine = switch (type) {
      _ when !showAccount => null,
      PlanType.card when item.repaymentCardId != null =>
        boundRepaymentCard?.name ?? 'Credit card unavailable',
      _ when item.isTransfer =>
        sourceAccount != null && destinationAccount != null
            ? (destinationAccount.name == item.title
                  ? 'From ${sourceAccount.name}'
                  : '${sourceAccount.name} → ${destinationAccount.name}')
            : destinationAccount != null &&
                  destinationAccount.name != item.title
            ? 'To ${destinationAccount.name}'
            : sourceAccount != null && sourceAccount.name != item.title
            ? 'From ${sourceAccount.name}'
            : 'Transfer',
      _ =>
        sourceAccount != null && sourceAccount.name != item.title
            ? sourceAccount.name
            : null,
    };

    final goalName = app.goalForPlan(item) == null
        ? null
        : app.goals
              .where((g) => g.id == app.goalForPlan(item))
              .firstOrNull
              ?.title;

    final metaParts = [
      ?accountLine,
      if (item.payment.preset != PaymentPreset.custom &&
          item.title != item.payment.preset.label)
        item.payment.preset.label,
      ?cadenceLabel(item),
      if (!item.done)
        if (item.payment.paymentsLeft case final left?) '$left left',
      if (goalName != null) 'Goal · $goalName',
      if (item.cycleStart != null)
        'Cycle from ${planDateLabel(item.cycleStart!, now: today)}',
      if (type == PlanType.investment && item.basis > 0 && app.showBalance)
        'Gain / loss ${planAmount(item.amount - item.basis)}',
      if (type == PlanType.loan)
        app.showBalance
            ? 'Principal ${planAmount(item.amount)} · Interest ${planAmount(item.basis)}'
            : 'Principal & interest hidden',
    ];

    final String? amountText;
    if (type == PlanType.bill) {
      if (!app.showBalance) {
        amountText = K.masked;
      } else if (item.payment.variableAmount) {
        amountText = item.amount > 0
            ? 'Est. ${planAmount(item.amount)}'
            : 'Amount to confirm';
      } else {
        amountText = item.amount != 0 ? planAmount(item.amount) : null;
      }
    } else {
      amountText = item.amount == 0
          ? null
          : app.showBalance
          ? planAmount(item.amount)
          : K.masked;
    }

    final due = item.date == null ? null : DateUtils.dateOnly(item.date!);
    final isOverdue =
        (type == PlanType.bill || type == PlanType.loan) &&
        !itemClosed &&
        due != null &&
        due.isBefore(today);
    final isDueToday =
        (type == PlanType.bill || type == PlanType.loan) &&
        !itemClosed &&
        due != null &&
        due == today;

    String? dateText;
    if (due != null) {
      final formatted = planDateLabel(due, now: today);
      dateText = switch (type) {
        PlanType.bill || PlanType.loan when isOverdue => 'Overdue · $formatted',
        PlanType.bill || PlanType.loan when isDueToday => 'Due today',
        PlanType.bill || PlanType.card || PlanType.loan => 'Due $formatted',
        _ => formatted,
      };
    }

    final canRemind =
        !itemClosed &&
        due != null &&
        [
          PlanType.bill,
          PlanType.card,
          PlanType.loan,
          PlanType.warranty,
        ].contains(type);
    final canApplyValuation =
        type == PlanType.investment &&
        !readOnly &&
        app.canApplySavedValuation(item);
    final canRepay =
        (type == PlanType.loan || type == PlanType.card) && !item.done;
    final canRecordPlan =
        (type == PlanType.bill && !itemClosed) || type == PlanType.template;
    final hasButtons =
        !readOnly &&
        (canRemind || canApplyValuation || canRepay || canRecordPlan);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PressInk(
          borderRadius: BorderRadius.circular(K.rSm),
          onTap: readOnly ? null : () => openPlan(context, item),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: K.rowPad,
              vertical: K.s3,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlanIcon(item),
                const SizedBox(width: 14),
                Expanded(
                  child: _ResponsiveHeaderPair(
                    primary: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: K.title.copyWith(
                            color: itemClosed ? K.muted : K.text,
                          ),
                        ),
                        if (metaParts.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            metaParts.join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: K.small,
                          ),
                        ],
                        if (item.note.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.note,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: K.small.copyWith(color: K.faint),
                          ),
                        ],
                      ],
                    ),
                    secondaryBuilder: (stacked) => Column(
                      crossAxisAlignment: stacked
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.end,
                      children: [
                        if (amountText != null)
                          MoneyLabel(
                            amountText,
                            style: K.amount.copyWith(
                              color: !app.showBalance || itemClosed
                                  ? K.muted
                                  : (item.isTransfer ? K.transfer : K.text),
                            ),
                          ),
                        if (item.done) ...[
                          if (amountText != null) const SizedBox(height: 4),
                          KBadge('Completed', tone: K.badgeGreen),
                        ] else if (app.planPastMaturity(item)) ...[
                          if (amountText != null) const SizedBox(height: 4),
                          KBadge('Deposit term ended', tone: K.badgeAmber),
                        ] else if (dateText != null) ...[
                          if (amountText != null) const SizedBox(height: 2),
                          Text(
                            dateText,
                            textAlign: stacked
                                ? TextAlign.start
                                : TextAlign.end,
                            style: K.small.copyWith(
                              color: isOverdue
                                  ? K.destructive
                                  : isDueToday
                                  ? K.badgeAmber.fg
                                  : K.muted,
                              fontWeight: isOverdue || isDueToday
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (hasButtons)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              K.rowPad + 42 + 14,
              0,
              K.rowPad,
              K.s3,
            ),
            child: RowActions(
              strong: isOverdue || isDueToday,
              children: [
                if (canApplyValuation)
                  TextButton(
                    onPressed: () {
                      final ok = app.applyValuation(item);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Investment account updated'
                                : 'No valuation adjustment needed',
                          ),
                        ),
                      );
                    },
                    child: const Text('Apply valuation to account'),
                  ),
                if (canRepay)
                  TextButton(
                    onPressed: () => recordPlanRepayment(context, app, item),
                    child: const Text('Record repayment'),
                  ),
                if (canRecordPlan) RecordPlannedPaymentButton(item: item),
                if (type == PlanType.bill && canRecordPlan)
                  PlannedPaymentAlternatives(item: item),
                if (canRemind)
                  TextButton(
                    onPressed: () => _setReminder(context, app, device, item),
                    child: Text(remindLabel(item)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Records money paid towards a loan or a saved card statement.
Future<void> recordPlanRepayment(
  BuildContext context,
  AppController app,
  PlannerItem item,
) async {
  final type = item.type;
  final card = type == PlanType.card;
  final List<LedgerAccount> liabilities = app.repaymentDestinations(type);
  final cardId = item.repaymentCardId;
  final boundCard = liabilities.where((a) => a.id == cardId).firstOrNull;
  if (cardId != null && boundCard == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Restore the original credit card in Accounts before recording another repayment.',
        ),
      ),
    );
    return;
  }
  final List<LedgerAccount> assets = app.activeAccounts
      .where((a) => a.kind == AccountKind.asset)
      .toList();
  if (liabilities.isEmpty || assets.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          card
              ? 'Add a credit card and a payment account in Accounts first.'
              : 'Add a liability and payment account in Accounts first.',
        ),
      ),
    );
    return;
  }
  String? from = !card || assets.length == 1 ? assets.first.id : null;
  // Legacy statements remain unbound until the first confirmed repayment.
  // Never guess from list order.
  String? to = card ? boundCard?.id : liabilities.first.id;
  final ok = await showSnappyDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, update) => AlertDialog(
        scrollable: true,
        title: const Text('Record repayment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (card) ...[
              const Text(
                'This creates a new transfer. If the payment is already in Records, don’t record it again.',
              ),
              const SizedBox(height: 12),
            ],
            SheetSelectField<String>(
              value: from,
              labelText: 'Pay from',
              options: [
                for (final a in assets)
                  SheetSelectOption(
                    value: a.id,
                    label: a.name,
                    searchText: a.bankDetails?.bankName,
                    child: AccountLabel(a, maxLines: 2),
                  ),
              ],
              onChanged: (v) => update(() => from = v),
            ),
            const SizedBox(height: 12),
            if (boundCard != null)
              AccountLabel(boundCard, label: 'Credit card: ${boundCard.name}')
            else
              SheetSelectField<String>(
                value: to,
                labelText: card ? 'Credit card' : 'Credit to',
                options: [
                  for (final a in liabilities)
                    SheetSelectOption(
                      value: a.id,
                      label: a.name,
                      searchText:
                          a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                      child: AccountLabel(a, maxLines: 2),
                    ),
                ],
                onChanged: (v) => update(() => to = v),
              ),
          ],
        ),
        actions: [
          DialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: from == null || to == null
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  final source = from, destination = to;
  if (ok != true || !context.mounted || source == null || destination == null) {
    return;
  }
  final p = await amountDialog(
    context,
    'Payment amount',
    maximum: item.amount + (type == PlanType.loan ? item.basis : 0),
  );
  if (p != null && context.mounted) {
    final recorded = app.repay(item, p, source, destination);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          recorded ? 'Repayment recorded' : 'No repayment was recorded. Check the statement and payment accounts.',
        ),
      ),
    );
  }
}

/// How far ahead a payment can remind.
const reminderChoices = {
  'No reminder': null,
  'On the day': 0,
  '1 day before': 1,
  '3 days before': 3,
  '7 days before': 7,
  '30 days before': 30,
};

String reminderLabel(int? days) =>
    reminderChoices.entries.where((e) => e.value == days).firstOrNull?.key ??
    '$days days before';

String remindLabel(PlannerItem item) => item.payment.remindDays == null
    ? 'Remind me'
    : 'Reminder: ${reminderLabel(item.payment.remindDays).toLowerCase()}';

/// Saves when to remind, so every coming date gets a reminder and not only
/// the next one.
Future<void> _setReminder(
  BuildContext context,
  AppController app,
  DeviceServices? device,
  PlannerItem item,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final now = item.payment.remindDays;
  final chosen = await showModalBottomSheet<(int?,)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    sheetAnimationStyle: sheetStyleOf(context),
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final MapEntry(key: label, value: days)
                in reminderChoices.entries)
              if (days != null || now != null)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: K.s5),
                  title: Text(label),
                  trailing: days == now
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(sheet, (days,)),
                ),
          ],
        ),
      ),
    ),
  );
  if (chosen == null) return;
  final days = chosen.$1;
  final updated = PlannerItem.fromJson({
    ...item.toJson(),
    'payment': {...item.payment.toJson(), 'remind': days},
  });
  app.saveItem(updated);
  var set = false;
  try {
    await device?.cancelReminder(item);
    if (days != null) set = await device?.scheduleReminder(updated) ?? false;
  } catch (_) {
    /* Reported below. */
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        days == null
            ? 'Reminder off.'
            : set
            ? item.repeats
                  ? 'Reminder set for every due date, around 9 am.'
                  : 'Reminder set for around 9 am.'
            : 'Saved. Allow notifications to get this reminder.',
      ),
    ),
  );
}

class _ResponsiveHeaderPair extends StatelessWidget {
  const _ResponsiveHeaderPair({
    required this.primary,
    required this.secondaryBuilder,
  });

  final Widget primary;
  final Widget Function(bool stacked) secondaryBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stack =
          constraints.maxWidth < 220 ||
          MediaQuery.textScalerOf(context).scale(14) > 19;
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            primary,
            const SizedBox(height: 6),
            secondaryBuilder(true),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: primary),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * .44),
            child: secondaryBuilder(false),
          ),
        ],
      );
    },
  );
}
