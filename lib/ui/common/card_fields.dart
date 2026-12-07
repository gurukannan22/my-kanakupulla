import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/account_credit.dart';
import '../../domain/bank_details.dart';
import '../../domain/money.dart';
import '../theme.dart';
import 'bank_fields.dart' show otherBank, showBankPicker;
import 'bank_logo.dart';
import 'billing_day_field.dart';
import 'calendar_date_field.dart';

/// An unsaved form draft; caller commits it only after successful validation.
class CardDetailsDraft {
  CardDetailsDraft([CardDetails? details])
    : limit = _decimal(details?.limitPaise),
      low = _decimal(details?.lowAvailablePaise),
      providerBank = details?.providerBank ?? '',
      customProviderBank = _isCustomBank(details?.providerBank),
      billingDay = details?.billingDay,
      due = details?.paymentDue,
      availableFirst = details?.showAvailableFirst ?? false;

  String limit, low, providerBank;
  int? billingDay;
  DateTime? due;
  bool availableFirst, customProviderBank;

  int _providerSelection = 0;

  static bool _isCustomBank(String? name) =>
      name != null &&
      name.trim().isNotEmpty &&
      !indianBanks.values.any((group) => group.contains(name));

  static String _decimal(int? value) =>
      value == null ? '' : money(value, showPaise: true).substring(1);

  CardDetails build() => CardDetails(
    limitPaise: parseRupees(limit),
    providerBank: providerBank.trim().isEmpty ? null : providerBank.trim(),
    billingDay: billingDay,
    lowAvailablePaise: parseRupees(low, allowZero: true),
    paymentDue: due,
    showAvailableFirst: availableFirst,
  );
}

class CardFields extends StatelessWidget {
  const CardFields({super.key, required this.draft, required this.onChanged});
  final CardDetailsDraft draft;
  final VoidCallback onChanged;

  String? _amountWords(String value) {
    final amount = parseRupees(
      value.endsWith('.') ? '${value}0' : value,
      allowZero: true,
    );
    if (amount == null) return null;
    final words = rupeesInWords(amount);
    return '${words[0].toUpperCase()}${words.substring(1)}';
  }

  Future<void> _pickProvider(BuildContext context) async {
    final selected = await showBankPicker(
      context,
      selected: draft.providerBank,
    );
    if (selected == null || !context.mounted) return;
    final custom = selected.startsWith(otherBank);
    final name = custom
        ? selected.substring(otherBank.length).trim()
        : selected;
    if (!custom || name.isNotEmpty || !draft.customProviderBank) {
      draft.providerBank = name;
    }
    draft.customProviderBank = custom;
    draft._providerSelection++;
    onChanged();
  }

