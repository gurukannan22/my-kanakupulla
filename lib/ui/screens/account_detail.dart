import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/account_credit.dart';
import '../../domain/ledger.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../domain/money.dart';
import 'card_fields.dart';

const walletTileColors = [
  Color(0xFFD9822B),
  Color(0xFF1F8A70),
  Color(0xFF1D70B8),
  Color(0xFFB83B5E),
  Color(0xFF53488D),
  Color(0xFF1E56A0),
  Color(0xFF7B3FA0),
  Color(0xFF0E7C86),
  Color(0xFF2D6A4F),
  Color(0xFFC85A32),
  Color(0xFF475569),
];

Color accountTileColor(LedgerAccount account, int index) {
  if (account.colorValue != null) return Color(account.colorValue!);
  return switch (account.icon) {
    'cash' => const Color(0xFFD9822B),
    'card' => const Color(0xFF433878),
    'invest' => const Color(0xFF2D6A4F),
    'gold' => const Color(0xFFCA7A22),
    'loan' => const Color(0xFFB83B5E),
    _ => walletTileColors[index % walletTileColors.length],
  };
}

String accountTypeLabel(LedgerAccount account) => switch (account.icon) {
  'cash' => 'Cash',
  'card' => 'Credit card',
  'invest' => 'Investment',
  'gold' => 'Gold',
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
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = widget.workspaceId == 'together' && !app.linked
        ? const <LedgerAccount>[]
        : app.repo.accountsFor(widget.workspaceId);
    final account = accounts.where((a) => a.id == widget.accountId).firstOrNull;
    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Account Detail')),
        body: const Center(child: Text('Account not found.')),
      );
    }
    final index = accounts.indexOf(account);
    final transactions = app.repo.transactionsFor(widget.workspaceId);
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
        ? 'CURRENT BALANCE'
        : availableFirst
        ? 'AVAILABLE CREDIT (EST.)'
        : 'AMOUNT OWED';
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
              padding: EdgeInsets.fromLTRB(
                K.pad,
                8,
                K.pad,
                shown.isEmpty ? 80 : 0,
              ),
              sliver: SliverList.list(
                children: [
                  KCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color.alphaBlend(
                                      Colors.black.withValues(alpha: .18),
                                      color,
                                    ),
                                    Color.alphaBlend(
                                      Colors.black.withValues(alpha: .28),
                                      color,
                                    ),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Icon(
                                accountIcon(account.icon),
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(account.name, style: K.h3),
                                  Text(
                                    card?.providerBank ??
                                        accountTypeLabel(account),
                                    style: K.label,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(mainLabel, style: K.eyebrow),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  app.showBalance
                                      ? money(mainPaise, showPaise: true)
                                      : '₹ ••••',
                                  style: K.h1,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Adjust balance',
                              icon: const Icon(Icons.edit, size: 20),
                              onPressed: () => _showBalanceAdjustModal(
                                context,
                                app,
                                account,
                                balance,
                              ),
                            ),
                          ],
                        ),
                        if (card != null) ...[
                          if (available != null)
                            Text(
                              app.showBalance
                                  ? availableFirst
                                        ? 'Amount owed: ${money(card.owedPaise(cardBalance), showPaise: true)}'
                                        : 'Available credit (est.): ${money(available, showPaise: true)}'
                                  : availableFirst
                                  ? 'Amount owed: ₹ ••••'
                                  : 'Available credit (est.): ₹ ••••',
                              style: K.body,
                            )
                          else
                            Text(
                              'Add a credit limit to see available credit.',
                              style: K.label,
                            ),
                          if (app.showBalance && cardBalance > 0)
                            Text(
                              'Credit on card: ${money(cardBalance, showPaise: true)}',
                              style: K.label,
                            ),
                          if (app.showBalance &&
                              card.isLowAvailable(cardBalance))
                            Text(
                              'Low available credit',
                              style: K.body.copyWith(color: K.destructive),
                            ),
                          if (card.billingDay case final day?)
                            Text('Billing cycle day: $day', style: K.label),
                          if (lastPayment case final payment?) ...[
                            Text(
                              'Last bill paid: ${MaterialLocalizations.of(context).formatMediumDate(payment.date.toLocal())}',
                              style: K.label,
                            ),
                            Text(
                              'Last bill paid amount: ${app.showBalance ? money(payment.amountPaise, showPaise: true) : '₹ ••••'}',
                              style: K.label,
                            ),
                          ] else
                            Text(
                              'No bank-to-card payments recorded yet.',
                              style: K.label,
                            ),
                          if (card.paymentDue case final date?)
                            Text(
                              'Payment due: ${MaterialLocalizations.of(context).formatMediumDate(date)}',
                              style: K.label,
                            ),
                        ],
                        if (app.showBalance) ...[
                          if (hasFutureRecords) ...[
                            const SizedBox(height: 8),
                            Text(
                              card == null
                                  ? 'Ledger balance includes future-dated records.'
                                  : 'Card figures are through today. Balance adjustments include future-dated records.',
                              style: K.small,
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('Last 30 days', style: K.label),
                              Text(
                                movementLabel,
                                style: K.h3.copyWith(
                                  color: monthMovement < 0
                                      ? K.destructive
                                      : monthMovement > 0
                                      ? K.positive
                                      : K.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (card != null &&
                      limit != null &&
                      limit > 0 &&
                      app.showBalance) ...[
                    _CreditUsage(
                      owed: card.owedPaise(cardBalance),
                      limit: limit,
                    ),
                    const SizedBox(height: 16),
                  ],
                  const SectionTitle('Balance history'),
                  ChipRow(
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
                    KCard(child: Text('Balances are hidden.', style: K.body))
                  else if (shown.isEmpty)
                    KCard(
                      child: Text(
                        'No balance activity in this date range.',
                        style: K.body,
                      ),
                    )
                  else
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
                  const SizedBox(height: 16),
                  SectionTitle(
                    'Last records',
                    subtitle: shown.length == 1
                        ? '1 entry'
                        : '${shown.length} entries',
                  ),
                  if (shown.isNotEmpty && app.showBalance)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Net account movement: ${money(netMovement, showPaise: true, signed: true)}',
                        style: K.label,
                      ),
                    ),
                  if (shown.isEmpty)
                    KCard(
                      child: Text(
                        txs.isEmpty
                            ? 'No records for this account yet.'
                            : 'No records in this date range.',
                      ),
                    ),
                ],
              ),
            ),
            if (shown.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, 80),
                sliver: SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final isFirst = i == 0;
                    final isLast = i == shown.length - 1;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.vertical(
                          top: isFirst
                              ? const Radius.circular(K.radius)
                              : Radius.zero,
                          bottom: isLast
                              ? const Radius.circular(K.radius)
                              : Radius.zero,
                        ),
                        border: Border(
                          left: const BorderSide(color: K.border),
                          right: const BorderSide(color: K.border),
                          top: isFirst
                              ? const BorderSide(color: K.border)
                              : BorderSide.none,
                          bottom: isLast
                              ? const BorderSide(color: K.border)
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

class _CreditUsage extends StatelessWidget {
  const _CreditUsage({required this.owed, required this.limit});

  final int owed, limit;

  @override
  Widget build(BuildContext context) {
    final usage = owed / limit;
    final percent = '${(usage * 100).toStringAsFixed(1)}%';
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Credit limit usage', style: K.h3),
          const SizedBox(height: 6),
          Text(
            '${money(owed, showPaise: true)} used of ${money(limit, showPaise: true)}',
            style: K.body,
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: usage.clamp(0.0, 1.0),
            minHeight: 10,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: K.sage.bg,
            color: owed > limit ? K.destructive : K.navActive,
            semanticsLabel: 'Credit limit used',
            semanticsValue: percent,
          ),
          const SizedBox(height: 6),
          Text(
            owed > limit ? '$percent used · Over limit' : '$percent used',
            style: K.label,
          ),
        ],
      ),
    );
  }
}

