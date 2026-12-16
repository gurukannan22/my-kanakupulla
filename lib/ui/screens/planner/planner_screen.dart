import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/gold_loan.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planned_payment.dart';
import '../../../domain/planner.dart';
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/amount_dialog.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/eyebrow.dart';
import '../../common/k_badge.dart';
import '../../common/k_card.dart';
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
import 'plan_presentation.dart';
import 'payment_shortfall.dart';
import '../gold_loans/gold_loans_screen.dart';
import 'record_planned_payment_button.dart';

class PlannerScreen extends ConsumerWidget {
  const PlannerScreen(this.type, {super.key});
  final PlanType type;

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
    final addLabel = type == PlanType.bill
        ? 'Add payment'
        : type == PlanType.loan
        ? 'Add loan'
        : 'Add entry';
    void edit([PlannerItem? item]) =>
        pushPage(context, PlanEditor(type, existing: item));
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
        ? app.goldLoans.where((l) {
            final b = l.balance(today);
            return b.principal + b.interest > 0;
          }).toList()
        : const <GoldLoan>[];
    final goldTotal = activeGold.fold<int>(0, (s, l) {
      final b = l.balance(today);
      return s + b.principal + b.interest;
    });
    final goldDueSoon = activeGold.any(
      (l) => !l.terms.last.renewal.isAfter(today.add(const Duration(days: 30))),
    );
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
      final badgeAccount = item.repaymentCardId != null
          ? boundRepaymentCard
          : destinationAccount ?? sourceAccount;
      final tone = itemClosed
          ? Tone(K.soft, K.muted)
          : (item.isTransfer ? K.blue : K.notice);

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
        if (item.payment.everyDays > 0)
          'Every ${item.payment.everyDays} days'
        else if (item.interval > 0 && item.payment.preset != PaymentPreset.fd)
          item.interval == 1 ? 'Monthly' : 'Every ${item.interval} months',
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

