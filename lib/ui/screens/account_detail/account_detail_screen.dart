import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../application/app_controller.dart';
import '../../../domain/account_credit.dart';
import '../../../domain/bank_details.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../common/account_tile_color.dart';
import '../../common/app_scope.dart';
import '../../common/bank_fields.dart';
import '../../common/bank_logo.dart';
import '../../common/card_fields.dart';
import '../../common/glass_app_bar.dart';
import '../../common/k_card.dart';
import '../../common/ledger_icons.dart';
import '../../common/liquid_backdrop.dart';
import '../../common/pill_choices.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import '../add_sheet/add_sheet.dart';
import 'deposit_maturity_card.dart';
import 'jewellery_advance_card.dart';

part 'adjust_option.dart';
part 'balance_history.dart';
part 'bank_details_card.dart';
part 'credit_usage.dart';

String accountTypeLabel(LedgerAccount account) => switch (account.icon) {
  'cash' => 'Cash',
  'card' => 'Credit card',
  'invest' => 'Investment',
  'gold' => 'Gold',
  'jewellery' => 'Jewellery advance',
  'loan' => 'Loan',
  _ =>
    account.kind == AccountKind.liability
        ? 'Credit / Liability'
        : 'Savings account',
};

class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({
    super.key,
    required this.accountId,
    required this.workspaceId,
  });
  final String accountId, workspaceId;

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  AccountRecordRange _range = AccountRecordRange.all;

  Future<void> _showBalanceAdjustModal(
    BuildContext context,
    AppController app,
    LedgerAccount account,
    int currentPaise,
  ) async {
    final mode = await showDialog<BalanceAdjustmentMode>(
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
    final magnitude = currentPaise.abs();
    var input =
        '${magnitude ~/ 100}.${(magnitude % 100).toString().padLeft(2, '0')}';
    var negative = currentPaise < 0;
    String? conflict;
    final formKey = GlobalKey<FormState>();
    final applied = await showDialog<bool>(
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
                  TextFormField(
                    initialValue: input,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Target current balance',
                      prefixText: '₹ ',
                    ),
                    onChanged: (value) => setState(() => input = value),
                    validator: (_) => target == null
                        ? 'Enter a rupee amount with up to two decimal places'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  if (delta == 0)
                    const Text('No change to save.')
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
                onPressed: delta == 0 || conflict != null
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
    AppController app,
    LedgerAccount account,
  ) async {
    var newName = account.name;
    var icon = account.icon;
    var colorValue = account.colorValue;
    var archived = account.archived;
    final card = CardDetailsDraft(account.cardDetails);
    final bank = BankDetailsDraft(account.bankDetails);
    final key = GlobalKey<FormState>();
    final save = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: const Text('Edit account'),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    initialValue: newName,
                    onChanged: (value) => newName = value,
                    decoration: InputDecoration(
                      labelText: icon == 'card' ? 'Card name' : 'Account name',
                    ),
                    validator: (s) =>
                        (s ?? '').trim().isEmpty ? 'Enter a name' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: icon,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [
                      for (final type in {
                        'bank': 'Bank / Savings',
                        'cash': 'Cash',
                        'card': 'Credit card',
                        'invest': 'Investments',
                        'gold': 'Gold',
                        if (account.icon == 'jewellery')
                          'jewellery': 'Jewellery advance',
                        'loan': 'Loan',
                        // Preserve an older account type unless the owner chooses another.
                        if (!const {
                          'bank',
                          'cash',
                          'card',
                          'invest',
                          'gold',
                          'loan',
                        }.contains(account.icon))
                          account.icon: 'Existing type',
                      }.entries)
                        DropdownMenuItem(
                          value: type.key,
                          child: Text(
                            type.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => icon = v ?? icon),
                  ),
                  const SizedBox(height: 14),
                  if (account.kind == AccountKind.liability &&
                      icon == 'card') ...[
                    CardFields(draft: card, onChanged: () => setState(() {})),
                    const SizedBox(height: 14),
                  ],
                  if (account.kind == AccountKind.asset && icon == 'bank') ...[
                    BankFields(draft: bank, onChanged: () => setState(() {})),
                    const SizedBox(height: 14),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Archive account'),
                    subtitle: const Text(
                      'Keep history; hide from new records.',
                    ),
                    value: archived,
                    onChanged: (value) => setState(() => archived = value),
                  ),
                  Text('Tile color', style: K.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final col in walletTileColors)
                        InkWell(
                          onTap: () =>
                              setState(() => colorValue = col.toARGB32()),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: col,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colorValue == col.toARGB32()
                                    ? K.text
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(c, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (save == true && context.mounted) {
      app.editAccount(
        account,
        newName,
        account.openingPaise,
        icon: icon,
        colorValue: colorValue,
        archived: archived,
        cardDetails: account.kind == AccountKind.liability && icon == 'card'
            ? card.build()
            : null,
        // Leaving the Bank type removes the details; an empty draft clears.
        bankDetails: account.kind == AccountKind.asset && icon == 'bank'
            ? bank.build()
            : const BankDetails(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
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
    final bankDetails =
        account.kind == AccountKind.asset && account.icon == 'bank'
        ? account.bankDetails
        : null;
    final kindLabel =
        card?.providerBank ??
        [
          ?bankDetails?.bankName,
          ?bankDetails?.accountType,
        ].join(' · ').ifEmpty(accountTypeLabel(account));
    final showKind =
        kindLabel.trim().toLowerCase() != account.name.trim().toLowerCase();
    final dates = MaterialLocalizations.of(context);
    String hidden(String text) => app.showBalance ? text : '₹ ••••';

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

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (bankDetails?.bankName case final bank?)
              BankLogo(bank, size: 40, radius: 12)
            else
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  accountIcon(account.icon),
                  color: Colors.white,
                  size: 22,
                ),
              ),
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
                child: Text(
                  hidden(money(mainPaise, showPaise: true)),
                  style: K.h1.copyWith(fontFeatures: figures),
                ),
              ),
            ),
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
              'Last bill paid: ${dates.formatMediumDate(payment.date.toLocal())}',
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
              'Payment due: ${dates.formatMediumDate(date)}',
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
            'Records you add to ${account.name} appear here, with its balance history.',
            style: K.small.copyWith(color: K.muted),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => showAddSheet(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add record'),
          ),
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
              onPressed: () => _editAccountDetails(context, app, account),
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
                  if (bankDetails != null) ...[
                    _BankDetailsCard(details: bankDetails),
                    const SizedBox(height: 20),
                  ] else if (account.kind == AccountKind.asset &&
                      account.icon == 'bank') ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () =>
                            _editAccountDetails(context, app, account),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add bank details'),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (widget.workspaceId == 'me' &&
                      account.icon == 'jewellery') ...[
                    JewelleryAdvanceCard(account: account),
                    const SizedBox(height: 20),
                  ],
                  if (widget.workspaceId == 'me' &&
                      account.kind == AccountKind.asset &&
                      (account.icon == 'bank' ||
                          account.icon == 'invest' ||
                          app.accountMaturity(account) != null)) ...[
                    DepositMaturityCard(account: account),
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
