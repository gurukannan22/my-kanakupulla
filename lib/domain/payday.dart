import 'dues.dart';
import 'ledger.dart';
import 'planned_payment.dart';
import 'planner.dart';
import 'statistics_period.dart';

/// Days a late salary is still waited for before the next month's counts.
const _waitDays = 5;

/// When money usually comes in next. [waiting] means its day has come and it
/// is not recorded yet.
typedef Payday = ({DateTime date, bool waiting});

/// The usual day of the largest payment in, from the last three finished
/// months. Null unless two of them agree within a week. Only the day is used,
/// so a bonus or a salary paid in parts does not move it.
Payday? nextPayday(
  Iterable<LedgerTransaction> records,
  Set<String> accounts,
  DateTime now,
) {
  final today = localDay(now);
  final earned = [
    for (final t in records)
      if (t.kind == TransactionKind.income &&
          !localDay(t.date.toLocal()).isAfter(today) &&
          t.postings.any(
            (p) => p.amountPaise > 0 && accounts.contains(p.accountId),
          ))
        (
          day: localDay(t.date.toLocal()),
          amount: t.amountPaise,
          salary: t.category.toLowerCase() == 'salary',
        ),
  ];
  final found = <({DateTime day, int amount, bool salary})>[];
  for (var back = 1; back <= 3; back++) {
    final month = DateTime(today.year, today.month - back);
    final all = earned.where(
      (e) => e.day.year == month.year && e.day.month == month.month,
    );
    final pay = all.any((e) => e.salary) ? all.where((e) => e.salary) : all;
    if (pay.isNotEmpty) {
      found.add(pay.reduce((a, b) => b.amount > a.amount ? b : a));
    }
  }
  if (found.length < 2) return null;
  final days = [for (final f in found) f.day.day]..sort();
  final usual = days[days.length ~/ 2];
  // The 30th and the 1st are neighbours.
  if (days.any((d) {
    final apart = (d - usual).abs();
    return (apart > 15 ? 31 - apart : apart) > 7;
  })) {
    return null;
  }
  final least = found.map((f) => f.amount).reduce((a, b) => a < b ? a : b);
  final salaries = [
    for (final f in found)
      if (f.salary) f.amount,
  ]..sort();
  final salaried = salaries.length >= 2;
  final usualSalary = salaried
      ? (salaries[(salaries.length - 1) ~/ 2] +
                salaries[salaries.length ~/ 2]) ~/
            2
      : 0;
  final taggedMonths = {
    for (final e in earned)
      if (e.salary) (e.day.year, e.day.month),
  };
  bool paidFor(DateTime payday) => earned.any(
    (e) =>
        paymentDay(e.day).difference(paymentDay(payday)).inDays.abs() <= 7 &&
        (!salaried || e.salary
            ? e.amount * 2 >= least
            : !taggedMonths.contains((e.day.year, e.day.month)) &&
                  (e.amount - usualSalary).abs() * 4 <= usualSalary),
  );
  for (var ahead = -1; ; ahead++) {
    final date = nextMonth(DateTime(today.year, today.month), ahead, usual);
    final late = paymentDay(today).difference(paymentDay(date)).inDays;
    if (late > _waitDays || paidFor(date)) continue;
    return (date: date, waiting: late >= 0);
  }
}

/// What bank and cash hold after everything to pay before the next payday,
/// and before everyday spending.
class TillPayday {
  const TillPayday({
    required this.held,
    required this.due,
    required this.until,
    required this.payday,
    required this.waiting,
    this.missing = const [],
    this.short,
  });

  final int held, due;

  /// The payday, which is left out, or the last day counted without one.
  final DateTime until;

  /// False when there is no usual payday and the next 30 days are counted.
  final bool payday;

  /// The usual day has come and the money is not recorded yet.
  final bool waiting;

  /// What could not be counted, such as "Axis due date".
  final List<String> missing;

  /// The first account that runs out, even if the others can cover it.
  final ({LedgerAccount account, int amount, DateTime day})? short;

  int get left => held - due;
}

