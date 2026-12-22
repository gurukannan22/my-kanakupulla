import 'ledger.dart';
import 'planned_payment.dart';
import 'planner.dart';

export 'planned_payment.dart';
export 'supply_stock.dart';

/// What a tracked plan is about. It decides the wording and the form fields.
enum TrackerKind {
  subscription('Subscriptions'),
  recharge('Recharges and internet'),
  refill('Medicines and supplies'),
  renewal('Insurance and documents');

  const TrackerKind(this.label);
  final String label;
}

TrackerKind? trackerKindOf(PaymentPreset preset) => switch (preset) {
  PaymentPreset.ott ||
  PaymentPreset.subscription ||
  PaymentPreset.app ||
  PaymentPreset.membership ||
  PaymentPreset.gym => TrackerKind.subscription,
  PaymentPreset.mobile ||
  PaymentPreset.dth ||
  PaymentPreset.internet => TrackerKind.recharge,
  PaymentPreset.medicine || PaymentPreset.supply => TrackerKind.refill,
  PaymentPreset.insurance || PaymentPreset.document => TrackerKind.renewal,
  _ => null,
};

enum TrackerStatus { overdue, dateNeeded, soon, active, stopped }

extension TrackedPlan on PlannerItem {
  TrackerKind? get trackerKind => type == PlanType.bill && !isTransfer
      ? trackerKindOf(payment.preset)
      : null;

  bool get isTracked => trackerKind != null;

  /// Days until the date. Negative once it has passed.
  int? daysUntilDue(DateTime today) => date == null || payment.dateUnknown
      ? null
      : paymentDay(date!).difference(paymentDay(today)).inDays;

  TrackerStatus trackerStatus(DateTime today) {
    if (payment.dateUnknown) return TrackerStatus.dateNeeded;
    if (done) return TrackerStatus.stopped;
    final days = daysUntilDue(today);
    if (days == null) return TrackerStatus.dateNeeded;
    if (days < 0) return TrackerStatus.overdue;
    return days <= (payment.remindDays ?? 3)
        ? TrackerStatus.soon
        : TrackerStatus.active;
  }

  /// Cost over a year in paise, or zero for a one-time payment.
  int get yearlyCost {
    final stock = payment.stock;
    if (stock != null) return (amount * 365 / stock.packDays).round();
    if (payment.everyDays > 0) {
      return (amount * 365 / payment.everyDays).round();
    }
    return interval > 0 ? (amount * 12 / interval).round() : 0;
  }
}

/// Days to remind on, earliest first. The due date is the fallback when the
/// early reminder has already passed. A refill date already includes its notice.
List<DateTime> reminderDays(PlannerItem item) {
  final date = item.date;
  if (date == null) return const [];
  final before = item.payment.stock == null ? item.payment.remindDays ?? 0 : 0;
  return [
    if (before > 0) DateTime(date.year, date.month, date.day - before),
    DateTime(date.year, date.month, date.day),
  ];
}

/// Shown on the lock screen, so it never names the item.
String reminderText(PlannerItem item) => switch (item.trackerKind) {
  TrackerKind.refill => 'Something you use daily is running low.',
  TrackerKind.recharge => 'A recharge is due soon.',
  TrackerKind.renewal => 'A policy or document needs renewing soon.',
  TrackerKind.subscription when item.payment.autoPay => 'An automatic payment is due soon. Cancel it first if you no longer need it.',
  TrackerKind.subscription => 'A subscription is due soon.',
  null => 'Open your planner to review an upcoming item.',
};

/// How often a plan repeats, or null when it is paid once.
String? cadenceLabel(PlannerItem item) {
  if (item.payment.stock != null) return 'Refill';
  if (item.payment.preset == PaymentPreset.fd) return null;
  if (item.payment.everyDays > 0) return 'Every ${item.payment.everyDays} days';
  return switch (item.interval) {
    0 => null,
    1 => 'Monthly',
    12 => 'Yearly',
    final months => 'Every $months months',
  };
}

typedef TrackerTotals = ({int monthly, int yearly, int count});

/// Cost of everything still running, stopped items left out. An item without
/// a known date still counts, because it is still being paid for.
TrackerTotals trackerTotals(Iterable<PlannerItem> items) {
  var yearly = 0, count = 0;
  for (final item in items) {
    if (!item.isTracked || (item.done && !item.payment.dateUnknown)) continue;
    yearly += item.yearlyCost;
    count++;
  }
  return (monthly: (yearly / 12).round(), yearly: yearly, count: count);
}

final _notLetters = RegExp(r'[^a-z\u0900-\u0dff]+');
const _fillerWords = {
  'upi', 'autopay', 'auto', 'pay', 'payment', 'paid', 'to', 'the', 'bill', //
  'recharge', 'subscription', 'india', 'pvt', 'ltd', 'limited', 'mandate',
  'si', 'com', 'www', 'in',
};

