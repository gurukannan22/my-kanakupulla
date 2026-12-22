import 'package:flutter/material.dart';

import 'picker_field.dart';

/// A calendar choice styled and aligned with editable fields in the same form.
class CalendarDateField extends StatelessWidget {
  const CalendarDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onSelected,
    this.onClear,
    this.clearTooltip,
    this.initialDate,
    this.lastDate,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onSelected;
  final VoidCallback? onClear;
  final String? clearTooltip;
  final DateTime? initialDate, lastDate;

  @override
  Widget build(BuildContext context) => PickerField(
    label: label,
    value: value == null
        ? 'Choose date'
        : MaterialLocalizations.of(context).formatShortDate(value!),
    clearTooltip: clearTooltip,
    onClear: value == null ? null : onClear,
    onOpen: () async {
      final date = DateUtils.dateOnly(value ?? initialDate ?? DateTime.now());
      final start = DateTime(1900);
      final end = lastDate ?? DateTime(2200, 12, 31);
      final selected = await showDatePicker(
        context: context,
        initialDate: date,
        firstDate: date.isBefore(start) ? date : start,
        lastDate: date.isAfter(end) ? date : end,
      );
      if (selected != null && context.mounted) onSelected(selected);
    },
  );
}