  void _clearProvider() {
    draft.providerBank = '';
    draft.customProviderBank = false;
    onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Credit card details', style: K.h3),
      const SizedBox(height: 8),
      InkWell(
        key: const ValueKey('provider-bank-picker'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _pickProvider(context),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Provider bank',
            prefixIcon: draft.providerBank.trim().isEmpty
                ? const Icon(Icons.account_balance_outlined)
                : Padding(
                    padding: const EdgeInsets.all(10),
                    child: BankLogo(draft.providerBank.trim(), size: 28),
                  ),
            suffixIcon: draft.providerBank.isEmpty && !draft.customProviderBank
                ? const Icon(Icons.expand_more)
                : IconButton(
                    tooltip: 'Clear provider bank',
                    icon: const Icon(Icons.close),
                    onPressed: _clearProvider,
                  ),
          ),
          child: Text(
            draft.customProviderBank
                ? 'Other bank'
                : draft.providerBank.isEmpty
                ? 'Choose a bank'
                : draft.providerBank,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      if (draft.customProviderBank) ...[
        const SizedBox(height: 12),
        TextFormField(
          key: ValueKey(('custom-provider-bank', draft._providerSelection)),
          initialValue: draft.providerBank,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Bank name'),
          onChanged: (name) => draft.providerBank = name,
        ),
      ],
      const SizedBox(height: 12),
      BillingDayField(
        value: draft.billingDay,
        onSelected: (value) {
          draft.billingDay = value;
          onChanged();
        },
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('credit-limit'),
        initialValue: draft.limit,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: const [_IndianAmountFormatter()],
        decoration: InputDecoration(
          labelText: 'Credit limit (optional)',
          prefixText: '₹ ',
          helperText: _amountWords(draft.limit),
          helperMaxLines: 4,
        ),
        onChanged: (value) {
          draft.limit = value;
          onChanged();
        },
        validator: (value) =>
            value != null &&
                value.trim().isNotEmpty &&
                parseRupees(value) == null
            ? 'Enter a positive credit limit in INR'
            : null,
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('low-available-credit'),
        initialValue: draft.low,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: const [_IndianAmountFormatter()],
        decoration: InputDecoration(
          labelText: 'Low available credit (optional)',
          prefixText: '₹ ',
          helperText:
              _amountWords(draft.low) ?? 'Shows a warning in Account Detail.',
          helperMaxLines: 4,
        ),
        onChanged: (value) {
          draft.low = value;
          onChanged();
        },
        validator: (value) {
          if (value == null || value.trim().isEmpty) return null;
          final low = parseRupees(value, allowZero: true);
          final limit = parseRupees(draft.limit);
          if (low == null) return 'Enter a valid INR amount';
          if (limit == null) return 'Enter a credit limit first';
          return low > limit
              ? 'Threshold cannot exceed the credit limit'
              : null;
        },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<bool>(
        initialValue: draft.availableFirst,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Show first in Account Detail',
        ),
        items: const [
          DropdownMenuItem(value: false, child: Text('Amount owed')),
          DropdownMenuItem(value: true, child: Text('Available credit')),
        ],
        onChanged: (value) {
          if (value != null) draft.availableFirst = value;
        },
        validator: (value) => value == true && parseRupees(draft.limit) == null
            ? 'Enter a limit to show available credit first'
            : null,
      ),
      const SizedBox(height: 8),
      CalendarDateField(
        label: 'Next payment due',
        value: draft.due,
        onSelected: (value) {
          draft.due = value;
          onChanged();
        },
        onClear: () {
          draft.due = null;
          onChanged();
        },
        clearTooltip: 'Clear payment due date',
      ),
    ],
  );
}

class _IndianAmountFormatter extends TextInputFormatter {
  const _IndianAmountFormatter();

  static final _editableAmount = RegExp(r'^\d{0,9}(?:\.\d{0,2})?$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    final raw = newValue.text.replaceAll(',', '');
    if (!_editableAmount.hasMatch(raw)) return oldValue;

    final decimal = raw.indexOf('.');
    final whole = decimal < 0 ? raw : raw.substring(0, decimal);
    final fraction = decimal < 0 ? '' : raw.substring(decimal);
    final needsZero = whole.isEmpty && fraction.isNotEmpty;
    final formatted = '${needsZero ? '0' : groupIndianDigits(whole)}$fraction';
    if (!newValue.selection.isValid) {
      return TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }

    int mapOffset(int offset) {
      if (offset == 0) return 0;
      var characters = newValue.text
          .substring(0, offset)
          .replaceAll(',', '')
          .length;
      if (needsZero) characters++;
      var cursor = 0;
      while (cursor < formatted.length && characters > 0) {
        if (formatted[cursor++] != ',') characters--;
      }
      // Move across a separator removed with forward delete.
      if (cursor < formatted.length &&
          formatted[cursor] == ',' &&
          newValue.text.length < oldValue.text.length &&
          raw == oldValue.text.replaceAll(',', '') &&
          oldValue.selection.extentOffset == offset) {
        cursor++;
      }
      return cursor;
    }

    return TextEditingValue(
      text: formatted,
      selection: newValue.selection.copyWith(
        baseOffset: mapOffset(newValue.selection.baseOffset),
        extentOffset: mapOffset(newValue.selection.extentOffset),
      ),
    );
  }
}