/// A payee name reduced to the words that identify it.
String titleKey(String title) {
  final words = title
      .toLowerCase()
      .split(_notLetters)
      .where((w) => w.isNotEmpty)
      .toList();
  final kept = words.where((w) => !_fillerWords.contains(w)).toList();
  return (kept.isEmpty ? words : kept).join(' ');
}

/// A regular payment found in past records.
typedef FoundPayment = ({
  String title,
  int amount,
  int interval,
  int everyDays,
  DateTime lastPaid,
  DateTime next,
  String category,
  String account,
  int times,
});

/// Finds payments of the same amount made at a steady interval.
///
/// Everyday spending also repeats, so the amounts must agree and the gaps must
/// match a month, a quarter, a year or a common prepaid validity.
List<FoundPayment> findRegularPayments(
  Iterable<LedgerTransaction> records, {
  required Iterable<PlannerItem> tracked,
  required DateTime today,
}) {
  final known = {
    for (final item in tracked)
      if (item.type == PlanType.bill) titleKey(item.title),
  };
  final groups = <String, List<LedgerTransaction>>{};
  for (final record in records) {
    if (record.kind != TransactionKind.expense ||
        record.refundOf != null ||
        record.amountPaise <= 0) {
      continue;
    }
    final key = titleKey(record.title);
    if (key.length < 2 || known.contains(key)) continue;
    groups.putIfAbsent(key, () => []).add(record);
  }
  final found = <FoundPayment>[];
  for (final group in groups.values) {
    group.sort((a, b) => a.date.compareTo(b.date));
    final last = group.last;
    final same = group
        .where(
          (r) =>
              (r.amountPaise - last.amountPaise).abs() * 10 <= last.amountPaise,
        )
        .toList();
    if (same.length < 2) continue;
    final gaps = [
      for (var i = 1; i < same.length; i++)
        paymentDay(same[i].date)
            .difference(paymentDay(same[i - 1].date))
            .inDays,
    ];
    final cadence = _cadence(gaps);
    if (cadence == null) continue;
    // Two payments a month apart may be chance. A year apart is not.
    if (cadence.interval < 12 && same.length < 3) continue;
    final next = cadence.everyDays > 0
        ? DateTime(
            last.date.year,
            last.date.month,
            last.date.day + cadence.everyDays,
          )
        : nextMonth(last.date, cadence.interval, last.date.day);
    // A payment missed by more than one period has probably ended.
    final period = cadence.everyDays > 0
        ? cadence.everyDays
        : cadence.interval * 30;
    if (paymentDay(today).difference(paymentDay(next)).inDays > period ~/ 2) {
      continue;
    }
    final source = last.postings
        .where((p) => p.amountPaise < 0)
        .firstOrNull
        ?.accountId;
    found.add((
      title: last.title,
      amount: last.amountPaise,
      interval: cadence.interval,
      everyDays: cadence.everyDays,
      lastPaid: last.date,
      next: next,
      category: last.category,
      account: source ?? '',
      times: same.length,
    ));
  }
  return found..sort((a, b) => a.next.compareTo(b.next));
}

({int interval, int everyDays})? _cadence(List<int> gaps) {
  for (final days in const [28, 56, 84]) {
    if (gaps.length > 1 && gaps.every((g) => g == days)) {
      return (interval: 0, everyDays: days);
    }
  }
  bool all(int low, int high) => gaps.every((g) => g >= low && g <= high);
  if (all(26, 35)) return (interval: 1, everyDays: 0);
  if (all(85, 97)) return (interval: 3, everyDays: 0);
  if (all(355, 375)) return (interval: 12, everyDays: 0);
  return null;
}

/// The next renewal worked out from the latest record with the same payee.
/// Used when the owner does not remember the date.
({DateTime lastPaid, DateTime next})? guessRenewal(
  String title,
  Iterable<LedgerTransaction> records, {
  required int interval,
  required int everyDays,
  required DateTime today,
}) {
  final key = titleKey(title);
  if (key.length < 3 || (interval <= 0 && everyDays <= 0)) return null;
  DateTime? last;
  for (final record in records) {
    if (record.kind != TransactionKind.expense || record.refundOf != null) {
      continue;
    }
    final other = titleKey(record.title);
    final matches =
        other == key ||
        ' $other '.contains(' $key ') ||
        ' $key '.contains(' $other ');
    if (matches && (last == null || record.date.isAfter(last))) {
      last = record.date;
    }
  }
  if (last == null) return null;
  var next = last;
  for (var step = 1; step <= 1200; step++) {
    next = everyDays > 0
        ? DateTime(last.year, last.month, last.day + everyDays * step)
        : nextMonth(last, interval * step, last.day);
    if (!paymentDay(next).isBefore(paymentDay(today))) break;
  }
  return (lastPaid: last, next: next);
}
