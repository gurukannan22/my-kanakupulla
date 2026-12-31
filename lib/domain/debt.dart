import 'dart:math' as math;

import 'planner.dart';

enum DebtKind { lent, borrowed }

enum DebtStatus { active, repaid, forgiven }

enum InterestPer {
  month('per month', 1),
  year('per year', 12);

  const InterestPer(this.label, this.months);
  final String label;
  final int months;
}

/// Simple interest on what is still to be paid back.
class DebtInterest {
  const DebtInterest(this.rateBps, this.per);

  /// Hundredths of a percent for each [per].
  final int rateBps;
  final InterestPer per;

  int get yearlyBps => rateBps * (12 ~/ per.months);

  Map<String, Object> toJson() => {'rate': rateBps, 'per': per.name};

  static DebtInterest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rate = raw['rate'];
    final per = InterestPer.values
        .where((p) => p.name == raw['per'])
        .firstOrNull;
    return rate is int && rate > 0 && rate <= 10000 && per != null
        ? DebtInterest(rate, per)
        : null;
  }

  @override
  bool operator ==(Object other) =>
      other is DebtInterest && other.rateBps == rateBps && other.per == per;
  @override
  int get hashCode => Object.hash(rateBps, per);
}

/// One repayment of a debt with interest, split into its two parts.
class DebtPayment {
  const DebtPayment({
    required this.id,
    required this.date,
    this.principal = 0,
    this.interest = 0,
  });

  final String id;
  final DateTime date;
  final int principal, interest;

  Map<String, Object> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'principal': principal,
    'interest': interest,
  };

  static DebtPayment? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final date = DateTime.tryParse('${raw['date']}');
    final principal = raw['principal'], interest = raw['interest'];
    return raw['id'] is String &&
            date != null &&
            principal is int &&
            interest is int &&
            principal >= 0 &&
            interest >= 0
        ? DebtPayment(
            id: raw['id'] as String,
            date: date,
            principal: principal,
            interest: interest,
          )
        : null;
  }

  static List<DebtPayment> listFrom(Object? raw) => [
    if (raw is List)
      for (final row in raw) ?fromJson(row),
  ];
}

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

class Debt {
  const Debt({
    required this.id,
    required this.workspaceId,
    required this.kind,
    required this.person,
    required this.amountPaise,
    this.repaidPaise = 0,
    required this.date,
    this.dueDate,
    this.closedDate,
    this.note = '',
    this.accountId,
    this.status = DebtStatus.active,
    this.interest,
    this.payments = const [],
  }) : assert(amountPaise > 0 && repaidPaise >= 0);

  final String id, workspaceId, person, note;
  final String? accountId;
  final DebtKind kind;
  final DebtStatus status;
  final int amountPaise, repaidPaise;
  final DateTime date;
  final DateTime? dueDate, closedDate;

  /// Null for a debt without interest.
  final DebtInterest? interest;

  /// Repayments of a debt with interest. [repaidPaise] is the principal repaid
  /// in total, also what was repaid before interest was turned on.
  final List<DebtPayment> payments;

  bool get isClosed => status != DebtStatus.active;
  int get remainingPaise =>
      (amountPaise - repaidPaise).clamp(0, amountPaise).toInt();

