import 'package:flutter/material.dart';

import '../../../application/app_controller.dart';
import '../../../domain/debt.dart';
import '../../../domain/money.dart';
import '../../theme.dart';

/// Repayment dialog shared by the debts list and Debt Records.
Future<void> repayDebtDialog(
  BuildContext context,
  AppController app,
  Debt debt,
) async {
  var amountInput =
      '${debt.remainingPaise ~/ 100}.${(debt.remainingPaise % 100).toString().padLeft(2, '0')}';
  final accounts = app.activeAccountsFor(debt.workspaceId);
  String? accountId = accounts
      .where((account) => account.id == debt.accountId)
      .firstOrNull
      ?.id;
  // Only preselect an account already associated with the debt. A repayment
  // can be tracked without creating a ledger entry.
  var updateAccount = accountId != null;
  final key = GlobalKey<FormState>();

  final save = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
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
              if (accounts.isNotEmpty) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: updateAccount,
                  onChanged: (v) => setState(() => updateAccount = v ?? false),
                  title: const Text('Update account balance'),
                ),
                if (updateAccount)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: accountId,
                    decoration: const InputDecoration(labelText: 'Account'),
                    items: [
                      for (final a in accounts)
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
                            !app
                                .activeAccountsFor(debt.workspaceId)
                                .any((a) => a.id == v)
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
          content: Text('This debt or account changed. Open repayment again.'),
        ),
      );
    }
  }
}
