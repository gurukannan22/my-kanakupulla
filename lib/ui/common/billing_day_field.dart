import 'package:flutter/material.dart';

import 'picker_field.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';
import 'page_tint.dart';
import 'press_scale.dart';
import '../theme.dart';

/// A recurring day is not a one-off date; every month can use 1–31.
class BillingDayField extends StatelessWidget {
  const BillingDayField({
    super.key,
    required this.value,
    required this.onSelected,
    this.label = 'Billing cycle day',
    this.question = 'Pick the day of the month your statement is issued.',
    this.canClear = true,
  });

  final String label, question;
  final bool canClear;
  final int? value;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) => PickerField(
    label: label,
    value: value == null ? 'Choose day' : 'Day $value each month',
    onClear: value == null || !canClear ? null : () => onSelected(null),
    onOpen: () async {
      final day = await showSnappyDialog<int>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(label),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(question),
              const SizedBox(height: K.s3),
              MonthDays(
                value: value,
                onSelected: (day) => Navigator.pop(context, day),
              ),
            ],
          ),
          actions: [
            DialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      );
      if (day != null && context.mounted) onSelected(day);
    },
  );
}

/// The days 1 to 31, seven across like a calendar.
class MonthDays extends StatelessWidget {
  const MonthDays({super.key, required this.value, required this.onSelected});
  final int? value;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Table(
    children: [
      for (var first = 1; first <= 31; first += 7)
        TableRow(
          children: [
            for (var day = first; day < first + 7; day++)
              day > 31
                  ? const SizedBox.shrink()
                  : _Day(
                      day,
                      selected: day == value,
                      onTap: () => onSelected(day),
                    ),
          ],
        ),
    ],
  );
}

class _Day extends StatelessWidget {
  const _Day(this.day, {required this.selected, required this.onTap});
  final int day;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      key: ValueKey('billing-day-$day'),
      color: selected ? context.tint : Colors.transparent,
      shape: const CircleBorder(),
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rPill),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: FittedBox(
              child: Text(
                '$day',
                style: K.bodyStrong.copyWith(
                  color: selected ? K.onTint : K.text,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
