import 'gold_loan.dart';
import 'insights.dart';
import 'ledger.dart';
import 'planned_payment.dart';
import 'planner.dart';
import 'statistics_period.dart';

/// What a card asks for next. A card has no saved bill, so the amount is
/// worked out from its records and is an estimate.
typedef CardDue = ({
  LedgerAccount card,
  DateTime date,
  int amount,

  /// False while the bill for [date] is still to come, so more can be added.
  bool billed,
});

/// Days between a bill and its due date when the billing day is not known.
const _usualDaysToPay = 20;

/// The next due date of each of [cards] that has one. The saved date comes
/// round every month. A bill that is past its date and not paid stays until
/// the next bill is made.
List<CardDue> cardDues(
  Iterable<LedgerAccount> cards,
  Iterable<LedgerTransaction> records,
  DateTime today,
) {
  final day = localDay(today);
  final asked = {
    for (final card in cards)
      if (card.icon == 'card' && card.cardDetails?.paymentDue != null)
        card.id: card,
  };
  if (asked.isEmpty) return const [];
  final changes = <String, List<(DateTime, int)>>{};
  for (final t in records) {
    for (final p in t.postings) {
      if (!asked.containsKey(p.accountId)) continue;
      final on = localDay(t.date.toLocal());
      if (!on.isAfter(day)) {
        (changes[p.accountId] ??= []).add((on, p.amountPaise));
      }
    }
  }
  return [
    for (final card in asked.values)
      _cardDue(card, changes[card.id] ?? const [], day),
  ]..sort((a, b) => a.date.compareTo(b.date));
}

CardDue _cardDue(
  LedgerAccount card,
  List<(DateTime, int)> changes,
  DateTime today,
) {
  final details = card.cardDetails!;
  final first = localDay(details.paymentDue!);
  DateTime? last;
  var next = first;
  for (var months = 1; next.isBefore(today); months++) {
    last = next;
    next = nextMonth(first, months, first.day);
  }

  int balance(bool Function(DateTime day) counts) => changes.fold(
    card.openingPaise,
    (sum, c) => counts(c.$1) ? sum + c.$2 : sum,
  );
  final owed = -balance((_) => true);
  DateTime billFor(DateTime due) {
    final billing = details.billingDay;
    if (billing == null) {
      return DateTime(due.year, due.month, due.day - _usualDaysToPay);
    }
    final same = nextMonth(due, 0, billing);
    return same.isBefore(due) ? same : nextMonth(due, -1, billing);
  }

  /// Owed when the bill was made, less everything paid or refunded since.
  int unpaid(DateTime bill) {
    final then = -balance((d) => !d.isAfter(bill));
    final back = changes.fold(
      0,
      (sum, c) => c.$1.isAfter(bill) && c.$2 > 0 ? sum + c.$2 : sum,
    );
    final left = then - back;
    return left <= 0
        ? 0
        : left > owed
        ? (owed < 0 ? 0 : owed)
        : left;
  }

  final nextBill = billFor(next);
  final billed = !nextBill.isAfter(today);
  if (last != null && !billed) {
    final late = unpaid(billFor(last));
    if (late > 0) return (card: card, date: last, amount: late, billed: true);
  }
  return (
    card: card,
    date: next,
    amount: billed ? unpaid(nextBill) : (owed < 0 ? 0 : owed),
    billed: billed,
  );
}

/// One thing to pay: a plan, a card or a gold pledge to renew.
class Due {
  const Due.plan(PlannerItem this.plan, this.date, this.amount)
    : card = null,
      pledge = null,
      billed = true;
  const Due.card(LedgerAccount this.card, this.date, this.amount, this.billed)
    : plan = null,
      pledge = null;
  const Due.pledge(GoldLoan this.pledge, this.date)
    : plan = null,
      card = null,
      amount = null,
      billed = true;

  final DateTime date;

  /// Null for a renewal, whose interest depends on the day it is paid.
  final int? amount;
  final PlannerItem? plan;
  final LedgerAccount? card;
  final GoldLoan? pledge;
  final bool billed;

