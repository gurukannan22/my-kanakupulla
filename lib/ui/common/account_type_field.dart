import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../../domain/term_deposit.dart';
import 'ledger_icons.dart';

/// One selector for ledger account types. Term deposits appear alongside
/// general investments and never in the optional bank details selector.
class AccountTypeField extends StatelessWidget {
  const AccountTypeField({
    super.key,
    required this.value,
    required this.onChanged,
    this.personal = true,
    this.kind,
    this.onlyTermDeposits = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool personal;
  final AccountKind? kind;
  final bool onlyTermDeposits;

  @override
  Widget build(BuildContext context) {
    final options = {
      if (!onlyTermDeposits && kind != AccountKind.liability) ...{
        'bank': 'Bank',
        'cash': 'Cash',
        'invest': 'Investment',
      },
      if (personal && kind != AccountKind.liability)
        for (final deposit in TermDepositType.values)
          deposit.icon: deposit.label,
      if (!onlyTermDeposits && kind != AccountKind.liability) 'gold': 'Gold',
      if (!onlyTermDeposits && kind != AccountKind.asset) ...{
        'card': 'Credit card',
        if (value == 'loan') 'loan': 'Loan',
      },
    };
    return DropdownButtonFormField<String>(
      key: ValueKey(value),
      isExpanded: true,
      initialValue: value,
      decoration: const InputDecoration(labelText: 'Account type'),
      items: [
        for (final option in {
          ...options,
          if (!options.containsKey(value)) value: 'Existing type',
        }.entries)
          DropdownMenuItem(
            value: option.key,
            child: Row(
              children: [
                Icon(accountIcon(option.key), size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(option.value, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
      ],
      onChanged: (type) {
        if (type != null) onChanged(type);
      },
    );
  }
}
