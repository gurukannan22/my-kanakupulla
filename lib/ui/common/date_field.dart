import 'package:flutter/material.dart';

import '../theme.dart';
import 'full_date.dart';
import 'press_scale.dart';

/// A calendar action styled and aligned like the surrounding form fields.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = 'Select date',
  });
  final String label, placeholder;
  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rMd),
      onTap: onTap,
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 19),
        ),
        child: Text(
          value == null ? placeholder : fullDate(value!),
          style: value == null ? K.body : Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    ),
  );
}
