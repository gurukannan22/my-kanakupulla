import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/debt.dart';
import '../../domain/money.dart';
import '../theme.dart';
import '../widgets.dart';
import 'add_sheet.dart' show parseRupees;
import 'planner.dart' show confirmRemoval;

class DebtsScreen extends StatelessWidget {
  const DebtsScreen({super.key});

  Future<void> _addDebt(BuildContext context, AppController app) async {
    var personInput = '';
    var amountInput = '';
    var noteInput = '';
    var kind = DebtKind.lent;
    var postToAccount = app.activeAccounts.isNotEmpty;
    String? accountId = app.activeAccounts.firstOrNull?.id;
    DateTime? dueDate;
    final key = GlobalKey<FormState>();

    final save = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: const Text('Add debt'),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 20,
          ),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<DebtKind>(
                    direction: MediaQuery.textScalerOf(c).scale(14) > 19
                        ? Axis.vertical
                        : Axis.horizontal,
                    segments: const [
                      ButtonSegment(
                        value: DebtKind.lent,
                        label: Text('I lent'),
                      ),
                      ButtonSegment(
                        value: DebtKind.borrowed,
                        label: Text('I borrowed'),
                      ),
                    ],
                    selected: {kind},
                    onSelectionChanged: (s) => setState(() => kind = s.first),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    onChanged: (text) => personInput = text,
                    decoration: const InputDecoration(labelText: 'Person'),
                    validator: (s) =>
                        (s ?? '').trim().isEmpty ? 'Enter a name' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    onChanged: (text) => amountInput = text,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Amount',
                      prefixText: '₹ ',
                    ),
                    validator: (s) => parseRupees(s ?? '') == null
                        ? 'Enter a valid amount'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    onChanged: (text) => noteInput = text,
                    decoration: const InputDecoration(
                      labelText: 'Description / Note',
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Due date'),
                    subtitle: Text(
                      dueDate == null
                          ? 'Optional'
                          : '${dueDate!.day}/${dueDate!.month}/${dueDate!.year}',
                    ),
                    trailing: dueDate == null
                        ? const Icon(Icons.calendar_today_outlined, size: 18)
                        : IconButton(
                            tooltip: 'Clear due date',
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () => setState(() => dueDate = null),
                          ),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: c,
                        initialDate: dueDate ?? DateTime.now(),
                        firstDate: DateTime(1900),
                        lastDate: DateTime(2200),
                      );
                      if (d != null && c.mounted) setState(() => dueDate = d);
                    },
                  ),
                  if (app.activeAccounts.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: postToAccount,
                      onChanged: (v) =>
                          setState(() => postToAccount = v ?? false),
                      title: const Text('Update account balance'),
                    ),
                    if (postToAccount)
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: accountId,
                        decoration: const InputDecoration(labelText: 'Account'),
                        items: [
                          for (final a in app.activeAccounts)
                            DropdownMenuItem(
                              value: a.id,
                              child: Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => accountId = v),
                      ),
                  ],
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
    final person = personInput.trim();
    final paise = parseRupees(amountInput);
    final note = noteInput.trim();

    if (save == true && paise != null && context.mounted) {
      app.addDebt(
        Debt(
          id: 'debt-${DateTime.now().microsecondsSinceEpoch}',
          workspaceId: app.workspace,
          kind: kind,
          person: person,
          amountPaise: paise,
          date: DateTime.now(),
          dueDate: dueDate,
          note: note,
          accountId: postToAccount ? accountId : null,
        ),
        postToAccount: postToAccount,
      );
    }
  }

  Future<void> _repayDebt(
    BuildContext context,
    AppController app,
    Debt debt,
  ) async {
    var amountInput =
        '${debt.remainingPaise ~/ 100}.${(debt.remainingPaise % 100).toString().padLeft(2, '0')}';
    var updateAccount = app.activeAccounts.isNotEmpty;
    String? accountId = debt.accountId == null
        ? app.activeAccounts.firstOrNull?.id
        : app.activeAccounts
              .where((a) => a.id == debt.accountId)
              .firstOrNull
              ?.id;
    final key = GlobalKey<FormState>();

    final save = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 20,
          ),
          title: Text(
            debt.kind == DebtKind.lent
                ? 'Repayment from ${debt.person}'
                : 'Repayment to ${debt.person}',
          ),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: amountInput,
                  onChanged: (text) => amountInput = text,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Amount',
                    prefixText: '₹ ',
                  ),
                  validator: (s) {
                    final p = parseRupees(s ?? '');
                    if (p == null || p > debt.remainingPaise) {
                      return 'Enter up to ${money(debt.remainingPaise, showPaise: true)}';
                    }
                    return null;
                  },
                ),
                if (app.activeAccounts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: updateAccount,
                    onChanged: (v) =>
                        setState(() => updateAccount = v ?? false),
                    title: const Text('Update account balance'),
                  ),
                  if (updateAccount)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: accountId,
                      decoration: const InputDecoration(labelText: 'Account'),
                      items: [
                        for (final a in app.activeAccounts)
                          DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => accountId = v),
                      validator: (v) =>
                          updateAccount &&
                              !app.activeAccounts.any((a) => a.id == v)
                          ? 'Choose an active account'
                          : null,
                    ),
                ],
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
              child: const Text('Record'),
            ),
          ],
        ),
      ),
    );
    final amount = parseRupees(amountInput);
    if (save == true && amount != null && context.mounted) {
      final saved = app.repayDebt(
        debt,
        amount,
        accountId: updateAccount ? accountId : null,
      );
      if (!saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This debt or account changed. Open repayment again.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final active = app.debts.where((d) => !d.isClosed).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final closed = app.debts.where((d) => d.isClosed).toList()
      ..sort(
        (a, b) => (b.closedDate ?? b.date).compareTo(a.closedDate ?? a.date),
      );

    return DefaultTabController(
      length: 2,
      child: LiquidBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            title: const Text('Debts'),
            bottom: const TabBar(
              tabs: [
                Tab(text: 'Active'),
                Tab(text: 'Closed'),
              ],
            ),
          ),
          floatingActionButton: FloatingActionButton(
            backgroundColor: K.green,
            foregroundColor: Colors.white,
            shape: const CircleBorder(),
            onPressed: () => _addDebt(context, app),
            child: const Icon(Icons.add),
          ),
          body: TabBarView(
            children: [
              _DebtList(
                debts: active,
                emptyTitle: 'Track what you lent and borrowed',
                emptyBody: 'Manage all your debts here. Tap the plus button to add the first one.',
                onRepay: (d) => _repayDebt(context, app, d),
                onForgive: app.forgiveDebt,
                onDelete: (d) async {
                  if (await confirmRemoval(context) && context.mounted) {
                    app.deleteDebt(d);
                  }
                },
                showBalance: app.showBalance,
              ),
              _DebtList(
                debts: closed,
                emptyTitle: 'No closed debts yet',
                emptyBody: 'Repaid or forgiven debts will appear here.',
                onRepay: null,
                onForgive: null,
                onDelete: (d) async {
                  if (await confirmRemoval(context) && context.mounted) {
                    app.deleteDebt(d);
                  }
                },
                showBalance: app.showBalance,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DebtList extends StatelessWidget {
  const _DebtList({
    required this.debts,
    required this.emptyTitle,
    required this.emptyBody,
    required this.onRepay,
    required this.onForgive,
    required this.onDelete,
    required this.showBalance,
  });
  final List<Debt> debts;
  final String emptyTitle, emptyBody;
  final ValueChanged<Debt>? onRepay, onForgive;
  final ValueChanged<Debt> onDelete;
  final bool showBalance;

  @override
  Widget build(BuildContext context) {
    if (debts.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: K.sageBg,
                child: const Icon(
                  Icons.volunteer_activism_outlined,
                  size: 32,
                  color: K.green,
                ),
              ),
              const SizedBox(height: 16),
              Text(emptyTitle, style: K.h2, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(emptyBody, style: K.body, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(K.pad, 14, K.pad, 88),
      itemCount: debts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final d = debts[i];
        final header = d.kind == DebtKind.lent
            ? '${d.person.toUpperCase()} OWES ME'
            : 'I OWE ${d.person.toUpperCase()}';
        final statusLabel = switch (d.status) {
          DebtStatus.active => showBalance ? money(d.remainingPaise) : '₹ ••••',
          DebtStatus.repaid => 'Repaid',
          DebtStatus.forgiven => 'Forgiven',
        };
        final displayDate = d.closedDate ?? d.date;
        return KCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(header, style: K.eyebrow),
              const SizedBox(height: 8),
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: K.soft,
                    child: const Icon(Icons.person_outline, color: K.muted),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AdaptivePair(
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.person, style: K.title),
                          Text(
                            d.note.isEmpty
                                ? (d.kind == DebtKind.lent
                                      ? 'Lent'
                                      : 'Borrowed')
                                : d.note,
                            style: K.body,
                          ),
                          if (d.dueDate != null && !d.isClosed)
                            Text(
                              'Due ${d.dueDate!.day}/${d.dueDate!.month}/${d.dueDate!.year}',
                              style: K.small.copyWith(
                                color: d.dueDate!.isBefore(DateTime.now())
                                    ? K.destructive
                                    : K.muted,
                              ),
                            ),
                        ],
                      ),
                      secondary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MoneyLabel(
                            statusLabel,
                            style: K.amount.copyWith(
                              color: d.status == DebtStatus.active
                                  ? (d.kind == DebtKind.lent
                                        ? K.positive
                                        : K.destructive)
                                  : K.muted,
                            ),
                          ),
                          Text(
                            '${displayDate.day}/${displayDate.month}/${displayDate.year}',
                            style: K.small,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (d.status == DebtStatus.active && d.repaidPaise > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (d.repaidPaise / d.amountPaise).clamp(0.0, 1.0),
                  backgroundColor: K.soft,
                  color: K.green,
                ),
                const SizedBox(height: 4),
                Text(
                  'Repaid ${showBalance ? money(d.repaidPaise) : '₹ ••••'} of ${showBalance ? money(d.amountPaise) : '₹ ••••'}',
                  style: K.small,
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                children: [
                  if (onRepay != null)
                    TextButton(
                      onPressed: () => onRepay!(d),
                      child: const Text('Record repayment'),
                    ),
                  if (onForgive != null)
                    TextButton(
                      onPressed: () => onForgive!(d),
                      child: const Text('Forgive'),
                    ),
                  TextButton(
                    onPressed: () => onDelete(d),
                    child: const Text(
                      'Delete debt',
                      style: TextStyle(color: K.destructive),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
