import 'dart:math' as math;

import 'planned_payment.dart';
import 'planner.dart';

/// Instalments paid before an account was added here. Their money is already
/// in the opening balance, so they have dates but no ledger records.
class EarlierInstalments {
  const EarlierInstalments({
    required this.first,
    required this.amountPaise,
    required this.count,
  });

  final DateTime first;
  final int amountPaise;

  /// Zero means the owner confirmed that none were paid.
  final int count;

  int get totalPaise => amountPaise * count;

  Iterable<DateTime> get dates => [
    for (var i = 0; i < count; i++) dueDateAfter(first, i),
  ];

  /// The first instalment that still has to be paid.
  DateTime get next => dueDateAfter(first, count);

  Map<String, Object> toJson() => {
    'first': paymentDay(first).toIso8601String().split('T').first,
    'amount': amountPaise,
    'count': count,
  };

  static EarlierInstalments? fromJson(Object? value) {
    if (value
        case {
          'first': final String day,
          'amount': final int amount,
          'count': final int count,
        }
        when amount > 0 && count >= 0 && count <= maxInstalments) {
      final first = DateTime.tryParse(day);
      if (first == null) return null;
      return EarlierInstalments(
        first: paymentDay(first),
        amountPaise: amount,
        count: count,
      );
    }
    return null;
  }
}

/// A hundred years of monthly payments.
const maxInstalments = 1200;

/// The due date [count] payments after [first], kept on the same day of month.
DateTime dueDateAfter(DateTime first, int count, {int months = 1}) =>
    nextMonth(paymentDay(first), months * count, first.day);

/// How many payments starting on [first] fell due on or before [through].
int dueDatesThrough(DateTime first, DateTime through, {int months = 1}) {
  if (months <= 0) return 0;
  final end = paymentDay(through);
  var count = 0;
  while (count < maxInstalments &&
      !dueDateAfter(first, count, months: months).isAfter(end)) {
    count++;
  }
  return count;
}

/// How many past payments an opening balance most likely already holds. An
/// empty balance ([balancePaise] null) says nothing, so every payment due
/// before today is assumed paid.
int likelyPaidInstalments({
  required DateTime first,
  required int amountPaise,
  required int? balancePaise,
  required DateTime today,
  int months = 1,
}) {
  if (amountPaise <= 0) return 0;
  if (balancePaise == null) {
    final day = paymentDay(today);
    return dueDatesThrough(
      first,
      DateTime(day.year, day.month, day.day - 1),
      months: months,
    );
  }
  return math.min(
    dueDatesThrough(first, today, months: months),
    math.max(0, balancePaise) ~/ amountPaise,
  );
}
