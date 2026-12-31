import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../common/soft_button.dart';
import '../../common/account_identity.dart';

import '../../../application/app_controller.dart';
import '../../../domain/debt.dart';
import '../../../domain/money.dart';
import '../../common/amount_field.dart';
import '../../common/calendar_date_field.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import '../../common/control_animation.dart';
import '../../common/keyboard_motion.dart';

/// Repayment sheet shared by the debts list and Debt Records.
///
/// Starts with everything owed, or with [amountPaise], [paidFrom] and [date]
/// already entered elsewhere. Returns whether the repayment was saved.
Future<bool> repayDebtDialog(
  BuildContext context,
  AppController app,
  Debt debt, {
  int? amountPaise,
  String? paidFrom,
  DateTime? date,
}) async {
  final start = amountPaise ?? debt.owedOn(DateTime.now());
  var amountInput =
      '${start ~/ 100}.${(start % 100).toString().padLeft(2, '0')}';
  final accounts = app.repaymentAccounts(debt);
  final today = DateUtils.dateOnly(DateTime.now());
  var paidOn = date == null || date.isAfter(today)
      ? today
      : DateUtils.dateOnly(date);
  String? accountId = accounts
      .where((account) => account.id == (paidFrom ?? debt.accountId))
      .firstOrNull
      ?.id;
  // Only preselect an account already associated with the debt. A repayment
  // can be tracked without creating a ledger entry.
  var updateAccount = accountId != null;
  final key = GlobalKey<FormState>();

  final save = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: sheetStyleOf(context),
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => KeyboardPadding(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s5),
          child: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  debt.kind == DebtKind.lent
                      ? 'Repayment from ${debt.person}'
                      : 'Repayment to ${debt.person}',
                  style: K.h2,
                ),
                const SizedBox(height: K.s4),
                AmountField(
                  initialValue: amountInput,
                  onChanged: (text) => setState(() => amountInput = text),
                  labelText: 'Amount',
                  validator: (s) {
                    final p = parseRupees(s ?? '');
                    final most = debt.owedOn(paidOn);
                    if (p == null || p > most) {
                      return 'Enter up to ${money(most, showPaise: true)}';
                    }
                    return null;
                  },
                ),
                if (_parts(debt, amountInput, paidOn) case final parts?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      K.rowPad,
                      K.s2,
                      K.rowPad,
                      0,
                    ),
                    child: Text(parts, style: K.small),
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
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: K.rowPad,
                    ),
                    value: updateAccount,
                    onChanged: (v) => setState(() => updateAccount = v),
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
                                a.bankDetails?.bankName ??
                                a.cardDetails?.coBrand,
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

                const SizedBox(height: K.s4),
                Row(
                  children: [
                    Expanded(
                      child: SoftButton(
                        label: 'Cancel',
                        onPressed: () => Navigator.pop(c, false),
                      ),
                    ),
                    const SizedBox(width: K.s2),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          if (key.currentState!.validate()) {
                            Navigator.pop(c, true);
                          }
                        },
                        child: const Text('Record'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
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
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This debt or account changed. Open repayment again.'),
        ),
      );
    }
    return saved;
  }
  return false;
}

/// How a repayment divides between interest and the amount itself.
String? _parts(Debt debt, String input, DateTime day) {
  final paise = parseRupees(input);
  if (debt.interest == null || paise == null || paise > debt.owedOn(day)) {
    return null;
  }
  final interest = math.min(paise, debt.interestDue(day));
  return 'Interest ${money(interest)} · Principal ${money(paise - interest)}';
}
