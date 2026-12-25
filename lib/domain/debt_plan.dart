import 'dart:math' as math;

import 'loan_type.dart';
import 'planned_payment.dart';
import 'planner.dart';

/// Which debt gets everything left after the regular payments.
enum PayFirst {
  interest('Highest interest'),
  smallest('Smallest balance');

  const PayFirst(this.label);
  final String label;
}

/// What the owner chose for the debt-free plan. The maps are keyed by
/// [OwedDebt.id] and hold only what the owner changed.
class DebtPlan {
  const DebtPlan({
    this.monthly,
    this.first = PayFirst.interest,
    this.rates = const {},
    this.payments = const {},
    this.included = const {},
  });

  /// Everything paid towards debts in a month, regular payments included.
  /// Null until the owner chooses.
  final int? monthly;
  final PayFirst first;

  /// Yearly interest in hundredths of a percent.
  final Map<String, int> rates;

  /// Regular monthly payment.
  final Map<String, int> payments;
  final Map<String, bool> included;

  bool get isEmpty =>
      monthly == null &&
      first == PayFirst.interest &&
      rates.isEmpty &&
      payments.isEmpty &&
      included.isEmpty;

  DebtPlan copyWith({int? monthly, PayFirst? first}) => DebtPlan(
    monthly: monthly ?? this.monthly,
    first: first ?? this.first,
    rates: rates,
    payments: payments,
    included: included,
  );

  /// The plan with one debt's terms replaced. Null goes back to what the app
  /// works out by itself.
  DebtPlan withDebt(
    String id, {
    required int? rate,
    required int? payment,
    required bool? include,
  }) {
    Map<String, T> put<T>(Map<String, T> map, T? value) => {
      for (final e in map.entries)
        if (e.key != id) e.key: e.value,
      id: ?value,
    };
    return DebtPlan(
      monthly: monthly,
      first: first,
      rates: put(rates, rate),
      payments: put(payments, payment),
      included: put(included, include),
    );
  }

  DebtPlan without(String id) =>
      withDebt(id, rate: null, payment: null, include: null);

  Map<String, Object> toJson() => {
    'monthly': ?monthly,
    if (first != PayFirst.interest) 'first': first.name,
    if (rates.isNotEmpty) 'rates': rates,
    if (payments.isNotEmpty) 'payments': payments,
    if (included.isNotEmpty) 'included': included,
  };

  factory DebtPlan.fromJson(Object? raw) {
    if (raw is! Map) return const DebtPlan();
    Map<String, T> read<T>(String key, bool Function(T) valid) => {
      if (raw[key] case final Map map)
        for (final e in map.entries)
          if (e.key is String && e.value is T && valid(e.value as T))
            e.key as String: e.value as T,
    };
    final monthly = raw['monthly'];
    return DebtPlan(
      monthly: monthly is int && monthly > 0 ? monthly : null,
      first:
          PayFirst.values.where((f) => f.name == raw['first']).firstOrNull ??
          PayFirst.interest,
      rates: read<int>('rates', (v) => v >= 0 && v <= 10000),
      payments: read<int>('payments', (v) => v >= 0),
      included: read<bool>('included', (_) => true),
    );
  }
}

/// SBI Card, HDFC Bank and BOBCARD charge 3.75% a month on most cards.
const assumedCardRateBps = 4500;

/// Banks usually ask for about 5% of a card's bill as the minimum.
int assumedCardMinimum(int owed) => (owed / 20).ceil();

/// Used until the owner enters the rate. Most home credit in India costs 7 to
/// 9%, and over half of all bank loan accounts 13% or more (RBI, September
/// 2026).
int assumedLoanRateBps(LoanType? type) => switch (type) {
  LoanType.home || LoanType.homeTopUp || LoanType.property => 900,
  _ => 1300,
};

enum DebtSource { card, loan, pledge, person, entry }

/// One debt as it stands today.
class OwedDebt {
  const OwedDebt({
    required this.id,
    required this.name,
    required this.source,
    required this.principal,
    this.interest = 0,
    required this.rateBps,
    this.rateAssumed = false,
    this.payment = 0,
    this.paymentAssumed = false,
    this.paidThisMonth = 0,
    this.renewalFee = 0,
    this.due,
    this.dated = const {},
    this.overdue = false,
    this.included = true,
  });

  final String id, name;
  final DebtSource source;

  /// [interest] is what is unpaid so far.
  final int principal, interest;
  final int rateBps;