/// Runs [dues] through the balances of [accounts], which are the bank and cash
/// accounts of one person. Null when there is nothing to pay.
TillPayday? tillPayday({
  required DateTime now,
  required Iterable<LedgerAccount> accounts,
  required Iterable<LedgerTransaction> records,
  required Iterable<Due> dues,
  required Payday? payday,
  required DateTime last,
  required Map<String, LedgerAccount> known,
  required String? Function(LedgerAccount card) payerOf,
  List<String> missing = const [],
}) {
  final today = localDay(now);
  final held = {
    for (final a in accounts)
      a.id: accountBalance(
        a,
        records.where((t) => !localDay(t.date.toLocal()).isAfter(today)),
      ),
  };
  final start = held.values.fold(0, (sum, v) => sum + v);

  // Each step takes [amount] from one account, or moves it to another.
  final steps = <({DateTime day, String? from, String? to, int amount})>[];
  final paidAhead = <String, int>{};
  var due = 0;
  for (final t in records) {
    final day = localDay(t.date.toLocal());
    if (!day.isAfter(today) || day.isAfter(last)) continue;
    final change = t.postings
        .where((p) => held.containsKey(p.accountId))
        .fold(0, (sum, p) => sum + p.amountPaise);
    // Money recorded ahead never funds a payment before it arrives.
    if (change > 0) continue;
    due -= change;
    for (final p in t.postings) {
      if (held.containsKey(p.accountId)) {
        steps.add((
          day: day,
          from: p.amountPaise < 0 ? p.accountId : null,
          to: p.amountPaise > 0 ? p.accountId : null,
          amount: p.amountPaise.abs(),
        ));
      } else if (p.amountPaise > 0 && known[p.accountId]?.icon == 'card') {
        paidAhead[p.accountId] = (paidAhead[p.accountId] ?? 0) + p.amountPaise;
      }
    }
  }
  final left = [...missing];
  for (final d in dues) {
    final plan = d.plan;
    var amount = d.amount;
    if (amount == null) {
      left.add('gold loan renewal amount');
      continue;
    }
    final destination = plan?.destinationAccount;
    final bill = plan?.type == PlanType.bill;
    final cardId =
        d.card?.id ??
        plan?.repaymentCardId ??
        (bill && known[destination]?.icon == 'card' ? destination : null);
    String? from = plan?.account;
    // Charged to a card or paid from an investment: no cash leaves.
    if (bill && known.containsKey(from) && !held.containsKey(from)) continue;
    if (cardId != null) {
      final ahead = paidAhead[cardId] ?? 0;
      final used = ahead < amount ? ahead : amount;
      paidAhead[cardId] = ahead - used;
      amount -= used;
      if (!bill || (from ?? '').isEmpty) {
        final card = known[cardId];
        from = card == null ? null : payerOf(card);
      }
    }
    final to = cardId == null ? destination : null;
    if (amount <= 0) continue;
    if (!held.containsKey(to)) due += amount;
    final day = localDay(d.date);
    steps.add((
      day: day.isBefore(today) ? today : day,
      from: from,
      to: to,
      amount: amount,
    ));
  }
  if (due == 0 && left.isEmpty) return null;
  steps.sort((a, b) => a.day.compareTo(b.day));

  final debited = <String>{};
  ({LedgerAccount account, int amount, DateTime day})? short;
  for (var i = 0; i < steps.length; i++) {
    final step = steps[i];
    if (held[step.from] case final balance?) {
      held[step.from!] = balance - step.amount;
      debited.add(step.from!);
    }
    if (held[step.to] case final balance?) {
      held[step.to!] = balance + step.amount;
    }
    final dayEnds = i + 1 == steps.length || steps[i + 1].day != step.day;
    if (!dayEnds || short != null) continue;
    for (final a in accounts) {
      if (held[a.id]! < 0 && debited.contains(a.id)) {
        short = (account: a, amount: -held[a.id]!, day: step.day);
        break;
      }
    }
    debited.clear();
  }
  return TillPayday(
    held: start,
    due: due,
    until: payday?.date ?? last,
    payday: payday != null,
    waiting: payday?.waiting ?? false,
    missing: left,
    short: short,
  );
}
