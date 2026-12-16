import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../../domain/investment_product.dart';
import '../theme.dart';
import '../../domain/term_deposit.dart';
import 'ledger_icons.dart';
import 'sheet_select_field.dart';

/// Select the broad account category first, then its investment product.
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

  static String _investmentCategory(String type) => switch (type) {
    'fd' || 'rd' || 'gold' => 'Deposits & gold',
    'ppf' ||
    'epf' ||
    'nps' ||
    'sukanya' ||
    'nsc' ||
    'kvp' ||
    'scss' ||
    'mis' ||
    'government' => 'Govt & savings',
    _ => 'Funds & market',
  };

  @override
  Widget build(BuildContext context) {
    final subtypes = {
      if (!onlyTermDeposits) 'invest': 'General investment',
      if (personal)
        for (final d in TermDepositType.values) d.icon: d.label,
      if (!onlyTermDeposits) ...{
        'gold': 'Gold',
        for (final p in InvestmentProduct.values) p.name: p.label,
      },
    };
    final category = subtypes.containsKey(value) ? 'invest' : value;
    final options = {
      if (!onlyTermDeposits && kind != AccountKind.liability) ...{
        'bank': 'Bank',
        'cash': 'Cash',
      },
      if (kind != AccountKind.liability) 'invest': 'Investment',
      if (!onlyTermDeposits && kind != AccountKind.asset) ...{
        'card': 'Credit card',
        'loan': 'Loan',
      },
    };
    final categoryOptions = {
      ...options,
      if (!options.containsKey(category)) category: 'Existing type',
    };
    return Column(
      children: [
        SheetSelectField<String>(
          key: ValueKey(category),
          value: category,
          labelText: 'Account type',
          searchable: false,
          options: [
            for (final option in categoryOptions.entries)
              SheetSelectOption(
                value: option.key,
                label: option.value,
                leading: Icon(accountIcon(option.key), size: 18),
              ),
          ],
          onChanged: (type) {
            if (type != null && type != category) onChanged(type);
          },
        ),
        if (category == 'invest') ...[
          const SizedBox(height: K.s3),
          SheetSelectField<String>(
            key: ValueKey(('investment-type', value)),
            value: value,
            labelText: 'Investment type',
            searchable: true,
            searchHintText: 'Search investment types',
            options: [
              for (final entry in subtypes.entries)
                SheetSelectOption(
                  value: entry.key,
                  label: entry.value,
                  category: _investmentCategory(entry.key),
                  leading: Icon(accountIcon(entry.key), size: 18),
                ),
            ],
            onChanged: (type) {
              if (type != null) onChanged(type);
            },
          ),
        ],
      ],
    );
  }
}