  /// The regular monthly payment: an EMI, a card's minimum or a pledge's own
  /// repayment plan. Zero when there is none.
  final int payment;
  final int paidThisMonth;

  /// Expected fee due at a gold pledge's next renewal.
  final int renewalFee;
  final bool rateAssumed, paymentAssumed, overdue, included;

  /// A pledge's renewal, a bill or card's next due date, or the day someone
  /// expects their money back.
  final DateTime? due;

  /// Future dated one-time payments planned on a gold pledge.
  final Map<DateTime, int> dated;

  int get owed => principal + interest;
}

/// The least the regular payments add up to in a month.
int regularPayments(Iterable<OwedDebt> debts) =>
    debts.fold(0, (sum, d) => sum + math.min(d.payment, d.owed));

/// Interest and expected fee due at a pledge's renewal that the plan's money
/// does not reach.
typedef RenewalGap = ({
  OwedDebt debt,
  DateTime day,
  int interest,
  int fee,
  int short,
});

class DebtPayoff {
  const DebtPayoff({
    required this.interest,
    required this.steps,
    required this.now,
    required this.cleared,
    required this.gaps,
  });

  /// All interest still to be paid, unpaid interest so far included.
  final int interest;

  /// What is left after each payment day, today first.
  final List<({DateTime day, int owed})> steps;

  /// What to pay on each debt today, by id.
  final Map<String, int> now;

  /// The day each debt ends, in the order they end.
  final Map<String, DateTime> cleared;
  final List<RenewalGap> gaps;

  DateTime get day => steps.last.day;
}

/// [debts] in the order extra money goes to them.
List<OwedDebt> payOrder(Iterable<OwedDebt> debts, PayFirst first) {
  int rate(OwedDebt a, OwedDebt b) => b.rateBps.compareTo(a.rateBps);
  int size(OwedDebt a, OwedDebt b) => a.owed.compareTo(b.owed);
  int both(int a, int b) => a != 0 ? a : b;
  return debts.toList()..sort(
    (a, b) => first == PayFirst.interest
        ? both(rate(a, b), size(a, b))
        : both(size(a, b), rate(a, b)),
  );
}

class _Running {
  _Running(this.debt, DateTime start)
    : principal = debt.principal,
      interest = debt.interest,
      renewal = debt.source == DebtSource.pledge && debt.due != null
          ? paymentDay(debt.due!)
          : null,
      dated = [
        for (final e in debt.dated.entries)
          if (e.value > 0 && !paymentDay(e.key).isBefore(start))
            (day: paymentDay(e.key), amount: e.value),
      ]..sort((a, b) => a.day.compareTo(b.day));

  static const _divisor = 365 * 10000;
  final OwedDebt debt;
  final List<({DateTime day, int amount})> dated;
  int datedIndex = 0;
  int principal, interest;
  int _fraction = 0;
  DateTime? renewal;

  /// Interest stays due from the renewal until it is paid.
  bool interestDue = false;

  int get owed => principal + interest;

  int interestFor(int days) =>
      (principal * debt.rateBps * days + _fraction) ~/ _divisor;

  int accrue(int days) {
    final sum = principal * debt.rateBps * days + _fraction;
    final added = sum ~/ _divisor;
    _fraction = sum % _divisor;
    interest += added;
    return added;
  }

  void pay(int amount) {
    final part = math.min(amount, interest);
    interest -= part;
    principal -= amount - part;
    if (interest == 0) interestDue = false;
  }
}

/// Pays [monthly] towards [debts] today and on the same day of every month,
/// until nothing is owed.
///
/// Every debt first gets its regular payment, then interest due at a pledge's
/// renewal is paid, and the rest goes to one debt at a time in [first] order.
/// Once a debt is cleared, its payment moves on to the next. With [rollOver]
/// off, only the regular payments are made. [once] is added to today's money.
///
/// Interest is simple and daily over a 365-day year, and paid before the
/// principal. A card adds unpaid interest to its balance. Rates stay as they
/// are, and new card spending is left out. Expected pledge renewal fees enter
/// [DebtPayoff.gaps] only. Null when the debts are not cleared by [until], or
/// within 50 years.
DebtPayoff? planDebts(
  Iterable<OwedDebt> debts, {
  required DateTime today,
  required int monthly,
  PayFirst first = PayFirst.interest,
  bool rollOver = true,
  int once = 0,
  DateTime? until,
}) => _simulateDebts(
  debts,
  today: today,
  monthly: monthly,
  first: first,
  rollOver: rollOver,
  once: once,
  until: until,
).payoff;

