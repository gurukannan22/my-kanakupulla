import 'package:flutter/material.dart';

import '../theme.dart';
import 'full_date.dart';

String dayHeader(DateTime day, DateTime today) {
  if (day == today) return 'Today · ${dayMonth(day)}';
  if (day == today.subtract(const Duration(days: 1))) {
    return 'Yesterday · ${dayMonth(day)}';
  }
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${names[day.weekday - 1]} ${day.year == today.year ? dayMonth(day) : fullDate(day)}';
}

/// A full-width band that opens a day, with the balance it closed at.
class DayBand extends StatelessWidget {
  const DayBand({super.key, required this.label, this.note});
  final String label;
  final String? note;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Container(
      color: K.soft,
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.symmetric(
        horizontal: K.pad + K.rowPad,
        vertical: 7,
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: K.s3,
        children: [
          Text(label, style: K.label.copyWith(color: K.text)),
          if (note != null)
            Text(
              note!,
              style: K.label.copyWith(
                color: K.muted,
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    ),
  );
}
