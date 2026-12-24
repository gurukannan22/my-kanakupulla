import 'dart:math' as math;

import 'planned_payment.dart';
import 'planner.dart';

/// A dated receipt establishes the opening balance. Each renewal starts a new
/// rate period while preserving the original pledge and all earlier terms.
class PledgeTerms {
  const PledgeTerms(
    this.start,
    this.rateBps,
    this.interestDue,
    this.renewal, {
    this.fee = 0,
    this.paidFee = 0,
    this.feeAccount,
    this.note = '',
  });
  final DateTime start, interestDue, renewal;
  final int rateBps, fee, paidFee;
  final String? feeAccount;
  final String note;
  Map<String, dynamic> toJson() => {
    'start': start.toIso8601String(),
    'due': interestDue.toIso8601String(),
    'renew': renewal.toIso8601String(),
    'rate': rateBps,
    'fee': fee,
    'paidFee': paidFee,
    'feeAccount': feeAccount,
    'note': note,
  };
  factory PledgeTerms.fromJson(Map j) => PledgeTerms(
    DateTime.parse(j['start']),
    j['rate'],
    DateTime.parse(j['due']),
    DateTime.parse(j['renew']),
    fee: j['fee'],
    paidFee: j['paidFee'] ?? 0,
    feeAccount: j['feeAccount'],
    note: j['note'],
  );
}

class PledgePayment {
  const PledgePayment(
    this.id,
    this.date,
    this.account,
    this.payer,
    this.principal,
    this.interest, {
    this.matchId,
    this.settled = false,
  });
  final String id, account, payer;
  final String? matchId;
  final bool settled;
  final DateTime date;
  final int principal, interest;
  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'account': account,
    'payer': payer,
    'principal': principal,
    'interest': interest,
    'match': matchId,
    'settled': settled,
  };
  factory PledgePayment.fromJson(Map j) => PledgePayment(
    j['id'],
    DateTime.parse(j['date']),
    j['account'],
    j['payer'],
    j['principal'],
    j['interest'],
    matchId: j['match'],
    settled: j['settled'] == true,
  );
}

/// The reminder set by itself for a pledge: a week before its renewal, then on
/// the day. Its id differs from the one an owner adds for a day of their own.
PlannerItem renewalReminder(GoldLoan loan) => PlannerItem(
  id: 'renewal-${loan.id}',
  workspace: 'me',
  type: PlanType.loan,
  title: loan.title,
  date: loan.terms.last.renewal,
  payment: const PlannedPayment(remindDays: 7),
);

typedef LoanBalance = ({int principal, int interest});
typedef Payoff = ({DateTime day, int interest});

class PayoffSchedule {
  PayoffSchedule(
    this.anchor,
    this.amount,
    this.weekly,
    Map<DateTime, int> dated,
  ) : dated = Map.unmodifiable(dated);
  final DateTime anchor;
  final int amount;
  final bool weekly;
  final Map<DateTime, int> dated;

  Map<String, dynamic> toJson() => {
    'anchor': anchor.toIso8601String(),
    'amount': amount,
    'weekly': weekly,
    'dated': {for (final e in dated.entries) e.key.toIso8601String(): e.value},
  };
  factory PayoffSchedule.fromJson(Map j) =>
      PayoffSchedule(DateTime.parse(j['anchor']), j['amount'], j['weekly'], {
        for (final e in (j['dated'] as Map).entries)
          paymentDay(DateTime.parse(e.key)): e.value,
      });
}

typedef PledgedPiece = ({String name, int mg});
DateTime pledgeRenewal(DateTime start) =>
    DateTime(start.year, start.month, start.day + 365);

