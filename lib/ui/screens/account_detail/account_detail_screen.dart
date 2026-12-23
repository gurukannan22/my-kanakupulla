import 'dart:math' as math;

import '../../common/detail_row.dart';

import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../gold_loans/gold_loans_screen.dart';

import 'package:flutter/services.dart';

import '../../../application/app_controller.dart';
import '../../../domain/account_credit.dart';
import '../../../domain/bank_details.dart';
import '../../../domain/card_catalogue.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../../domain/term_deposit.dart';
import '../../common/account_tile_color.dart';
import '../../common/account_identity.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/card_brand.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/glass_app_bar.dart';
import '../../common/k_card.dart';
import '../../common/liquid_backdrop.dart';
import '../../common/pill_choices.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import '../add_sheet/add_sheet.dart';
import 'deposit_maturity_card.dart';
import 'edit_account_screen.dart';
import 'jewellery_advance_card.dart';
import 'rd_progress_card.dart';
import 'investment_payments_card.dart';
import '../../common/amount_field.dart';
import '../../common/full_date.dart';
import '../../common/press_scale.dart';
import '../../common/animated_money.dart';

part 'adjust_option.dart';
part 'balance_history.dart';
part 'bank_details_card.dart';
part 'credit_usage.dart';

String accountTypeLabel(LedgerAccount account) => switch (account.icon) {
  'cash' => 'Cash',
  'card' => 'Credit card',
  'invest' => account.investmentProduct?.label ?? 'Investment',
  'rd' || 'fd' => account.termDepositType?.label ?? 'Investment',
  'gold' => 'Gold',
  'digital-gold' ||
  'gold-etf' ||
  'jewellery' => account.goldInvestmentType?.label ?? 'Gold',
  'loan' => account.loanType?.label ?? 'Loan',
  _ =>
    account.kind == AccountKind.liability
        ? 'Credit / Liability'
        : 'Savings account',
};

class AccountDetailScreen extends ConsumerStatefulWidget {
  const AccountDetailScreen({
    super.key,
    required this.accountId,
    required this.workspaceId,
  });
  final String accountId, workspaceId;

  @override
  ConsumerState<AccountDetailScreen> createState() =>
      _AccountDetailScreenState();
}

class _AccountDetailScreenState extends ConsumerState<AccountDetailScreen> {
  AccountRecordRange _range = AccountRecordRange.all;

