import 'package:flutter/material.dart';

import '../../common/account_identity.dart';

import '../../../application/app_controller.dart';
import '../../../domain/debt.dart';
import '../../../domain/money.dart';
import '../../common/amount_field.dart';
import '../../common/calendar_date_field.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import '../../common/control_animation.dart';

/// Repayment dialog shared by the debts list and Debt Records.
Future<void> repayDebtDialog(
  BuildContext context,
  AppController app,
  Debt debt,
) async {
  var amountInput =
      '${debt.remainingPaise ~/ 100}.${(debt.remainingPaise % 100).toString().padLeft(2, '0')}';
  final accounts = app.repaymentAccounts(debt);
  var paidOn = DateUtils.dateOnly(DateTime.now());
  String? accountId = accounts
      .where((account) => account.id == debt.accountId)
      .firstOrNull
      ?.id;
  // Only preselect an account already associated with the debt. A repayment
  // can be tracked without creating a ledger entry.
  var updateAccount = accountId != null;
  final key = GlobalKey<FormState>();

  final save = await showSnappyDialog<bool>(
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
              AmountField(
                initialValue: amountInput,
                onChanged: (text) => amountInput = text,
                autofocus: true,
                labelText: 'Amount',
                validator: (s) {
                  final p = parseRupees(s ?? '');
                  if (p == null || p > debt.remainingPaise) {
                    return 'Enter up to ${money(debt.remainingPaise, showPaise: true)}';
                  }
                  return null;
                },
              ),
              const SizedBox(height: K.s3),
              CalendarDateField(
                label: 'Payment date',
                value: paidOn,
                lastDate: DateTime.now(),
                onSelected: (date) => setState(() => paidOn = date),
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
                  SheetSelectField<String>(
                    value: accountId,
                    labelText: debt.kind == DebtKind.lent
                        ? 'Received in'
                        : 'Paid from',
                    options: [
                      for (final a in accounts)
                        SheetSelectOption(
                          value: a.id,
                          label: a.name,
                          searchText:
                              a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                          child: AccountLabel(a),
                        ),
                    ],
                    onChanged: (v) => setState(() => accountId = v),
                    validator: (v) =>
                        updateAccount &&
                            !app.repaymentAccounts(debt).any((a) => a.id == v)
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
      paidOn: paidOn,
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
