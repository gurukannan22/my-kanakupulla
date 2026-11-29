import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';
import 'add_sheet.dart' show parseRupees;

const walletTileColors = [
  Color(0xFFE89D3C),
  Color(0xFF5B9E96),
  Color(0xFF57B5D1),
  Color(0xFF9E2B57),
  Color(0xFF6C4F42),
  Color(0xFF2A64B8),
  Color(0xFF8B42BA),
  Color(0xFF3485D6),
  Color(0xFF6A2C91),
  Color(0xFF487E3C),
  Color(0xFF3B7D8C),
  Color(0xFFDE782B),
  Color(0xFF8D949E),
];

Color accountTileColor(LedgerAccount account, int index) {
  if (account.colorValue != null) return Color(account.colorValue!);
  return switch (account.icon) {
    'cash' => const Color(0xFFE89D3C),
    'card' => const Color(0xFF2A64B8),
    'invest' => const Color(0xFF487E3C),
    'gold' => const Color(0xFFDE782B),
    'loan' => const Color(0xFF9E2B57),
    _ => walletTileColors[index % walletTileColors.length],
  };
}

String accountTypeLabel(LedgerAccount account) => switch (account.icon) {
  'cash' => 'Cash',
  'card' => 'Credit card',
  'invest' => 'Investment',
  'gold' => 'Gold',
  'loan' => 'Loan',
  _ => account.kind == AccountKind.liability ? 'Credit / Liability' : 'Savings account',
};

class AccountDetailScreen extends StatelessWidget {
  const AccountDetailScreen({super.key, required this.accountId});
  final String accountId;

  Future<void> _showBalanceAdjustModal(
    BuildContext context,
    AppController app,
    LedgerAccount account,
    int currentPaise,
  ) async {
    final mode = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Choose how to adjust your balance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AdjustOption(
              title: 'Adjust by record',
              subtitle:
                  'Write the correct balance and Kanakupulla will create a correction record for it. Use this if you\'ve forgotten to track just a few expenses.',
              onTap: () => Navigator.pop(c, 'record'),
            ),
            const SizedBox(height: 10),
            _AdjustOption(
              title: 'Change initial balance',
              subtitle:
                  'Write the correct balance and Kanakupulla will change the initial balance on your account. Use this if you haven\'t tracked for a long time.',
              onTap: () => Navigator.pop(c, 'initial'),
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
    final ctrl = TextEditingController(
      text:
          '${currentPaise.abs() ~/ 100}.${(currentPaise.abs() % 100).toString().padLeft(2, '0')}',
    );
    var isNegative =
        currentPaise < 0 ||
        (currentPaise == 0 && account.kind == AccountKind.liability);
    final key = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: Text(
            mode == 'record' ? 'Correct balance' : 'New current balance',
          ),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Positive (+)')),
                    ButtonSegment(value: true, label: Text('Owed (-)')),
                  ],
                  selected: {isNegative},
                  onSelectionChanged: (s) =>
                      setState(() => isNegative = s.first),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Target balance',
                    prefixText: '₹ ',
                  ),
                  validator: (s) {
                    final v = (s ?? '').trim();
                    if (RegExp(r'^0+(?:\.0{1,2})?$').hasMatch(v)) return null;
                    return parseRupees(v) == null ? 'Enter an amount' : null;
                  },
                ),
              ],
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
    final rawText = ctrl.text.trim();
    ctrl.dispose();
    if (confirmed != true || !context.mounted) return;
    final absPaise = RegExp(r'^0+(?:\.0{1,2})?$').hasMatch(rawText)
        ? 0
        : (parseRupees(rawText) ?? 0);
    final target = isNegative ? -absPaise : absPaise;
    if (mode == 'record') {
      app.adjustBalanceByRecord(account, target);
    } else {
      app.changeInitialBalance(account, target);
    }
  }

  Future<void> _editAccountDetails(
    BuildContext context,
    AppController app,
    LedgerAccount account,
  ) async {
    final nameCtrl = TextEditingController(text: account.name);
    var icon = account.icon;
    var colorValue = account.colorValue;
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
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Account name'),
                    validator: (s) =>
                        (s ?? '').trim().isEmpty ? 'Enter a name' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: icon,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: Text('Bank / Savings')),
                      DropdownMenuItem(value: 'cash', child: Text('Cash')),
                      DropdownMenuItem(value: 'card', child: Text('Credit card')),
                      DropdownMenuItem(value: 'invest', child: Text('Investments')),
                      DropdownMenuItem(value: 'gold', child: Text('Gold')),
                      DropdownMenuItem(value: 'loan', child: Text('Loan')),
                    ],
                    onChanged: (v) => setState(() => icon = v ?? icon),
                  ),
                  const SizedBox(height: 14),
                  Text('Tile color', style: K.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final col in walletTileColors)
                        InkWell(
                          onTap: () => setState(() => colorValue = col.toARGB32()),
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
    final newName = nameCtrl.text;
    nameCtrl.dispose();
    if (save == true && context.mounted) {
      app.editAccount(
        account,
        newName,
        account.openingPaise,
        icon: icon,
        colorValue: colorValue,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final account = app.accounts.where((a) => a.id == accountId).firstOrNull;
    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Account Detail')),
        body: const Center(child: Text('Account not found.')),
      );
    }
    final index = app.accounts.indexOf(account);
    final color = accountTileColor(account, index);
    final txs = app.transactions
        .where((t) => t.postings.any((p) => p.accountId == account.id))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final balance = accountBalance(account, app.transactions);
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final recentDelta = txs
        .where((t) => !t.date.isBefore(cutoff))
        .fold<int>(
          0,
          (sum, t) =>
              sum +
              t.postings
                  .where((p) => p.accountId == account.id)
                  .fold<int>(0, (s, p) => s + p.amountPaise),
        );
    final priorBalance = balance - recentDelta;
    final pct = priorBalance == 0
        ? (recentDelta == 0 ? 0.0 : (recentDelta > 0 ? 100.0 : -100.0))
        : (recentDelta / priorBalance.abs()) * 100;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Account Detail'),
        actions: [
          IconButton(
            tooltip: 'Edit account',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _editAccountDetails(context, app, account),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(K.pad, 8, K.pad, 80),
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
                        color: color,
                        borderRadius: BorderRadius.circular(12),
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
                          Text(accountTypeLabel(account), style: K.label),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('TODAY', style: K.eyebrow),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              app.showBalance ? money(balance) : '₹ ••••',
                              style: K.h1,
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Adjust balance',
                              icon: const Icon(Icons.edit, size: 18),
                              onPressed: () => _showBalanceAdjustModal(
                                context,
                                app,
                                account,
                                balance,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Last 30 days', style: K.label),
                        const SizedBox(height: 4),
                        Text(
                          '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(0)}%',
                          style: K.h3.copyWith(
                            color: pct >= 0 ? K.positive : K.destructive,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionTitle('Last records', subtitle: '${txs.length} entries'),
          const SizedBox(height: 8),
          if (txs.isEmpty)
            const KCard(child: Text('No records for this account yet.'))
          else
            KCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < txs.length; i++)
                    TxRow(txs[i], showDivider: i > 0),
                ],
              ),
            ),
        ],
      ),
    );
  }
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