class _BalanceHistory extends StatelessWidget {
  const _BalanceHistory({required this.points});

  final List<(DateTime, int)> points;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    final start = points.first;
    final end = points.last;
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ledger balance', style: K.label),
          Text(money(end.$2, showPaise: true), style: K.h3),
          const SizedBox(height: 10),
          Semantics(
            image: true,
            label:
                'Balance history from ${money(start.$2, showPaise: true)} to ${money(end.$2, showPaise: true)}',
            child: RepaintBoundary(
              child: SizedBox(
                width: double.infinity,
                height: 112,
                child: CustomPaint(painter: _BalanceHistoryPainter(points)),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                '${dates.formatShortDate(start.$1)} · ${money(start.$2, showPaise: true)}',
                style: K.small,
              ),
              Text(
                dates.formatShortDate(
                  DateTime(end.$1.year, end.$1.month, end.$1.day - 1),
                ),
                style: K.small,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceHistoryPainter extends CustomPainter {
  const _BalanceHistoryPainter(this.points);

  final List<(DateTime, int)> points;

  @override
  void paint(Canvas canvas, Size size) {
    final low = points.map((point) => point.$2).reduce(math.min);
    final high = points.map((point) => point.$2).reduce(math.max);
    final start = points.first.$1;
    final duration = points.last.$1.difference(start).inMicroseconds;
    final grid = Paint()..color = K.border;
    for (final fraction in [.1, .5, .9]) {
      final y = size.height * fraction;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    double yFor(int amount) =>
        size.height *
        (high == low ? .5 : .9 - .8 * (amount - low) / (high - low));

    var y = yFor(points.first.$2);
    final line = Path()..moveTo(0, y);
    for (final (date, amount) in points.skip(1)) {
      final x = size.width * date.difference(start).inMicroseconds / duration;
      line.lineTo(x, y);
      y = yFor(amount);
      line.lineTo(x, y);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = K.navActive
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      Offset(size.width - 3, y),
      3,
      Paint()..color = K.navActive,
    );
  }

  @override
  bool shouldRepaint(_BalanceHistoryPainter oldDelegate) =>
      oldDelegate.points != points;
}

class _AdjustOption extends StatelessWidget {
  const _AdjustOption({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: K.soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: K.h3),
          const SizedBox(height: 4),
          Text(subtitle, style: K.body),
        ],
      ),
    ),
  );
}
