import 'package:flutter/material.dart';

import 'picker_field.dart';
import 'control_animation.dart';

/// A recurring statement day is not a one-off date; every month can use 1–31.
class BillingDayField extends StatelessWidget {
  const BillingDayField({
    super.key,
    required this.value,
    required this.onSelected,
  });

  final int? value;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) => PickerField(
    label: 'Billing cycle day',
    value: value == null ? 'Choose day' : 'Day $value each month',
    helperText: 'The day your statement is issued.',
    onClear: value == null ? null : () => onSelected(null),
    onOpen: () async {
      final day = await showSnappyDialog<int>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Billing cycle day'),
          content: SizedBox(
            width: 380,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Pick the day of the month your statement is issued.',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (var day = 1; day <= 31; day++)
                      ChoiceChip(
                        key: ValueKey('billing-day-$day'),
                        label: Text('$day'),
                        selected: day == value,
                        showCheckmark: false,
                        onSelected: (_) => Navigator.pop(context, day),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (day != null && context.mounted) onSelected(day);
    },
  );
}