  bool get estimated => card != null || (plan?.payment.variableAmount ?? false);
}

int _daysApart(DateTime a, DateTime b) =>
    paymentDay(a).difference(paymentDay(b)).inDays.abs();

/// Everything to pay up to [until], late ones first. A saved card statement
/// replaces the estimate for that month's bill. An older unpaid statement and
/// a plan that pays into the card lower it, so nothing is asked for twice.
/// Without [repeats] each plan shows once.
List<Due> duesUntil(
  DateTime until, {
  required DateTime today,
  required Iterable<PlannerItem> plans,
  Iterable<CardDue> cards = const [],
  Iterable<GoldLoan> pledges = const [],
  bool repeats = true,
  bool Function(PlannerItem occurrence)? includePayment,
}) {
  final end = localDay(until);
  final asked = duePayments(plans, end, include: includePayment);
  final seen = <String>{};
  final bills = <DuePayment, CardDue>{};
  for (final statement in asked) {
    if (statement.item.repaymentCardId case final id?) {
      var distance = 10;
      CardDue? nearest;
      for (final card in cards.where((c) => c.card.id == id)) {
        final days = _daysApart(statement.date, card.date);
        if (days < distance ||
            (days == distance &&
                nearest != null &&
                card.date.isBefore(nearest.date))) {
          distance = days;
          nearest = card;
        }
      }
      if (nearest != null) bills[statement] = nearest;
    }
  }
  final replaced = bills.values.toSet();
  return [
    for (final d in asked)
      if (repeats || seen.add(d.item.id)) Due.plan(d.item, d.date, d.amount),
    for (final c in cards)
      if (!c.date.isAfter(end) && !replaced.contains(c))
        if (c.amount -
                asked
                    .where(
                      (d) =>
                          d.item.repaymentCardId == c.card.id &&
                          !bills.containsKey(d) &&
                          localDay(d.date).isBefore(localDay(c.date)),
                    )
                    .fold<int>(0, (sum, d) => sum + d.amount) -
                asked
                    .where(
                      (d) =>
                          d.item.type == PlanType.bill &&
                          d.item.destinationAccount == c.card.id &&
                          !localDay(d.date).isAfter(c.date),
                    )
                    .fold<int>(0, (sum, d) => sum + d.amount)
            case final left when left > 0)
          Due.card(c.card, c.date, left, c.billed),
    for (final loan in pledges)
      if (loan.balance(today) case final b when b.principal + b.interest > 0)
        if (!localDay(loan.terms.last.renewal).isAfter(end))
          Due.pledge(loan, loan.terms.last.renewal),
  ]..sort((a, b) => localDay(a.date).compareTo(localDay(b.date)));
}

/// "3 days late", "Due today" or "Due in 3 days".
String dueInWords(DateTime date, DateTime today) {
  final days = paymentDay(date).difference(paymentDay(today)).inDays;
  return switch (days) {
    -1 => '1 day late',
    < 0 => '${-days} days late',
    0 => 'Due today',
    1 => 'Due tomorrow',
    _ => 'Due in $days days',
  };
}

/// The reminder every card with a due date and something to pay gets: three
/// days before and on the day.
PlannerItem cardReminder(CardDue due) => PlannerItem(
  id: '$cardReminderPrefix${due.card.id}',
  workspace: 'me',
  type: PlanType.card,
  title: due.card.name,
  date: due.date,
  payment: const PlannedPayment(remindDays: 3),
);
const cardReminderPrefix = 'card-due-';

/// The account that last paid into [target], such as the bank a card is
/// usually paid from. [records] come newest first.
String? usualPayer(
  String target,
  Iterable<LedgerTransaction> records, {
  required Set<String> usable,
}) {
  for (final t in records) {
    if (t.kind != TransactionKind.transfer || t.postings.length != 2) continue;
    if (!t.postings.any((p) => p.accountId == target && p.amountPaise > 0)) {
      continue;
    }
    final from = t.postings
        .where((p) => p.amountPaise < 0 && usable.contains(p.accountId))
        .firstOrNull;
    if (from != null) return from.accountId;
  }
  return null;
}
