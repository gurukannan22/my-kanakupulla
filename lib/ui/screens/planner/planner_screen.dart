import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/color_strip.dart';
import '../explore/app_features.dart';
import '../../../domain/gold_loan.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/add_action.dart';
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/amount_dialog.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/k_badge.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/push_page.dart';
import '../../common/sheet_select_field.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../add_account/add_account_screen.dart';
import '../plan_editor/plan_editor.dart';
import '../trackers/tracker_detail_screen.dart';
import 'plan_presentation.dart';
import 'payment_shortfall.dart';
import '../gold_loans/gold_loans_screen.dart';
import 'record_planned_payment_button.dart';
import '../../common/control_animation.dart';
import '../../common/press_scale.dart';
import '../../common/page_tint.dart';
import '../../common/header_block.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import 'upcoming_bill.dart';
import '../../common/row_actions.dart';
import '../../common/dialog_actions.dart';

class PlannerScreen extends ConsumerWidget implements TintedPage {
  const PlannerScreen(this.type, {super.key});
  final PlanType type;

  @override
  Color pageTint(BuildContext context) => featureFor(type).color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final device = ref.watch(deviceServicesProvider);
    final app = ref.watch(bookStateProvider).controller;
    final items = app.items.where((i) => i.type == type).toList()
      ..sort(
        (a, b) =>
            (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)),
      );
    bool closed(PlannerItem item) => item.done || app.planPastMaturity(item);
    final upcoming = items.where((i) => !closed(i)).toList();
    final completed = items.where(closed).toList();
    final estimates = upcoming.where((i) => i.payment.variableAmount).length;
    final total = upcoming.fold(0, (sum, i) => sum + i.amount);
    final addLabel = 'Add ${planItemNames[type]}';
    void edit([PlannerItem? item]) => pushPage(
      context,
      item != null && item.isTracked
          ? TrackerDetailScreen(item.id)
          : PlanEditor(type, existing: item),
    );
    void addEntry() {
      if (type == PlanType.loan) {
        openAddAccount(context, initialType: 'loan');
        return;
      }
      edit();
    }

    final loanAccounts = type == PlanType.loan
        ? app.activeAccounts
              .where(
                (a) =>
                    !app.isMatured(a) &&
                    a.kind == AccountKind.liability &&
                    a.icon != 'card' &&
                    a.cardDetails == null,
              )
              .toList()
        : const <LedgerAccount>[];
    final investmentAccounts = type == PlanType.investment
        ? app.activeAccounts
              .where((a) => !app.isMatured(a) && app.isInvestmentHolding(a))
              .toList()
        : const <LedgerAccount>[];
    final today = DateUtils.dateOnly(DateTime.now());
    final activeGold = type == PlanType.loan && app.workspace == 'me'
        ? (app.goldLoans.where((l) {
            final b = l.balance(today);
            return b.principal + b.interest > 0;
          }).toList()..sort(
            (a, b) => a.terms.last.renewal.compareTo(b.terms.last.renewal),
          ))
        : const <GoldLoan>[];
    final goldTotal = activeGold.fold<int>(0, (s, l) {
      final b = l.balance(today);
      return s + b.principal + b.interest;
    });
    final loanInterest = type == PlanType.loan
        ? upcoming.fold(0, (sum, i) => sum + i.basis)
        : 0;

    Widget buildCard(PlannerItem item) {
      final itemClosed = closed(item);
      final sourceAccount = item.account.isNotEmpty
          ? app.accounts.where((a) => a.id == item.account).firstOrNull
          : null;
      final destinationAccount = item.destinationAccount.isNotEmpty
          ? app.accounts
                .where((a) => a.id == item.destinationAccount)
                .firstOrNull
          : null;
      final boundRepaymentCard = item.repaymentCardId != null
          ? app.activeAccounts
                .where((a) => a.id == item.repaymentCardId)
                .firstOrNull
          : null;

      final accountLine = switch (type) {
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
        if (type == PlanType.investment)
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
      } else if (type == PlanType.loan) {
        amountText = item.amount != 0
            ? (app.showBalance ? planAmount(item.amount) : K.masked)
            : null;
      } else {
        amountText = item.amount != 0 ? planAmount(item.amount) : null;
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
          PlanType.bill ||
          PlanType.loan when isOverdue => 'Overdue · $formatted',
          PlanType.bill || PlanType.loan when isDueToday => 'Due today',
          PlanType.bill || PlanType.card || PlanType.loan => 'Due $formatted',
          _ => formatted,
        };
      }

      final canRemind =
          !(item.isTracked && item.payment.remindDays != null) &&
          !itemClosed &&
          due != null &&
          [
            PlanType.bill,
            PlanType.card,
            PlanType.loan,
            PlanType.warranty,
          ].contains(type);
      final canApplyValuation =
          type == PlanType.investment && item.account.isNotEmpty;
      final canRepay =
          (type == PlanType.loan || type == PlanType.card) && !item.done;
      final canRecordPlan =
          (type == PlanType.bill && !itemClosed) || type == PlanType.template;
      final hasButtons =
          canRemind || canApplyValuation || canRepay || canRecordPlan;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PressInk(
            borderRadius: BorderRadius.circular(K.rSm),
            onTap: () => edit(item),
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
                      onPressed: () => _recordRepayment(context, app, item),
                      child: const Text('Record repayment'),
                    ),
                  if (canRecordPlan) RecordPlannedPaymentButton(item: item),
                  if (canRemind)
                    TextButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final ok =
                              (await device?.scheduleReminder(item)) ?? false;
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                ok ? 'Reminder set for around 9 am.' : 'Choose a future date and allow notifications.',
                              ),
                            ),
                          );
                        } catch (_) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not schedule this reminder.',
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('Remind me'),
                    ),
                ],
              ),
            ),
        ],
      );
    }

    final worth = investmentAccounts.fold<int>(
      0,
      (sum, a) => sum + accountBalance(a, app.transactions),
    );
    final owedOnLoans =
        goldTotal +
        loanAccounts.fold<int>(0, (sum, a) {
          final balance = accountBalance(a, app.transactions);
          return sum + (balance < 0 ? -balance : 0);
        }) +
        total;
    final dueNext = upcoming.map((i) => i.date).nonNulls.firstOrNull;
    final (String, int, String?)? figure = switch (type) {
      PlanType.bill when upcoming.isNotEmpty => (
        'Next payments',
        total,
        estimates == 0
            ? '${upcoming.length} upcoming'
            : 'Known and estimated amounts',
      ),
      PlanType.loan when owedOnLoans > 0 => (
        'Amount owed',
        owedOnLoans,
        !app.showBalance
            ? null
            : [
                if (goldTotal > 0) ...[
                  if (owedOnLoans > goldTotal)
                    'Loans ${planAmount(owedOnLoans - goldTotal)}',
                  'Gold ${planAmount(goldTotal)}',
                ],
                if (loanInterest > 0)
                  'Interest due ${planAmount(loanInterest)}',
              ].join(' · '),
      ),
      PlanType.investment when investmentAccounts.isNotEmpty => (
        'Worth',
        worth,
        '${investmentAccounts.length} investment${investmentAccounts.length == 1 ? '' : 's'}',
      ),
      PlanType.card when upcoming.isNotEmpty => (
        'Statement balance',
        total,
        dueNext == null ? null : 'Due ${planDateLabel(dueNext, now: today)}',
      ),
      _ => null,
    };
    final hero = figure == null
        ? null
        : HeaderFigure(
            label: figure.$1,
            figure: Text(
              app.showBalance ? planAmount(figure.$2) : K.masked,
              style: K.heroAmount,
            ),
            note: figure.$3,
          );

    return SubPage(
      title: planLabels[type]!,
      hero: hero,
      add: AddAction(label: 'Add', tooltip: addLabel, onPressed: addEntry),
      children: [
        if (type == PlanType.bill && app.paymentShortfalls().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: PressInk(
              borderRadius: BorderRadius.circular(K.rMd),
              onTap: () => pushPage(context, const ShortfallsScreen()),
              child: Notice(
                'Review upcoming shortfalls',
                tone: K.noticeWarn,
                icon: Icons.warning_amber_rounded,
              ),
            ),
          ),
        if (type == PlanType.bill && estimates > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: Notice(
              '$estimates payment${estimates == 1 ? '' : 's'} to confirm the amount for',
              tone: K.noticeWarn,
              icon: Icons.edit_note_rounded,
            ),
          ),
        if (type == PlanType.loan && loanAccounts.isNotEmpty) ...[
          SectionTitle('Loan accounts', note: '${loanAccounts.length} active'),
          for (final (index, account) in loanAccounts.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ColorStrip(
                color: accountTileColor(account, index),
                leading: AccountBadge(
                  account,
                  size: 38,
                  radius: 11,
                  color: Color.lerp(
                    accountTileColor(account, index),
                    Colors.white,
                    .22,
                  ),
                ),
                title: account.name,
                subtitle: account.loanType?.label ?? 'Loan',
                amount: app.showBalance
                    ? money(
                        math.max(0, -accountBalance(account, app.transactions)),
                      )
                    : K.masked,
                onTap: () => pushPage(
                  context,
                  AccountDetailScreen(
                    accountId: account.id,
                    workspaceId: app.workspace,
                  ),
                ),
              ),
            ),
          const SizedBox(height: K.s3),
        ],
        if (type == PlanType.loan && app.workspace == 'me') ...[
          SectionTitle(
            'Pledges',
            action: app.goldLoans.isEmpty ? null : 'Gold loans',
            onAction: () => pushPage(context, const GoldLoansScreen()),
          ),
          if (activeGold.isEmpty)
            MenuRow(
              icon: Icons.diamond_outlined,
              color: AppFeature.goldLoans.color,
              title: 'Gold loans',
              subtitle: app.goldLoans.isEmpty
                  ? 'Track gold pledges, interest and payoff plans'
                  : '${app.goldLoans.length} closed',
              onTap: () => pushPage(context, const GoldLoansScreen()),
            ),
          for (final loan in activeGold)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PledgeStrip(loan, app: app),
            ),
          const SizedBox(height: K.s3),
        ],
        if (type == PlanType.investment && investmentAccounts.isNotEmpty) ...[
          MenuGroup(
            title: 'Investments',
            children: [
              for (final (index, account) in investmentAccounts.indexed)
                MenuRow(
                  icon: ledgerAccountIcon(account),
                  leading: AccountBadge(
                    account,
                    size: 42,
                    radius: K.s3,
                    color: accountTileColor(account, index),
                  ),
                  title: account.name,
                  subtitle:
                      account.investmentProduct?.label ??
                      account.termDepositType?.label ??
                      account.goldInvestmentType?.label,
                  value: MoneyLabel(
                    app.showBalance
                        ? money(accountBalance(account, app.transactions))
                        : K.masked,
                    style: K.amount,
                  ),
                  onTap: () => pushPage(
                    context,
                    AccountDetailScreen(
                      accountId: account.id,
                      workspaceId: app.workspace,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => openAddAccount(context, initialType: 'invest'),
            icon: const Icon(Icons.add),
            label: const Text('Add investment'),
          ),
          const SizedBox(height: 20),
          if (items.isNotEmpty)
            SectionTitle('Valuations', note: '${items.length} saved'),
        ],
        if (items.isEmpty && loanAccounts.isEmpty && activeGold.isEmpty) ...[
          EmptyState(
            title: investmentAccounts.isEmpty
                ? planEmpty[type]!.$1
                : 'No valuations yet',
            message: investmentAccounts.isEmpty
                ? planEmpty[type]!.$2
                : 'Record what an investment is worth to see how it grows.',
            icon: planIcons[type]!,
            actionLabel: addLabel,
            onAction: addEntry,
          ),
          if (type == PlanType.investment && investmentAccounts.isEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => openAddAccount(context, initialType: 'invest'),
              icon: const Icon(Icons.add),
              label: const Text('Add investment'),
            ),
          ],
          if (type == PlanType.card) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => openAddAccount(context, initialType: 'card'),
              icon: const Icon(Icons.credit_card_outlined),
              label: const Text('Add credit card'),
            ),
          ],
        ] else if (items.isNotEmpty) ...[
          if (type == PlanType.bill || type == PlanType.loan) ...[
            SectionTitle(
              type == PlanType.loan ? 'Active' : 'Upcoming',
              note: upcoming.isEmpty
                  ? null
                  : '${upcoming.length} ${type == PlanType.loan ? 'active' : 'upcoming'}',
            ),
            if (upcoming.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
                child: Text(
                  type == PlanType.loan
                      ? 'All loans repaid'
                      : 'All scheduled payments completed',
                  style: K.body,
                ),
              ),
            ...divided([for (final item in upcoming) buildCard(item)]),
            if (completed.isNotEmpty) ...[
              const SizedBox(height: K.s3),
              SectionTitle('Completed', note: '${completed.length} closed'),
              ...divided([for (final item in completed) buildCard(item)]),
            ],
          ] else ...[
            if (type != PlanType.investment)
              SectionTitle(
                type == PlanType.card || type == PlanType.warranty
                    ? 'Active'
                    : 'Saved',
                note: '${items.length} saved',
              ),
            ...divided([for (final item in items) buildCard(item)]),
          ],
          if (type == PlanType.investment && investmentAccounts.isEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => openAddAccount(context, initialType: 'invest'),
              icon: const Icon(Icons.add),
              label: const Text('Add investment'),
            ),
          ],
          if (type == PlanType.card) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => openAddAccount(context, initialType: 'card'),
              icon: const Icon(Icons.credit_card_outlined),
              label: const Text('Add credit card'),
            ),
          ],
        ],
      ],
    );
  }

  Future<void> _recordRepayment(
    BuildContext context,
    dynamic app,
    PlannerItem item,
  ) async {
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
                  'This creates a new transfer. If the payment is already in Activity, don’t record it again.',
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
    if (ok != true ||
        !context.mounted ||
        source == null ||
        destination == null) {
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
