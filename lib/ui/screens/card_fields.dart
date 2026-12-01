import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/account_credit.dart';
import '../../domain/money.dart';
import '../theme.dart';

/// An unsaved form draft; caller commits it only after successful validation.
class CardDetailsDraft {
  CardDetailsDraft([CardDetails? details])
    : limit = _decimal(details?.limitPaise),
      low = _decimal(details?.lowAvailablePaise),
      providerBank = details?.providerBank ?? '',
      billingDay = details?.billingDay,
      due = details?.paymentDue,
      availableFirst = details?.showAvailableFirst ?? false;

  String limit, low, providerBank;
  int? billingDay;
  DateTime? due;
  bool availableFirst;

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

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Credit card details', style: K.h3),
      const SizedBox(height: 8),
      TextFormField(
        initialValue: draft.providerBank,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Provider bank'),
        onChanged: (value) => draft.providerBank = value,
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
        initialValue: draft.billingDay ?? 0,
        isExpanded: true,
        menuMaxHeight: 320,
        decoration: const InputDecoration(
          labelText: 'Billing cycle day',
          helperText: 'Day of the month your statement is issued',
          helperMaxLines: 2,
        ),
        items: [
          const DropdownMenuItem(value: 0, child: Text('Not set')),
          for (var day = 1; day <= 31; day++)
            DropdownMenuItem(value: day, child: Text(day.toString())),
        ],
        onChanged: (day) => draft.billingDay = day == 0 ? null : day,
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
      _dateField(
        context,
        label: 'Next payment due',
        value: draft.due,
        onSelected: (value) => draft.due = value,
      ),
    ],
  );

  Widget _dateField(
    BuildContext context, {
    required String label,
    required DateTime? value,
    required ValueChanged<DateTime?> onSelected,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(
        value == null
            ? 'Not set'
            : MaterialLocalizations.of(context).formatMediumDate(value),
      ),
      onTap: () async {
        final date = value ?? DateTime.now();
        final selected = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: date.isBefore(DateTime(1900)) ? date : DateTime(1900),
          lastDate: date.isAfter(DateTime(2200)) ? date : DateTime(2200),
        );
        if (selected == null || !context.mounted) return;
        onSelected(selected);
        onChanged();
      },
      trailing: value == null
          ? const Icon(Icons.calendar_today_outlined)
          : IconButton(
              tooltip: 'Clear payment due date',
              onPressed: () {
                onSelected(null);
                onChanged();
              },
              icon: const Icon(Icons.clear),
            ),
    );
  }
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
