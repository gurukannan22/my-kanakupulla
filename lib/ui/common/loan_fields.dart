import 'package:flutter/material.dart';

import '../../domain/loan_type.dart';
import '../theme.dart';
import 'bank_fields.dart';
import 'ledger_icons.dart';
import 'sheet_select_field.dart';

/// Loan type, lender and loan number. They are saved in the account's bank
/// details, so a loan syncs like any other account.
class LoanFields extends StatelessWidget {
  const LoanFields({super.key, required this.draft, required this.onChanged});

  final BankDetailsDraft draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final type = LoanType.fromLabel(draft.accountType);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LoanTypeField(
          value: type,
          onChanged: (value) {
            draft.accountType = value?.label;
            onChanged();
          },
        ),
        const SizedBox(height: K.s3),
        BankFields(
          draft: draft,
          bankOnly: true,
          product: 'loan',
          onChanged: onChanged,
        ),
        const SizedBox(height: K.s3),
        TextFormField(
          key: const ValueKey('loan-number'),
          initialValue: draft.accountNumber,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Loan account number (optional)',
          ),
          onChanged: (value) => draft.accountNumber = value,
        ),
      ],
    );
  }
}

class LoanTypeField extends StatelessWidget {
  const LoanTypeField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final LoanType? value;
  final ValueChanged<LoanType?> onChanged;

  @override
  Widget build(BuildContext context) => SheetSelectField<LoanType>(
    key: const ValueKey('loan-type'),
    value: value,
    labelText: 'Loan type',
    searchable: true,
    searchHintText: 'Search loan types',
    prefixIcon: Icon(loanTypeIcon(value ?? LoanType.other)),
    options: [
      for (final option in LoanType.values)
        SheetSelectOption(
          value: option,
          label: option.label,
          leading: Icon(loanTypeIcon(option), size: 18, color: K.muted),
        ),
    ],
    validator: (value) => value == null ? 'Choose the loan type' : null,
    onChanged: onChanged,
  );
}

/// "HDFC Bank home loan", or just the type when there is no lender.
String? suggestedLoanName(String? typeLabel, String lender) {
  final type = LoanType.fromLabel(typeLabel);
  if (type == null) return null;
  final bank = lender.trim();
  return bank.isEmpty ? type.label : '$bank ${_lowerFirst(type.label)}';
}

String _lowerFirst(String text) =>
    text.isEmpty ? text : text[0].toLowerCase() + text.substring(1);
