import 'dart:convert';

import 'planner.dart';
import 'tracked_plan.dart';

/// One notification to show around 9 am on [day], for the payment due [on].
typedef PlannedReminder = ({
  PlannerItem item,
  DateTime day,
  DateTime on,
  int slot,
});

/// Coming dates that get reminders ahead of time, so they still arrive when
/// the app is not opened for a while.
const reminderOccurrences = 3;

/// Each date can have an early reminder and one on the day.
const reminderSlots = reminderOccurrences * 2;

/// Android allows an app 500 waiting alarms, and payment prompts need some.
const _mostReminders = 200;

/// Every reminder still to come for [items], soonest first.
List<PlannedReminder> planReminders(Iterable<PlannerItem> items, DateTime now) {
  final found = <PlannedReminder>[];
  for (final item in items) {
    if (item.payment.remindDays == null) continue;
    var next = item;
    for (var n = 0; n < reminderOccurrences; n++) {
      if (next.done || next.date == null || next.payment.dateUnknown) break;
      final days = reminderDays(next);
      for (final (i, day) in days.indexed) {
        if (!reminderTime(day).isAfter(now)) continue;
        found.add((
          item: item,
          day: day,
          on: next.date!,
          slot: n * 2 + (days.length == 1 ? 1 : i),
        ));
      }
      // A refill's next date depends on when it is bought.
      if (!next.repeats || next.payment.stock != null) break;
      next = next.advance();
    }
  }
  found.sort((a, b) => a.day.compareTo(b.day));
  return found.take(_mostReminders).toList();
}

DateTime reminderTime(DateTime day) =>
    DateTime(day.year, day.month, day.day, 9);

/// What a notification carries: ids and a date, never a name or an amount.
class ReminderTag {
  const ReminderTag(this.id, this.on, {this.kept = false});
  final String id;
  final DateTime on;

  /// Set once by the owner, so refreshing the others leaves it alone.
  final bool kept;

  String encode() => jsonEncode({
    'due': id,
    'on': on.toIso8601String(),
    if (kept) 'kept': true,
  });

  /// Null for a notification that is not a payment reminder.
  static ReminderTag? decode(String? text) {
    if (text == null) return null;
    try {
      return switch (jsonDecode(text)) {
        {'due': final String id, 'on': final String on} && final Map map =>
          ReminderTag(id, DateTime.parse(on), kept: map['kept'] == true),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }
}
