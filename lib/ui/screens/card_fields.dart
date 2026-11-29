import 'package:flutter/material.dart';

import '../../domain/account_credit.dart';
import '../../domain/money.dart';
import '../theme.dart';

/// An unsaved form draft; caller commits it only after successful validation.
class CardDetailsDraft {
  CardDetailsDraft([CardDetails? details])
    : limit = _decimal(details?.limitPaise),
      low = _decimal(details?.lowAvailablePaise),
      due = details?.paymentDue,
      availableFirst = details?.showAvailableFirst ?? false;

  String limit, low;
  DateTime? due;
  bool availableFirst;

  static String _decimal(int? value) => value == null
      ? ''
      : '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';

  CardDetails build() => CardDetails(
    limitPaise: parseRupees(limit),
    lowAvailablePaise: parseRupees(low, allowZero: true),
    paymentDue: due,
    showAvailableFirst: availableFirst,
  );
}

class CardFields extends StatelessWidget {
  const CardFields({super.key, required this.draft, required this.onChanged});
  final CardDetailsDraft draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Credit card details', style: K.h3),
      const SizedBox(height: 8),
      TextFormField(
        key: const ValueKey('credit-limit'),
        initialValue: draft.limit,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Credit limit (optional)',
          prefixText: '₹ ',
        ),
        onChanged: (value) => draft.limit = value,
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
        decoration: const InputDecoration(
          labelText: 'Low available credit (optional)',
          prefixText: '₹ ',
          helperText: 'Shows a warning in Account Detail, not a notification.',
          helperMaxLines: 3,
        ),
        onChanged: (value) => draft.low = value,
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
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Next payment due'),
        subtitle: Text(
          draft.due == null
              ? 'Not set'
              : MaterialLocalizations.of(context).formatMediumDate(draft.due!),
        ),
        onTap: () async {
          final date = draft.due ?? DateTime.now();
          final selected = await showDatePicker(
            context: context,
            initialDate: date,
            firstDate: date.isBefore(DateTime(1900)) ? date : DateTime(1900),
            lastDate: date.isAfter(DateTime(2200)) ? date : DateTime(2200),
          );
          if (selected == null || !context.mounted) return;
          draft.due = selected;
          onChanged();
        },
        trailing: draft.due == null
            ? const Icon(Icons.calendar_today_outlined)
            : IconButton(
                tooltip: 'Clear payment due date',
                onPressed: () {
                  draft.due = null;
                  onChanged();
                },
                icon: const Icon(Icons.clear),
              ),
      ),
    ],
  );
}