({DebtPayoff? payoff, List<RenewalGap> gaps}) _simulateDebts(
  Iterable<OwedDebt> debts, {
  required DateTime today,
  required int monthly,
  PayFirst first = PayFirst.interest,
  bool rollOver = true,
  int once = 0,
  DateTime? until,
}) {
  final included = debts.where((d) => d.included).toList();
  final paidThisMonth = included.fold(0, (sum, d) => sum + d.paidThisMonth);
  var day = paymentDay(today);
  final open = [
    for (final d in payOrder(included, first))
      if (d.owed > 0) _Running(d, day),
  ];
  if (open.isEmpty) return (payoff: null, gaps: const []);
  final start = open.fold(0, (sum, r) => sum + r.owed);
  final end = until == null ? null : paymentDay(until);
  var interest = open.fold(0, (sum, r) => sum + r.interest);
  final steps = <({DateTime day, int owed})>[];
  final now = <String, int>{};
  final cleared = <String, DateTime>{};
  final gaps = <RenewalGap>[];

  for (var month = 0; month <= 600; month++) {
    if (month > 0) {
      final next = paymentDay(nextMonth(today, month, today.day));
      final days = next.difference(day).inDays;
      for (final r in open) {
        interest += r.accrue(days);
      }
      day = next;
    }
    if (end != null && day.isAfter(end)) return (payoff: null, gaps: gaps);

    int regular(_Running r) => math.min(
      r.owed,
      math.max(0, r.debt.payment - (month == 0 ? r.debt.paidThisMonth : 0)),
    );
    final needed = open.fold(0, (sum, r) => sum + regular(r));
    var left = needed;
    if (rollOver) {
      final paid = month == 0 ? paidThisMonth : 0;
      left = math.max(needed, monthly - paid) + (month == 0 ? once : 0);
    }
    void give(_Running r, int amount) {
      final part = math.min(left, math.min(amount, r.owed));
      if (part <= 0) return;
      r.pay(part);
      left -= part;
      if (month == 0) now[r.debt.id] = (now[r.debt.id] ?? 0) + part;
    }

    for (final r in open) {
      give(r, regular(r));
    }
    final following = paymentDay(nextMonth(today, month + 1, today.day));
    // Apply planned one-time pledge payments due before any renewal this month.
    for (final r in open) {
      final renewal = r.renewal;
      final due = renewal != null && renewal.isBefore(following)
          ? renewal
          : null;
      while (r.datedIndex < r.dated.length &&
          r.dated[r.datedIndex].day.isBefore(following) &&
          (due == null || !r.dated[r.datedIndex].day.isAfter(due))) {
        final part = math.min(r.dated[r.datedIndex++].amount, r.owed);
        if (part <= 0) continue;
        r.pay(part);
        if (month == 0) now[r.debt.id] = (now[r.debt.id] ?? 0) + part;
      }
    }
    // Share what is free across all pledges renewing in this month.
    var freeForRenewal = left;
    for (final r in open) {
      final renewal = r.renewal;
      final reached = renewal != null && renewal.isBefore(following);
      if (reached) {
        r.interestDue = r.interest > 0;
        // An overdue renewal is asked for once, then every year from then.
        var next = renewal;
        while (next.isBefore(following)) {
          next = next.add(const Duration(days: 365));
        }
        r.renewal = next;
      }
      // Estimate the renewal's interest without charging those days again in
      // the forecast. A pledge that can be cleared now needs no reserve.
      if (reached && rollOver && left < r.owed) {
        final days = math.max(0, renewal.difference(day).inDays);
        final interestDue = r.interest + r.interestFor(days);
        final fee = r.debt.renewalFee;
        final total = interestDue + fee;
        if (total > freeForRenewal) {
          gaps.add((
            debt: r.debt,
            day: renewal,
            interest: interestDue,
            fee: fee,
            short: total - freeForRenewal,
          ));
          freeForRenewal = 0;
        } else {
          freeForRenewal -= total;
        }
      }
      if (r.interestDue) give(r, r.interest);
      freeForRenewal = math.min(freeForRenewal, left);
    }
    // Apply planned one-time pledge payments later in the month after renewal.
    for (final r in open) {
      while (r.datedIndex < r.dated.length &&
          r.dated[r.datedIndex].day.isBefore(following)) {
        final part = math.min(r.dated[r.datedIndex++].amount, r.owed);
        if (part <= 0) continue;
        r.pay(part);
        if (month == 0) now[r.debt.id] = (now[r.debt.id] ?? 0) + part;
      }
    }
    if (rollOver) {
      for (final r in open) {
        give(r, r.owed);
      }
    }
    for (final r in open) {
      if (r.debt.source == DebtSource.card && r.interest > 0) {
        r.principal += r.interest;
        r.interest = 0;
      }
      if (r.owed == 0) cleared[r.debt.id] = day;
    }
    open.removeWhere((r) => r.owed == 0);
    final owed = open.fold(0, (sum, r) => sum + r.owed);
    steps.add((day: day, owed: owed));
    if (open.isEmpty) {
      final frozenGaps = List<RenewalGap>.unmodifiable(gaps);
      return (
        payoff: DebtPayoff(
          interest: interest,
          steps: List.unmodifiable(steps),
          now: Map.unmodifiable(now),
          cleared: Map.unmodifiable(cleared),
          gaps: frozenGaps,
        ),
        gaps: frozenGaps,
      );
    }
    // Growing without end. Stops before the numbers get too large to hold.
    if (owed > start * 20) return (payoff: null, gaps: gaps);
  }
  return (payoff: null, gaps: gaps);
}

