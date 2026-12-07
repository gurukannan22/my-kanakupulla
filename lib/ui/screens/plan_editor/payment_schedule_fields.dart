import 'package:flutter/material.dart';

import '../../common/calendar_date_field.dart';

class PaymentScheduleFields extends StatelessWidget {
  const PaymentScheduleFields({
    super.key,
    required this.repeat,
    required this.days,
    required this.count,
    required this.ends,
    required this.due,
    required this.variable,
    required this.onRepeat,
    required this.onEnds,
    required this.onVariable,
    this.finished = false,
    this.once = false,
  });

  final int repeat;
  final TextEditingController days, count;
  final DateTime? ends;
  final DateTime due;
  final bool variable;
  final bool finished, once;
  final ValueChanged<int> onRepeat;
  final ValueChanged<DateTime?> onEnds;
  final ValueChanged<bool> onVariable;

  @override
  Widget build(BuildContext context) {
    final choices = {
      0: 'Once',
      1: 'Monthly',
      3: 'Quarterly',
      12: 'Yearly',
      -1: 'Every N days',
      if (!const {0, 1, 3, 12, -1}.contains(repeat))
        repeat: '$repeat months (existing)',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (once)
          const ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('One-time payment'),
          )
        else
          DropdownButtonFormField<int>(
            isExpanded: true,
            key: const ValueKey('bill-interval'),
            initialValue: repeat,
            decoration: const InputDecoration(labelText: 'Repeat'),
            items: [
              for (final option in choices.entries)
                DropdownMenuItem(value: option.key, child: Text(option.value)),
            ],
            onChanged: (value) => onRepeat(value ?? 0),
          ),
        if (repeat == -1)
          TextFormField(
            controller: days,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Days between payments',
            ),
            validator: (value) {
              final number = int.tryParse(value?.trim() ?? '');
              return number == null || number < 1 || number > 3660
                  ? 'Enter 1–3,660 days'
                  : null;
            },
          ),
        if (repeat != 0) ...[
          TextFormField(
            controller: count,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Payments remaining (optional)',
            ),
            validator: (value) {
              final raw = value?.trim() ?? '';
              if (raw.isEmpty) return null;
              final number = int.tryParse(raw);
              return number == null ||
                      number < (finished ? 0 : 1) ||
                      number > 1200
                  ? 'Enter 1–1,200 payments'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          CalendarDateField(
            label: 'End date (optional)',
            value: ends,
            initialDate: due,
            onSelected: onEnds,
            onClear: () => onEnds(null),
          ),
        ],
        if (!once)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Amount can change'),
            subtitle: const Text(
              'Enter the actual amount when you record each payment.',
            ),
            value: variable,
            onChanged: onVariable,
          ),
      ],
    );
  }
}