  Future<void> _showBalanceAdjustModal(
    BuildContext context,
    AppController app,
    LedgerAccount account,
    int currentPaise,
  ) async {
    final mode = await showSnappyDialog<BalanceAdjustmentMode>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        scrollable: true,
        title: const Text('Adjust balance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AdjustOption(
              title: 'Record balance adjustment',
              subtitle: 'Add a dated entry for the difference. It won’t count as income or spending.',
              onTap: () => Navigator.pop(c, BalanceAdjustmentMode.record),
            ),
            const SizedBox(height: 10),
            _AdjustOption(
              title: 'Change opening balance',
              subtitle: 'Correct the starting balance. Existing entries stay unchanged and no new entry is added.',
              onTap: () => Navigator.pop(c, BalanceAdjustmentMode.opening),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (mode == null || !context.mounted) return;
    final recording = mode == BalanceAdjustmentMode.record;
    var input = '';
    var negative = currentPaise < 0;
    String? conflict;
    final formKey = GlobalKey<FormState>();
    final applied = await showSnappyDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) {
          final parsed = parseRupees(input, allowZero: true);
          final target = parsed == null ? null : (negative ? -parsed : parsed);
          final delta = target == null ? null : target - currentPaise;
          String exact(int amount) => money(amount, showPaise: true);
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 20,
            ),
            scrollable: true,
            title: Text(
              recording
                  ? 'Record balance adjustment'
                  : 'Change opening balance',
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Current balance: ${exact(currentPaise)}'),
                  const SizedBox(height: 12),
                  SegmentedButton<bool>(
                    direction:
                        MediaQuery.sizeOf(c).width - 84 <
                            MediaQuery.textScalerOf(c).scale(13) * 20
                        ? Axis.vertical
                        : Axis.horizontal,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Positive (+)')),
                      ButtonSegment(value: true, label: Text('Negative (−)')),
                    ],
                    selected: {negative},
                    onSelectionChanged: (selection) =>
                        setState(() => negative = selection.first),
                  ),
                  const SizedBox(height: 12),
                  AmountField(
                    initialValue: input,
                    selectAllOnFocus: true,
                    textInputAction: TextInputAction.done,
                    labelText: 'New current balance',
                    onChanged: (value) => setState(() => input = value),
                    validator: (_) => target == null
                        ? 'Enter a rupee amount with up to two decimal places'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  if (input.trim().isEmpty)
                    const Text('Enter a different balance to save.')
                  else if (delta == 0)
                    const Text('The balance is unchanged.')
                  else if (delta != null) ...[
                    Text('New current balance: ${exact(target!)}'),
                    if (recording) ...[
                      Text(
                        'Entry today: ${money(delta, showPaise: true, signed: true)}',
                      ),
                      const Text('Income and spending stay unchanged.'),
                    ] else ...[
                      Text(
                        'Opening balance: ${exact(account.openingPaise)} → '
                        '${exact(account.openingPaise + delta)}',
                      ),
                      const Text('No new entry. Past balances will shift.'),
                    ],
                  ],
                  if (conflict != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      conflict!,
                      style: TextStyle(color: Theme.of(c).colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed:
                    input.trim().isEmpty || delta == 0 || conflict != null
                    ? null
                    : () {
                        if (!formKey.currentState!.validate()) return;
                        try {
                          final changed = app.reconcileAccountBalance(
                            account,
                            expectedBalance: currentPaise,
                            targetPaise: target!,
                            mode: mode,
                          );
                          Navigator.pop(c, changed);
                        } on StateError catch (error) {
                          setState(() => conflict = error.message);
                        }
                      },
                child: Text(
                  recording ? 'Record adjustment' : 'Update opening balance',
                ),
              ),
            ],
          );
        },
      ),
    );
    if (applied == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            recording
                ? 'Balance adjustment recorded.'
                : 'Opening balance updated.',
          ),
        ),
      );
    }
  }

  Future<void> _editAccountDetails(
    BuildContext context,
    LedgerAccount account,
  ) async {
    final deleted = await Navigator.of(context).push<bool>(
      SnappyPageRoute(builder: (_) => EditAccountScreen(account: account)),
    );
    if (deleted == true && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = widget.workspaceId == 'together' && !app.linked
        ? const <LedgerAccount>[]
        : app.ledger.accountsFor(widget.workspaceId);
    final account = accounts.where((a) => a.id == widget.accountId).firstOrNull;
    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Account Detail')),
        body: const Center(child: Text('Account not found.')),
      );
    }
    if (widget.workspaceId == 'me' &&
        app.goldLoans.any((l) => l.id == account.id)) {
      return GoldPledgeScreen(account.id);
    }
    final index = accounts.indexOf(account);
    final transactions = app.ledger.transactionsFor(widget.workspaceId);
    final color = accountTileColor(account, index);
    final txs =
        transactions
            .where((t) => t.postings.any((p) => p.accountId == account.id))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final balance = accountBalance(account, transactions);
    final now = DateTime.now();
    final shown = txs.where((t) => _range.includes(t.date, now)).toList();
    int movement(LedgerTransaction transaction) => transaction.postings
        .where((p) => p.accountId == account.id)
        .fold<int>(0, (sum, p) => sum + p.amountPaise);
    final netMovement = shown.fold<int>(0, (sum, t) => sum + movement(t));
    final card = account.kind == AccountKind.liability && account.icon == 'card'
        ? account.cardDetails ?? const CardDetails()
        : null;
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    final hasFutureRecords = txs.any((t) => !t.date.isBefore(nextDay));
    // The card summary is a through-today view. Balance adjustments still
    // use the full ledger, including future-dated records.
    final cardBalance = card != null && hasFutureRecords
        ? accountBalance(account, txs.where((t) => t.date.isBefore(nextDay)))
        : balance;
    final lastPayment = card == null
        ? null
        : latestCardPayment(
            account,
            accounts,
            txs,
            asOf: nextDay.subtract(const Duration(microseconds: 1)),
          );
    final available = card?.availablePaise(cardBalance);
    final limit = card?.limitPaise;
    final availableFirst =
        card?.showAvailableFirst == true && available != null;
    final mainLabel = card == null
        ? 'Current balance'
        : availableFirst
        ? 'Available credit (est.)'
        : 'Amount owed';
    final mainPaise = card == null
        ? balance
        : availableFirst
        ? available
        : card.owedPaise(cardBalance);
    final monthStart = AccountRecordRange.month.startDate(now);
    final monthStartBalance = accountBalance(
      account,
      txs.where((t) => t.date.isBefore(monthStart)),
    );
    final monthMovement = txs
        .where((t) => AccountRecordRange.month.includes(t.date, now))
        .fold<int>(0, (sum, t) => sum + movement(t));
    final monthPercent = monthStartBalance == 0
        ? null
        : (monthMovement / monthStartBalance.abs()) * 100;
    final movementLabel = monthPercent == null
        ? money(monthMovement, showPaise: true, signed: true)
        : '${monthPercent > 0 ? '+' : ''}${monthPercent.toStringAsFixed(0)}%';

    const figures = [FontFeature.tabularFigures()];
    final investment = app.isInvestmentHolding(account);
    final bankDetails =
        !investment &&
            account.kind == AccountKind.asset &&
            account.icon == 'bank'
        ? account.bankDetails
        : null;
    final product = account.investmentProduct;
    final kindLabel = card != null
        ? cardMetaSubtitle(card) ?? accountTypeLabel(account)
        : product?.label ??
              account.termDepositType?.label ??
              [
                ?bankDetails?.bankName,
                ?bankDetails?.accountType,
              ].join(' · ').ifEmpty(accountTypeLabel(account));
    final showKind =
        kindLabel.trim().toLowerCase() != account.name.trim().toLowerCase();
    String hidden(String text) => app.showBalance ? text : K.masked;

    Widget sectionHeading(String title, {String? trailing}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(title, style: K.title)),
          ),
          if (trailing != null)
            Text(trailing, style: K.small.copyWith(color: K.muted)),
        ],
      ),
    );

    final catalogue =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    final cardBadge = AccountBadge(account, size: 40, radius: 12, color: color);
    final cardArt = card != null
        ? catalogue.match(
            name: account.name,
            bank: bankNameForAccount(account),
            coBrand: card.coBrand,
            catalogueCard: card.catalogueCard,
          )
        : null;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            cardArt?.artworkUrl != null
                ? CardArtwork(
                    cardArt!,
                    width: 68,
                    radius: 7,
                    fallback: cardBadge,
                  )
                : cardBadge,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.name,
                    style: K.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showKind)
                    Text(kindLabel, style: K.small.copyWith(color: K.muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(mainLabel, style: K.small.copyWith(color: K.muted)),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: app.showBalance
                    ? AnimatedMoney(
                        mainPaise,
                        format: (p) => money(p, showPaise: true),
                        style: K.h1.copyWith(fontFeatures: figures),
                        fit: false,
                      )
                    : Text(K.masked, style: K.h1),
              ),
            ),
            if (!investment)
              Tooltip(
                message: 'Adjust balance',
                child: TextButton.icon(
                  onPressed: () =>
                      _showBalanceAdjustModal(context, app, account, balance),
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Adjust'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: K.text,
                  ),
                ),
              ),
          ],
        ),
        if (app.showBalance)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  movementLabel,
                  style: K.bodyStrong.copyWith(
                    fontFeatures: figures,
                    color: monthMovement > 0 ? K.positive : K.text,
                  ),
                ),
                Text('Last 30 days', style: K.small.copyWith(color: K.muted)),
              ],
            ),
          ),
        if (card != null) ...[
          const SizedBox(height: 12),
          Divider(height: 1, color: K.divider),
          const SizedBox(height: 12),
          if (available != null)
            Text(
              availableFirst
                  ? 'Amount owed: ${hidden(money(card.owedPaise(cardBalance), showPaise: true))}'
                  : 'Available credit (est.): ${hidden(money(available, showPaise: true))}',
              style: K.body,
            )
          else
            Text(
              'Add a credit limit to see available credit.',
              style: K.small.copyWith(color: K.muted),
            ),
          if (app.showBalance && cardBalance > 0)
            Text(
              'Credit on card: ${money(cardBalance, showPaise: true)}',
              style: K.small.copyWith(color: K.muted),
            ),
          if (app.showBalance && card.isLowAvailable(cardBalance))
            Text(
              'Low available credit',
              style: K.body.copyWith(color: K.destructive),
            ),
          if (card.billingDay case final day?)
            Text(
              'Billing cycle day: $day',
              style: K.small.copyWith(color: K.muted),
            ),
          if (lastPayment case final payment?) ...[
            Text(
              'Last bill paid: ${fullDate(payment.date.toLocal())}',
              style: K.small.copyWith(color: K.muted),
            ),
            Text(
              'Last bill paid amount: ${hidden(money(payment.amountPaise, showPaise: true))}',
              style: K.small.copyWith(color: K.muted),
            ),
          ] else
            Text(
              'No bank-to-card payments recorded yet.',
              style: K.small.copyWith(color: K.muted),
            ),
          if (card.paymentDue case final date?)
            Text(
              'Payment due: ${fullDate(date)}',
              style: K.small.copyWith(color: K.muted),
            ),
        ],
        if (app.showBalance && hasFutureRecords) ...[
          const SizedBox(height: 8),
          Text(
            card == null ? 'Ledger balance includes future-dated records.' : 'Card figures are through today. Balance adjustments include future-dated records.',
            style: K.small.copyWith(color: K.muted),
          ),
        ],
      ],
    );

    final emptyAccount = Container(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(K.radius),
        border: Border.all(color: K.border),
      ),
      child: Column(
        children: [
          Icon(Icons.receipt_long_outlined, size: 32, color: K.muted),
          const SizedBox(height: 12),
          Text('No records yet', style: K.title, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            investment
                ? 'Confirmed funding and other investment records will appear here.'
                : 'Records you add to ${account.name} appear here, with its balance history.',
            style: K.small.copyWith(color: K.muted),
            textAlign: TextAlign.center,
          ),
          if (!investment) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => showAddSheet(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add record'),
            ),
          ],
        ],
      ),
    );

    return LiquidBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          title: const Text('Account Detail'),
          actions: [
            IconButton(
              tooltip: 'Edit account',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _editAccountDetails(context, account),
            ),
          ],
        ),
        body: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, shown.isEmpty ? 80 : 0),
              sliver: SliverList.list(
                children: [
                  header,
                  const SizedBox(height: 20),
                  if (card != null &&
                      limit != null &&
                      limit > 0 &&
                      app.showBalance) ...[
                    _CreditUsage(
                      owed: card.owedPaise(cardBalance),
                      limit: limit,
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (product != null) ...[
                    if (account.bankDetails?.investmentDescription
                        case final description?)
                      DetailRow(product.descriptionLabel, description),
                    if (account.bankDetails?.investmentReference
                        case final reference?)
                      DetailRow(product.referenceLabel, reference),
                  ],
                  if (bankDetails != null) ...[
                    _BankDetailsCard(details: bankDetails),
                    const SizedBox(height: 20),
                  ] else if (!investment &&
                      account.kind == AccountKind.asset &&
                      account.icon == 'bank') ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _editAccountDetails(context, account),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add bank details'),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (!app.together &&
                      widget.workspaceId == 'me' &&
                      !account.archived &&
                      (!app.isMatured(account) ||
                          app.fundedFixedDepositPrincipal(account) > 0) &&
                      investment) ...[
                    InvestmentPaymentsCard(account: account),
                    const SizedBox(height: 20),
                  ],
                  if (widget.workspaceId == 'me' &&
                      account.icon == 'jewellery') ...[
                    JewelleryAdvanceCard(account: account),
                    const SizedBox(height: 20),
                  ],
                  if (widget.workspaceId == 'me' &&
                      (account.termDepositType != null ||
                          app.accountMaturity(account) != null)) ...[
                    DepositMaturityCard(
                      account: account,
                      onEdit: () => _editAccountDetails(context, account),
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (widget.workspaceId == 'me' &&
                      account.termDepositType == TermDepositType.recurring) ...[
                    RdProgressCard(account: account),
                    const SizedBox(height: 20),
                  ],
                  if (txs.isEmpty)
                    emptyAccount
                  else ...[
                    sectionHeading('Balance history'),
                    PillChoices(
                      options: [
                        for (final range in AccountRecordRange.values)
                          range.label,
                      ],
                      selected: _range.label,
                      onSelected: (value) => setState(() {
                        _range = AccountRecordRange.values.firstWhere(
                          (range) => range.label == value,
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                    if (!app.showBalance)
                      Text(
                        'Balances are hidden.',
                        style: K.small.copyWith(color: K.muted),
                      )
                    else if (shown.isNotEmpty)
                      Builder(
                        builder: (context) {
                          final first = shown.last.date.toLocal();
                          final start = _range == AccountRecordRange.all
                              ? DateTime(first.year, first.month, first.day)
                              : _range.startDate(now);
                          final last = shown.first.date.toLocal();
                          final endDay = last.isAfter(now) ? last : now;
                          final end = DateTime(
                            endDay.year,
                            endDay.month,
                            endDay.day + 1,
                          );
                          var runningBalance = accountBalance(
                            account,
                            txs.where((t) => t.date.isBefore(start)),
                          );
                          final points = [(start, runningBalance)];
                          for (final transaction in shown.reversed) {
                            runningBalance += movement(transaction);
                            points.add((transaction.date, runningBalance));
                          }
                          points.add((end, runningBalance));
                          return _BalanceHistory(points: points);
                        },
                      ),
                    const SizedBox(height: 24),
                    sectionHeading(
                      'Records',
                      trailing: shown.length == 1
                          ? '1 record'
                          : '${shown.length} records',
                    ),
                    if (shown.isNotEmpty && app.showBalance)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Net account movement: ${money(netMovement, showPaise: true, signed: true)}',
                          style: K.small.copyWith(
                            color: K.muted,
                            fontFeatures: figures,
                          ),
                        ),
                      ),
                    if (shown.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: K.surface,
                          borderRadius: BorderRadius.circular(K.radius),
                          border: Border.all(color: K.border),
                        ),
                        child: Text(
                          'No records in this date range.',
                          style: K.body.copyWith(color: K.muted),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            if (shown.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                sliver: SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final isFirst = i == 0;
                    final isLast = i == shown.length - 1;
                    final radius = Radius.circular(K.radius);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: K.surface,
                        borderRadius: BorderRadius.vertical(
                          top: isFirst ? radius : Radius.zero,
                          bottom: isLast ? radius : Radius.zero,
                        ),
                        border: Border(
                          left: BorderSide(color: K.border),
                          right: BorderSide(color: K.border),
                          top: isFirst
                              ? BorderSide(color: K.border)
                              : BorderSide.none,
                          bottom: isLast
                              ? BorderSide(color: K.border)
                              : BorderSide.none,
                        ),
                      ),
                      child: TxRow(shown[i], showDivider: i > 0),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
