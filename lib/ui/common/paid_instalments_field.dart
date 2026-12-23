import 'package:flutter/material.dart';

import '../../domain/earlier_instalments.dart';
import '../theme.dart';
import 'full_date.dart';

/// How many payments since [first] are already made, from none to all that
/// have fallen due.
class PaidInstalmentsField extends StatelessWidget {
  const PaidInstalmentsField({
    super.key,
    required this.first,
    required this.count,
    required this.onChanged,
    this.months = 1,
    this.note,
    this.label = 'Payments already made',
    this.showNext = true,
  });

  final DateTime first;
  final int count, months;
  final ValueChanged<int> onChanged;
  final String? note;
  final String label;
  final bool showNext;

  @override
  Widget build(BuildContext context) {
    final due = dueDatesThrough(first, DateTime.now(), months: months);
    final next = dueDateAfter(first, count, months: months);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        helperText: [
          if (showNext) 'Next due ${fullDate(next)}.',
          ?note,
        ].join(' '),
        helperMaxLines: 3,
      ),
      child: Row(
        children: [
          Expanded(child: Text('$count of $due due so far', style: K.body)),
          IconButton(
            key: const ValueKey('paid-instalments-less'),
            tooltip: 'One fewer',
            onPressed: count > 0 ? () => onChanged(count - 1) : null,
            icon: const Icon(Icons.remove),
          ),
          IconButton(
            key: const ValueKey('paid-instalments-more'),
            tooltip: 'One more',
            onPressed: count < due ? () => onChanged(count + 1) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