class GoldLoan {
  GoldLoan({
    required this.id,
    required this.borrower,
    required this.lender,
    this.branch = '',
    this.reference = '',
    this.item = '',
    this.started,
    List<PledgedPiece> pieces = const [],
    required this.opening,
    required this.unpaid,
    required List<PledgeTerms> terms,
    List<PledgePayment> payments = const [],
    this.collected,
    this.schedule,
  }) : pieces = List.unmodifiable(pieces),
       terms = List.unmodifiable(terms),
       payments = List.unmodifiable(payments);
  final String id, borrower, lender, branch, reference, item;
  final List<PledgedPiece> pieces;
  final DateTime? started;
  DateTime get startDate => started ?? terms.first.start;
  final int opening, unpaid;
  final DateTime? collected;
  final PayoffSchedule? schedule;
  final List<PledgeTerms> terms;
  final List<PledgePayment> payments;
  String get title => [
    borrower,
    pieces.isNotEmpty
        ? pieces.map((p) => p.name).join(' + ')
        : item.isEmpty
        ? lender
        : item,
  ].join(' · ');
  Map<String, dynamic> toJson() => {
    'id': id,
    'borrower': borrower,
    'lender': lender,
    'branch': branch,
    'ref': reference,
    'item': item,
    'startDate': startDate.toIso8601String(),
    'pieces': [
      for (final p in pieces) {'name': p.name, 'mg': p.mg},
    ],
    'opening': opening,
    'unpaid': unpaid,
    'terms': [for (final t in terms) t.toJson()],
    'payments': [for (final p in payments) p.toJson()],
    'collected': collected?.toIso8601String(),
    'schedule': schedule?.toJson(),
  };
  factory GoldLoan.fromJson(Map j) => GoldLoan(
    id: j['id'],
    borrower: j['borrower'],
    lender: j['lender'],
    branch: j['branch'],
    reference: j['ref'],
    item: j['item'],
    started: DateTime.tryParse(j['startDate'] ?? ''),
    pieces: [
      for (final p in j['pieces'] ?? const [])
        (name: p['name'] as String, mg: p['mg'] as int),
    ],
    opening: j['opening'],
    unpaid: j['unpaid'],
    terms: [for (final t in j['terms']) PledgeTerms.fromJson(t)],
    payments: [for (final p in j['payments']) PledgePayment.fromJson(p)],
    collected: DateTime.tryParse(j['collected'] ?? ''),
    schedule: j['schedule'] == null
        ? null
        : PayoffSchedule.fromJson(j['schedule']),
  );
  GoldLoan updated({
    PledgeTerms? renewal,
    PledgePayment? payment,
    DateTime? collection,
    PayoffSchedule? plan,
  }) => GoldLoan(
    id: id,
    borrower: borrower,
    lender: lender,
    branch: branch,
    reference: reference,
    item: item,
    started: started,
    pieces: pieces,
    opening: opening,
    unpaid: unpaid,
    terms: [...terms, ?renewal],
    payments: [...payments, ?payment],
    collected: collection ?? collected,
    schedule: plan ?? schedule,
  );

  /// The same pledge with what was entered for it corrected.
  GoldLoan corrected({
    required String borrower,
    required String lender,
    required String branch,
    required String reference,
    required DateTime started,
    required List<PledgedPiece> pieces,
    required int opening,
    required int unpaid,
    required List<PledgeTerms> terms,
  }) => GoldLoan(
    id: id,
    borrower: borrower,
    lender: lender,
    branch: branch,
    reference: reference,
    item: item,
    started: started,
    pieces: pieces,
    opening: opening,
    unpaid: unpaid,
    terms: terms,
    payments: payments,
    collected: collected,
    schedule: schedule,
  );

  LoanBalance balance(DateTime asOf) {
    final end = paymentDay(asOf);
    var cursor = paymentDay(terms.first.start);
    if (end.isBefore(cursor)) return (principal: 0, interest: 0);
    var principal = opening, rate = terms.first.rateBps;
    // Carry sub-paise accrual across events. A receipt can confirm interest
    // above the estimate; an unpaid remainder continues to the next period.
    const divisor = 365 * 10000;
    var accrued = BigInt.from(unpaid) * BigInt.from(divisor);
    final events =
        <({DateTime day, PledgeTerms? terms, PledgePayment? payment})>[
          for (final t in terms.skip(1))
            (day: paymentDay(t.start), terms: t, payment: null),
          for (final p in payments)
            (day: paymentDay(p.date), terms: null, payment: p),
        ]..sort((a, b) => a.day.compareTo(b.day));
    void advance(DateTime day) {
      accrued +=
          BigInt.from(principal) *
          BigInt.from(rate) *
          BigInt.from(day.difference(cursor).inDays);
      cursor = day;
    }

    for (final e in events) {
      if (e.day.isAfter(end)) break;
      advance(e.day);
      if (e.terms case final t?) {
        rate = t.rateBps;
      }
      if (e.payment case final p?) {
        principal -= p.principal;
        accrued -= BigInt.from(p.interest) * BigInt.from(divisor);
        if (p.settled || accrued < BigInt.zero) accrued = BigInt.zero;
      }
    }
    advance(end);
    return (
      principal: principal,
      interest: ((accrued + BigInt.from(divisor ~/ 2)) ~/ BigInt.from(divisor))
          .toInt(),
    );
  }