      return KCard(
        padding: EdgeInsets.zero,
        borderColor: isOverdue
            ? K.destructive.withValues(alpha: .45)
            : K.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => edit(item),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (badgeAccount != null)
                      AccountBadge(
                        badgeAccount,
                        size: 40,
                        radius: 10,
                        preset: item.payment.preset,
                      )
                    else
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: tone.bg,
                          borderRadius: BorderRadius.circular(K.rSm),
                        ),
                        child: Icon(
                          item.isTransfer
                              ? Icons.swap_horiz_rounded
                              : planIcons[type]!,
                          size: 20,
                          color: tone.fg,
                        ),
                      ),
                    const SizedBox(width: 12),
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
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 2),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: K.muted,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (type == PlanType.shopping) ...[
              const Divider(height: 1),
              CheckboxListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                title: const Text('Purchased'),
                value: item.done,
                onChanged: (_) => app.saveItem(item.advance()),
              ),
            ],
            if (hasButtons) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    alignment: canRemind && canRecordPlan
                        ? WrapAlignment.spaceBetween
                        : WrapAlignment.start,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (canRemind)
                        TextButton.icon(
                          icon: const Icon(
                            Icons.notifications_outlined,
                            size: 18,
                          ),
                          label: const Text('Remind on due date'),
                          style: TextButton.styleFrom(
                            foregroundColor: K.muted,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              final ok =
                                  (await device?.scheduleReminder(item)) ??
                                  false;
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
                        ),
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
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return SubPage(
      eyebrow: app.together ? 'Together' : null,
      title: planLabels[type]!,
      actions: [
        if (type == PlanType.bill && app.paymentShortfalls().isNotEmpty)
          IconButton(
            tooltip: 'Review upcoming shortfalls',
            icon: Icon(Icons.warning_amber_rounded, color: K.badgeAmber.fg),
            onPressed: () => pushPage(context, const ShortfallsScreen()),
          ),
        IconButton(
          tooltip: addLabel,
          onPressed: addEntry,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
      children: [
        if (type == PlanType.loan && app.workspace == 'me') ...[
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 9),
            child: Eyebrow('PLEDGES'),
          ),
          KCard(
            padding: EdgeInsets.zero,
            borderColor: goldDueSoon
                ? K.badgeAmber.fg.withValues(alpha: .45)
                : K.border,
            child: MenuRow(
              icon: Icons.diamond_outlined,
              color: const Color(0xffb57614),
              title: 'Gold loans',
              subtitle: app.goldLoans.isEmpty
                  ? 'Track gold pledges, interest and payoff plans'
                  : '${activeGold.length} active${app.goldLoans.length > activeGold.length ? ' · ${app.goldLoans.length - activeGold.length} closed' : ''}${goldDueSoon ? ' · Renewal due' : ''}',
              value: activeGold.isEmpty
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        MoneyLabel(
                          app.showBalance ? planAmount(goldTotal) : K.masked,
                          style: K.amount,
                        ),
                        if (goldDueSoon) ...[
                          const SizedBox(height: 4),
                          KBadge('Renewal due', tone: K.badgeAmber),
                        ],
                      ],
                    ),
              onTap: () => pushPage(context, const GoldLoansScreen()),
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (type == PlanType.loan && loanAccounts.isNotEmpty) ...[
          MenuGroup(
            title: 'Loan accounts',
            borderColor: K.border,
            children: [
              for (final (index, account) in loanAccounts.indexed)
                Builder(
                  builder: (context) {
                    final balance = accountBalance(account, app.transactions);
                    final owed = balance < 0 ? -balance : 0;
                    return MenuRow(
                      icon: ledgerAccountIcon(account),
                      leading: AccountBadge(
                        account,
                        size: 34,
                        radius: K.rSm,
                        color: accountTileColor(account, index),
                      ),
                      title: account.name,
                      subtitle: account.loanType?.label ?? 'Loan',
                      value: MoneyLabel(
                        app.showBalance ? money(owed) : K.masked,
                      ),
                      onTap: () => pushPage(
                        context,
                        AccountDetailScreen(
                          accountId: account.id,
                          workspaceId: app.workspace,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (type == PlanType.investment && investmentAccounts.isNotEmpty) ...[
          MenuGroup(
            title: 'Investments',
            borderColor: K.border,
            children: [
              for (final (index, account) in investmentAccounts.indexed)
                MenuRow(
                  icon: ledgerAccountIcon(account),
                  leading: AccountBadge(
                    account,
                    size: 34,
                    radius: K.rSm,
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
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 9),
              child: Eyebrow('VALUATIONS'),
            ),
        ],
        if (items.isEmpty && loanAccounts.isEmpty) ...[
          EmptyState(
            title: type == PlanType.loan
                ? 'No personal loans yet'
                : type == PlanType.investment && investmentAccounts.isEmpty
                ? 'No investments or valuations yet'
                : 'No entries yet',
            message: type == PlanType.loan
                ? 'Add an EMI, personal, or vehicle loan to track principal, interest, and repayments.'
                : type == PlanType.investment && investmentAccounts.isEmpty
                ? 'Add an investment account or record a valuation entry to track it here.'
                : 'Add your first item in ${planLabels[type]!.toLowerCase()} to track it here.',
            icon: type == PlanType.loan
                ? Icons.request_quote_outlined
                : Icons.event_note_outlined,
            actionLabel: type == PlanType.investment ? 'Add valuation' : addLabel,
            onAction: addEntry,
          ),
          if (type == PlanType.card) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => openAddAccount(context, initialType: 'card'),
              icon: const Icon(Icons.credit_card_outlined),
              label: const Text('Add credit card'),
            ),
          ],
        ] else if (items.isEmpty && type == PlanType.loan)
          FilledButton.icon(
            onPressed: addEntry,
            icon: const Icon(Icons.add),
            label: Text(addLabel),
          )
        else ...[
          if (type == PlanType.bill || type == PlanType.loan) ...[
            KCard(
              borderColor: K.border,
              padding: const EdgeInsets.all(14),
              child: _ResponsiveHeaderPair(
                primary: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type == PlanType.loan
                          ? (upcoming.isEmpty
                                ? 'All loans repaid'
                                : 'Active loans')
                          : (estimates == 0
                                ? 'Next payments'
                                : 'Known and estimated amounts'),
                      style: K.bodyStrong,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      type == PlanType.loan
                          ? (upcoming.isEmpty
                                ? '${completed.length} closed'
                                : '${upcoming.length} active${completed.isEmpty ? '' : ' · ${completed.length} closed'}${app.showBalance && loanInterest > 0 ? ' · Interest ${planAmount(loanInterest)}' : ''}')
                          : (upcoming.isEmpty
                                ? 'All scheduled payments completed'
                                : '${upcoming.length} upcoming'),
                      style: K.small,
                    ),
                  ],
                ),
                secondaryBuilder: (stacked) => upcoming.isEmpty
                    ? const SizedBox.shrink()
                    : MoneyLabel(
                        app.showBalance ? planAmount(total) : K.masked,
                        style: K.h2,
                      ),
              ),
            ),
            if (type == PlanType.bill && estimates > 0) ...[
              const SizedBox(height: 10),
              Notice(
                '$estimates payment${estimates == 1 ? '' : 's'} to confirm the amount for',
                tone: K.noticeWarn,
                icon: Icons.edit_note_rounded,
              ),
            ],
            const SizedBox(height: 18),
            if (upcoming.isNotEmpty) ...[
              if (completed.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Eyebrow(type == PlanType.loan ? 'Active' : 'Upcoming'),
                ),
              ],
              for (var i = 0; i < upcoming.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                buildCard(upcoming[i]),
              ],
            ],
            if (completed.isNotEmpty) ...[
              if (upcoming.isNotEmpty) const SizedBox(height: 20),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 10),
                child: Eyebrow('Completed'),
              ),
              for (var i = 0; i < completed.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                buildCard(completed[i]),
              ],
            ],
          ] else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              buildCard(items[i]),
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
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: addEntry,
            icon: const Icon(Icons.add),
            label: Text(
              type == PlanType.investment ? 'Add valuation' : addLabel,
            ),
          ),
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
    final ok = await showDialog<bool>(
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
