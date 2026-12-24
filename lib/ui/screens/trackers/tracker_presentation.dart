import 'package:flutter/material.dart';

import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/full_date.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';

export '../../common/service_logo.dart';

/// "today", "tomorrow", "in 5 days" or "5 days ago".
String relativeDays(int days) => switch (days) {
  0 => 'today',
  1 => 'tomorrow',
  -1 => 'yesterday',
  < 0 => '${-days} days ago',
  _ => 'in $days days',
};

String quantityWithUnit(int quantity, String unit) =>
    unit.isEmpty ? quantityText(quantity) : '${quantityText(quantity)} $unit';

/// The one line that answers "when does this need me?".
String trackerHeadline(PlannerItem item, DateTime today) {
  final status = item.trackerStatus(today);
  if (status == TrackerStatus.dateNeeded) return 'Add the renewal date';
  if (status == TrackerStatus.stopped) return 'Stopped';
  final stock = item.payment.stock;
  if (stock != null) {
    final left = stock.daysLeftOn(today);
    return left == 0
        ? 'Finished. Time to buy more'
        : 'Enough for $left ${left == 1 ? 'day' : 'days'}';
  }
  final days = item.daysUntilDue(today)!;
  final when = relativeDays(days);
  return switch (item.trackerKind) {
    TrackerKind.renewal => days < 0 ? 'Expired $when' : 'Expires $when',
    TrackerKind.recharge => days < 0 ? 'Ended $when' : 'Recharge $when',
    _ when !item.repeats => days < 0 ? 'Ended $when' : 'Ends $when',
    _ when item.payment.autoPay => days < 0 ? 'Charged $when' : 'Charges $when',
    _ => days < 0 ? 'Was due $when' : 'Renews $when',
  };
}

/// The date behind [trackerHeadline].
String? trackerDateLine(PlannerItem item, DateTime today) {
  final status = item.trackerStatus(today);
  if (status == TrackerStatus.dateNeeded || status == TrackerStatus.stopped) {
    return null;
  }
  final date = fullDate(item.date!);
  return item.payment.stock == null ? date : 'Buy by $date';
}

/// Red once it has passed, amber when close, plain otherwise.
Color trackerStatusColor(TrackerStatus status) => switch (status) {
  TrackerStatus.overdue => K.destructive,
  TrackerStatus.soon || TrackerStatus.dateNeeded => K.badgeAmber.fg,
  _ => K.muted,
};

/// An amount, or dots while balances are hidden.
String trackerAmount(int paise, {required bool show}) =>
    show ? planAmount(paise) : K.masked;

/// Paise rounded to whole rupees, for estimates.
int wholeRupees(int paise) => (paise / 100).round() * 100;

/// "Today", "Tomorrow", then "Fri 26 Dec".
String comingDayLabel(DateTime date, DateTime today) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return switch (paymentDay(date).difference(paymentDay(today)).inDays) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => '${days[date.weekday - 1]} ${dayMonth(date)}',
  };
}