  int recentMonthly(DateTime today) {
    final end = paymentDay(today), first = paymentDay(terms.first.start);
    final days = math.min(90, end.difference(first).inDays + 1);
    if (days <= 0) return 0;
    final total = payments
        .where((p) {
          final age = end.difference(paymentDay(p.date)).inDays;
          return age >= 0 && age < days;
        })
        .fold(0, (s, p) => s + p.principal + p.interest);
    return (total * 30 / days).round();
  }
}

/// Constant current rate, simple daily interest (actual days / 365).
/// Returns null if the projection exceeds 50 years.
Payoff? forecastGoldLoan(
  LoanBalance balance,
  int rate,
  DateTime start,
  int instalment, {
  bool weekly = false,
  int extra = 0,
  DateTime? until,
  DateTime? anchor,
  Map<DateTime, int> dated = const {},
}) {
  var principal = balance.principal,
      interest = balance.interest,
      paidInterest = 0;
  void pay(int amount) {
    final part = math.min(amount, interest);
    interest -= part;
    paidInterest += part;
    principal = math.max(0, principal - (amount - part));
  }

  pay(extra);
  var day = paymentDay(start);
  if (principal + interest == 0) return (day: day, interest: paidInterest);
  final end = until == null
      ? paymentDay(nextMonth(start, 600, start.day))
      : paymentDay(until);
  final origin = paymentDay(anchor ?? start);
  int period = weekly
      ? math.max(1, day.difference(origin).inDays ~/ 7)
      : math.max(1, (day.year - origin.year) * 12 + day.month - origin.month);
  DateTime regularDay() => weekly
      ? origin.add(Duration(days: 7 * period))
      : paymentDay(nextMonth(origin, period, origin.day));
  while (regularDay().compareTo(day) <= 0) {
    period++;
  }
  final oneOffs =
      dated.entries
          .where((e) => e.value > 0 && paymentDay(e.key).isAfter(day))
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
  int index = 0, fraction = 0;
  while (true) {
    final once = index < oneOffs.length ? paymentDay(oneOffs[index].key) : null;
    final regular = instalment > 0 ? regularDay() : null;
    if (regular == null && once == null) return null;
    final next = once != null && (regular == null || once.isBefore(regular))
        ? once
        : regular!;
    if (next.isAfter(end)) return null;
    var payment = 0;
    if (next == regular) {
      payment += instalment;
      period++;
    }
    if (next == once) {
      payment += oneOffs[index++].value;
    }
    final numerator =
        BigInt.from(principal) *
            BigInt.from(rate) *
            BigInt.from(next.difference(day).inDays) +
        BigInt.from(fraction);
    const divisor = 3650000;
    interest += (numerator ~/ BigInt.from(divisor)).toInt();
    fraction = (numerator % BigInt.from(divisor)).toInt();
    pay(payment);
    day = next;
    if (principal + interest == 0) return (day: day, interest: paidInterest);
    if (index == oneOffs.length &&
        instalment > 0 &&
        principal == balance.principal &&
        interest >= balance.interest &&
        instalment * 365 * 10000 < principal * rate * (weekly ? 7 : 28)) {
      return null;
    }
  }
}

int? targetInstalment(
  LoanBalance balance,
  int rate,
  DateTime start,
  DateTime target, {
  bool weekly = false,
  DateTime? anchor,
  Map<DateTime, int> dated = const {},
}) {
  bool reaches(int value) =>
      forecastGoldLoan(
        balance,
        rate,
        start,
        value,
        weekly: weekly,
        until: target,
        anchor: anchor,
        dated: dated,
      ) !=
      null;
  var low = 0, high = (balance.principal + balance.interest) * 2 + 1;
  if (!reaches(high)) return null;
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
