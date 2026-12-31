import 'dart:math' as math;

import 'ledger.dart';
import 'planned_payment.dart' show paymentDay;
import 'planner.dart' show nextMonth;

/// The interest used for an example, a little under what large banks pay on a
/// recurring deposit. In hundredths of a percent.
const assumedDepositRate = 600;

/// Many banks open a recurring deposit for six months or longer.
const shortestDepositMonths = 6;

/// From here on a fund has time to recover from a fall.
const longGoalMonths = 60;

enum GoalNeed {
  /// There is no target date to count from.
  date,

  /// The target date has gone by.
  laterDate,

  /// Planned payments already reach the target.
  nothing,

  /// Less than a month is left.
  now,

  /// So much every month.
  monthly,
}

/// How a goal can be reached by its date.
///
/// The monthly amount leaves interest out, because a goal counts the money put
/// in and interest is not certain.
class GoalPath {
  const GoalPath(
    this.need, {
    this.months = 0,
    this.missing = 0,
    this.perMonth = 0,
    this.planned = 0,
    this.until,
  });
  final GoalNeed need;

  /// Payments that fit before the date, the first one today.
  final int months;

  /// What is still to be found, and each month's part of it. Both are paise,
  /// or milligrams for a gold goal.
  final int missing, perMonth;

  /// What linked payments will add by the date.
  final int planned;

  /// When a deposit of [months] opened today ends.
  final DateTime? until;

  bool get suitsDeposit => months >= shortestDepositMonths;
  bool get suitsFund => months >= longGoalMonths;
}

/// Null for a goal that is paused or reached. [planned] is in the goal's own
/// units.
GoalPath? goalPath(Goal goal, DateTime today, {int planned = 0}) {
  if (!goal.active) return null;
  final date = goal.targetDate;
  final missing = goal.remainingUnits - planned;
  if (missing <= 0) return GoalPath(GoalNeed.nothing, planned: planned);
  if (date == null) {
    return GoalPath(GoalNeed.date, missing: missing, planned: planned);
  }
  final last = paymentDay(date);
  if (last.isBefore(paymentDay(today))) {
    return GoalPath(GoalNeed.laterDate, missing: missing, planned: planned);
  }
  var months = 0;
  while (!paymentDay(nextMonth(today, months + 1, today.day)).isAfter(last)) {
    months++;
  }
  if (months == 0) {
    return GoalPath(GoalNeed.now, missing: missing, planned: planned);
  }
  // Easy amounts: whole hundreds of rupees, and hundredths of a gram.
  final step = goal.isGold ? 10 : 10000;
  final exact = (missing + months - 1) ~/ months;
  return GoalPath(
    GoalNeed.monthly,
    months: months,
    missing: missing,
    perMonth: (exact + step - 1) ~/ step * step,
    planned: planned,
    until: nextMonth(today, months, today.day),
  );
}

/// About what a recurring deposit of [monthlyPaise] earns before tax, with
/// interest added every quarter as Indian banks do.
int depositInterestEstimate(
  int monthlyPaise,
  int months, {
  int rateBasisPoints = assumedDepositRate,
}) {
  final perMonth = math.pow(1 + rateBasisPoints / 40000, 1 / 3);
  var grown = 0.0, factor = 1.0;
  for (var i = 0; i < months; i++) {
    factor *= perMonth;
    grown += factor;
  }
  return (monthlyPaise * (grown - months)).round();
}