  /// Interest up to [asOf], paid or not. It runs by calendar months or years
  /// from the debt's date, and by days within one. Principal repaid on an
  /// unknown date counts as repaid from the start.
  int interestAccrued(DateTime asOf) {
    final terms = interest;
    if (terms == null) return 0;
    final start = _day(date), end = _day(asOf);
    final paid = [
      for (final p in payments)
        if (p.principal > 0) (day: _day(p.date), amount: p.principal),
    ]..sort((a, b) => a.day.compareTo(b.day));
    final dated = paid.fold<int>(0, (sum, p) => sum + p.amount);
    var left = amountPaise - math.max<int>(0, repaidPaise - dated);
    var next = 0, total = 0;
    var from = start;
    for (var period = 1; from.isBefore(end) && left > 0; period++) {
      final to = _day(nextMonth(start, period * terms.per.months, start.day));
      final stop = to.isBefore(end) ? to : end;
      final length = to.difference(from).inDays;
      var weighted = 0, at = from;
      while (at.isBefore(stop)) {
        while (next < paid.length && !paid[next].day.isAfter(at)) {
          left = math.max<int>(0, left - paid[next++].amount);
        }
        final until = next < paid.length && paid[next].day.isBefore(stop)
            ? paid[next].day
            : stop;
        weighted += left * until.difference(at).inDays;
        at = until;
      }
      final whole = length * 10000;
      total +=
          ((BigInt.from(weighted) * BigInt.from(terms.rateBps) +
                      BigInt.from(whole ~/ 2)) ~/
                  BigInt.from(whole))
              .toInt();
      from = to;
    }
    return total;
  }

  /// Interest still to be paid on [asOf].
  int interestDue(DateTime asOf) {
    if (interest == null || isClosed) return 0;
    final day = _day(asOf);
    final paid = payments
        .where((p) => !_day(p.date).isAfter(day))
        .fold(0, (sum, p) => sum + p.interest);
    return math.max(0, interestAccrued(asOf) - paid);
  }

  /// Everything still to be paid on [asOf], interest included.
  int owedOn(DateTime asOf) => remainingPaise + interestDue(asOf);

  Debt copyWith({
    int? repaidPaise,
    DebtStatus? status,
    DateTime? closedDate,
    bool clearClosedDate = false,
    String? note,
    DateTime? dueDate,
    List<DebtPayment>? payments,
  }) => Debt(
    id: id,
    workspaceId: workspaceId,
    kind: kind,
    person: person,
    amountPaise: amountPaise,
    repaidPaise: repaidPaise ?? this.repaidPaise,
    date: date,
    dueDate: dueDate ?? this.dueDate,
    closedDate: clearClosedDate ? null : closedDate ?? this.closedDate,
    note: note ?? this.note,
    accountId: accountId,
    status: status ?? this.status,
    interest: interest,
    payments: payments ?? this.payments,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'space': workspaceId,
    'kind': kind.name,
    'person': person,
    'amount': amountPaise,
    'repaid': repaidPaise,
    'date': date.toIso8601String(),
    'dueDate': dueDate?.toIso8601String(),
    'closedDate': closedDate?.toIso8601String(),
    'note': note,
    'accountId': accountId,
    'status': status.name,
    if (interest != null) 'interest': interest!.toJson(),
    if (payments.isNotEmpty) 'payments': [for (final p in payments) p.toJson()],
  };

  factory Debt.fromJson(Map<String, dynamic> j) {
    final amount = (j['amount'] as num?)?.toInt() ?? 0;
    final repaid = (j['repaid'] as num?)?.toInt() ?? 0;
    if (amount <= 0 || repaid < 0) {
      throw const FormatException('Invalid debt amounts');
    }
    return Debt(
      id: (j['id'] ?? '').toString(),
      workspaceId: (j['space'] ?? 'me').toString(),
      kind: DebtKind.values.firstWhere(
        (k) => k.name == j['kind'],
        orElse: () => DebtKind.lent,
      ),
      person: (j['person'] ?? '').toString(),
      amountPaise: amount,
      repaidPaise: repaid,
      date: DateTime.tryParse((j['date'] ?? '').toString()) ?? DateTime.now(),
      dueDate: DateTime.tryParse((j['dueDate'] ?? '').toString()),
      closedDate: DateTime.tryParse((j['closedDate'] ?? '').toString()),
      note: (j['note'] ?? '').toString(),
      accountId: j['accountId'] as String?,
      status: DebtStatus.values.firstWhere(
        (s) => s.name == j['status'],
        orElse: () => DebtStatus.active,
      ),
      interest: DebtInterest.fromJson(j['interest']),
      payments: DebtPayment.listFrom(j['payments']),
    );
  }
}
