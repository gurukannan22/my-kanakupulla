/// How far back the statistics look.
enum StatRange {
  week('7 days', days: 7),
  days30('30 days', days: 30),
  month('This month', months: 1),
  weeks12('12 weeks', days: 84, bucketDays: 7),
  months6('6 months', months: 6),
  year('1 year', months: 12);

  const StatRange(
    this.label, {
    this.days = 0,
    this.months = 0,
    this.bucketDays = 1,
  });
  final String label;
  final int days, months, bucketDays;

  /// One bar or point stands for a whole month.
  bool get byMonth => months > 1;
  bool get byWeek => bucketDays == 7;
}

/// Midnight in the phone's own time, unlike `paymentDay`, which is UTC.
DateTime localDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// The same day [months] earlier, or the last day of a shorter month.
DateTime monthsBefore(DateTime day, int months) {
  final last = DateTime(day.year, day.month - months + 1, 0);
  return day.day > last.day
      ? last
      : DateTime(day.year, day.month - months, day.day);
}

/// Days from [start] up to and including [last].
class StatSpan {
  const StatSpan(this.start, this.last);
  final DateTime start, last;

  bool contains(DateTime date) {
    final day = localDay(date);
    return !day.isBefore(start) && !day.isAfter(last);
  }

  int get days =>
      DateTime.utc(
        last.year,
        last.month,
        last.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
      1;

  @override
  bool operator ==(Object other) =>
      other is StatSpan && other.start == start && other.last == last;
  @override
  int get hashCode => Object.hash(start, last);
}

/// A chosen range ending today, cut into the parts a chart shows, with the
/// earlier spans it is fairly compared with.
class StatPeriod {
  StatPeriod(this.range, DateTime now) : today = localDay(now);
  final StatRange range;
  final DateTime today;

  late final StatSpan span = StatSpan(
    range.months > 0
        ? DateTime(today.year, today.month - range.months + 1)
        : DateTime(today.year, today.month, today.day - range.days + 1),
    today,
  );

  /// The period just before, up to the same point. A running month is compared
  /// with the same days of the month before, never with the whole of it.
  late final StatSpan previous = range.months > 0
      ? StatSpan(
          DateTime(span.start.year, span.start.month - range.months),
          monthsBefore(today, range.months),
        )
      : StatSpan(
          DateTime(
            span.start.year,
            span.start.month,
            span.start.day - range.days,
          ),
          DateTime(span.start.year, span.start.month, span.start.day - 1),
        );

  /// The same days a year earlier. Null when [previous] already is that.
  late final StatSpan? lastYear = range == StatRange.year
      ? null
      : StatSpan(monthsBefore(span.start, 12), monthsBefore(today, 12));

  late final List<StatSpan> buckets = bucketsOf(span);

  /// Cuts any span the way this period is cut, so two spans line up.
  List<StatSpan> bucketsOf(StatSpan whole) {
    final parts = <StatSpan>[];
    var start = whole.start;
    while (!start.isAfter(whole.last)) {
      final next = range.byMonth
          ? DateTime(start.year, start.month + 1)
          : DateTime(start.year, start.month, start.day + range.bucketDays);
      final last = DateTime(next.year, next.month, next.day - 1);
      parts.add(StatSpan(start, last.isAfter(whole.last) ? whole.last : last));
      start = next;
    }
    return parts;
  }
}
