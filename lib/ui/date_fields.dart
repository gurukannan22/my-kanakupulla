import 'package:flutter/material.dart';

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
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onSelected;
  final VoidCallback? onClear;
  final String? clearTooltip;
  final DateTime? initialDate;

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
      final end = DateTime(2200, 12, 31);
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

/// A visible, keyboard-focusable form control. Clear is a separate action.
class PickerField extends StatefulWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onOpen,
    this.helperText,
    this.onClear,
    this.clearTooltip,
  });

  final String label, value;
  final String? helperText, clearTooltip;
  final VoidCallback onOpen;
  final VoidCallback? onClear;

  @override
  State<PickerField> createState() => _PickerFieldState();
}

class _PickerFieldState extends State<PickerField> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => InputDecorator(
    isFocused: _focused,
    decoration: InputDecoration(
      labelText: widget.label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      helperText: widget.helperText,
      helperMaxLines: 4,
      contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 4),
    ),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: widget.label,
            value: widget.value,
            onTap: widget.onOpen,
            child: ExcludeSemantics(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onFocusChange: (focused) {
                  if (mounted) setState(() => _focused = focused);
                },
                onTap: widget.onOpen,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.value,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Icon(Icons.calendar_today_outlined, size: 20),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.onClear != null)
          IconButton(
            tooltip:
                widget.clearTooltip ?? 'Clear ${widget.label.toLowerCase()}',
            onPressed: widget.onClear,
            icon: const Icon(Icons.clear),
          ),
      ],
    ),
  );
}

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
      final day = await showDialog<int>(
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