/// The next payment asked for on [d] this month, before any extra money.
int nextPaymentDue(OwedDebt d, DateTime today) {
  final regular = math.min(d.owed, math.max(0, d.payment - d.paidThisMonth));
  final start = paymentDay(today);
  final following = paymentDay(nextMonth(today, 1, today.day));
  final dated = d.dated.entries
      .where((e) {
        final day = paymentDay(e.key);
        return e.value > 0 && !day.isBefore(start) && day.isBefore(following);
      })
      .fold(0, (sum, e) => sum + e.value);
  return math.min(d.owed, regular + dated);
}

/// Renewal warnings from the month-by-month forecast, even when [planDebts]
/// finds no payoff date. Without a payoff date, keeps the first warning per
/// pledge.
List<RenewalGap> upcomingRenewalGaps(
  Iterable<OwedDebt> debts, {
  required DateTime today,
  required int monthly,
  PayFirst first = PayFirst.interest,
}) {
  final result = _simulateDebts(
    debts,
    today: today,
    monthly: monthly,
    first: first,
  );
  if (result.payoff case final payoff?) return payoff.gaps;
  final seen = <String>{};
  return List.unmodifiable([
    for (final gap in result.gaps)
      if (seen.add(gap.debt.id)) gap,
  ]);
}

/// The least to pay each month to owe nothing by [target]. Null when even
/// paying everything today would not do.
int? monthlyToFinishBy(
  List<OwedDebt> debts, {
  required DateTime today,
  required DateTime target,
  PayFirst first = PayFirst.interest,
}) {
  bool reaches(int monthly) =>
      planDebts(
        debts,
        today: today,
        monthly: monthly,
        first: first,
        until: target,
      ) !=
      null;
  var low = 0;
  var high = debts
      .where((d) => d.included)
      .fold(0, (sum, d) => sum + d.owed + d.paidThisMonth);
  if (high == 0 || !reaches(high)) return null;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (reaches(mid)) {
      high = mid;
    } else {
      low = mid + 1;
    }
  }
  return low;
}

/// Three round amounts to add each month, about a tenth, a fifth and two
/// fifths of [monthly].
List<int> extraSteps(int monthly) {
  const round = [500, 1000, 2000, 5000, 10000, 20000, 50000, 100000];
  final at = round.indexWhere((r) => r * 100 * 10 >= monthly);
  final from = (at < 0 ? round.length : at).clamp(0, round.length - 3);
  return [for (final r in round.skip(from).take(3)) r * 100];
}

/// Whole months from [from] to [to].
int monthsBetween(DateTime from, DateTime to) {
  final months = (to.year - from.year) * 12 + to.month - from.month;
  return math.max(0, to.day < from.day ? months - 1 : months);
}

/// "2 years 3 months", or null for less than a month.
String? monthsInWords(int months) {
  if (months <= 0) return null;
  String count(int n, String unit) => '$n $unit${n == 1 ? '' : 's'}';
  return [
    if (months >= 12) count(months ~/ 12, 'year'),
    if (months % 12 > 0) count(months % 12, 'month'),
  ].join(' ');
}
