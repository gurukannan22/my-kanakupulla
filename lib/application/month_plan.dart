import 'dart:math' as math;

import '../domain/budget.dart';
import '../domain/debt.dart';
import '../domain/gold_loan.dart';
import '../domain/insights.dart';
import '../domain/ledger.dart';
import '../domain/month_plan.dart';
import '../domain/planner.dart';
import '../domain/statistics_period.dart';
import '../domain/tracked_plan.dart';
import 'app_controller.dart';
import 'dues.dart';

const usualIncomeKey = 'usual-income';

/// Adds up one line while the records and dues are read.
class _Line {
  _Line(this.part, this.kind, this.title, {this.category, this.accountId});
  final MonthPart part;
  final MonthLineKind kind;
  final String title;
  final String? category, accountId;
  final parts = <String>{};
  int done = 0, toCome = 0;
  DateTime? doneOn, next;
  bool estimated = false;

  void paid(int amount, DateTime on) {
    done += amount;
    if (doneOn == null || on.isAfter(doneOn!)) doneOn = localDay(on);
  }

  void due(int amount, DateTime on, {bool estimate = false}) {
    toCome += amount;
    if (next == null || on.isBefore(next!)) next = localDay(on);
    estimated |= estimate;
  }
}

extension MonthPlanBook on AppController {
  /// The plan of the month [date] is in: what is recorded so far and what is
  /// still to come. Null in Together, which has no private accounts.
  MonthPlanView? monthPlan(DateTime date, {DateTime? now}) {
    if (workspace != 'me') return null;
    final today = localDay(now ?? DateTime.now());
    final month = DateTime(date.year, date.month);
    final span = StatSpan(month, DateTime(month.year, month.month + 1, 0));
    final past = span.last.isBefore(today), current = span.contains(today);
    final key = monthKey(month), plans = monthPlans;
    final records = transactions;
    final byId = {for (final a in accounts) a.id: a};
    final cash = {
      for (final a in accounts)
        if (isSpendable(a)) a.id,
    };
    final planOf = planByRecord;
    final before = finishedBefore(
      current || past ? month : DateTime(today.year, today.month),
    );
    final lines = <String, _Line>{};

    bool isCard(LedgerAccount? a) =>
        a?.kind == AccountKind.liability && a?.icon == 'card';

    /// The line a planned payment belongs to. Null when no money leaves the
    /// bank for it: it is charged to a card, or moves between own accounts.
    (String, _Line)? lineOf(PlannerItem plan) {
      final from = byId[plan.account], to = byId[plan.destinationAccount];
      if (from != null && !cash.contains(from.id)) return null;
      if (to != null) {
        if (isCard(to)) return ('card-${to.id}', _cardLine(to));
        final aside = to.kind == AccountKind.asset;
        if (cash.contains(to.id) && goalForPlan(plan) == null) return null;
        return (
          'plan-${plan.id}',
          _Line(
            aside ? MonthPart.setAside : MonthPart.mustPay,
            aside ? MonthLineKind.investment : MonthLineKind.loan,
            plan.title,
            accountId: to.id,
          ),
        );
      }
      if (plan.isTracked) {
        return (
          'trackers',
          _Line(
            MonthPart.mustPay,
            MonthLineKind.trackers,
            'Subscriptions and refills',
          ),
        );
      }
      return (
        'plan-${plan.id}',
        _Line(
          MonthPart.mustPay,
          MonthLineKind.bill,
          plan.title,
          category: plan.note.trim(),
        ),
      );
    }

    _Line at(String key, _Line fresh) => lines.putIfAbsent(key, () => fresh);

    // What is recorded in the month. Everything not claimed here is income
    // or everyday spending.
    final entries = cashEntries(records);
    final shares = {for (final e in entries) e.record.id: e.expense};
    final claimed = <String>{...planOf.keys};
    for (final t in records) {
      final pledge = isPledgeRecord(t);
      // The interest part of paying a person back is a record of its own.
      final owedTo = t.id.startsWith('debt-interest-') ? debtRepaidBy(t) : null;
      final interest = owedTo?.kind == DebtKind.borrowed;
      if (pledge || interest) claimed.add(t.id);
      if (!span.contains(t.date.toLocal())) continue;
      final out = -t.postings
          .where((p) => cash.contains(p.accountId))
          .fold<int>(0, (sum, p) => sum + p.amountPaise);
      if (out <= 0) continue;
      final amount = t.kind == TransactionKind.expense
          ? math.min(out, shares[t.id] ?? out)
          : out;
      if (pledge) {
        at(
          'pledges',
          _Line(MonthPart.mustPay, MonthLineKind.pledge, 'Gold loans'),
        ).paid(amount, t.date);
        continue;
      }
      if (interest) {
        at('debt-${owedTo!.id}', _personLine(owedTo)).paid(amount, t.date);
        continue;
      }
      if (planOf[t.id] case final plan?) {
        if (lineOf(plan) case (final key, final line)) {
          at(key, line)
            ..paid(amount, t.date)
            ..parts.add(plan.id);
        }
        continue;
      }
      if (t.kind != TransactionKind.transfer ||
          t.balanceAdjustmentPaise != null) {
        continue;
      }
      final debt = debtRepaidBy(t);
      if (debt?.kind == DebtKind.borrowed) {
        at('debt-${debt!.id}', _personLine(debt)).paid(amount, t.date);
        continue;
      }
      final goal = goalFundedBy(t);
      if (goal != null) {
        final title = goals.where((g) => g.id == goal).firstOrNull?.title;
        at(
          'goal-$goal',
          _Line(MonthPart.setAside, MonthLineKind.goal, title ?? 'Goal'),
        ).paid(amount, t.date);
        continue;
      }
      final to = t.postings
          .where((p) => p.amountPaise > 0 && !cash.contains(p.accountId))
          .map((p) => byId[p.accountId])
          .nonNulls
          .firstOrNull;
      if (to == null) continue;
      if (isCard(to)) {
        at('card-${to.id}', _cardLine(to)).paid(amount, t.date);
      } else if (to.kind == AccountKind.liability) {
        at(
          'loan-${to.id}',
          _Line(
            MonthPart.mustPay,
            MonthLineKind.loan,
            to.name,
            accountId: to.id,
          ),
        ).paid(amount, t.date);
      } else {
        at(
          'invest-${to.id}',
          _Line(
            MonthPart.setAside,
            MonthLineKind.investment,
            to.name,
            accountId: to.id,
          ),
        ).paid(amount, t.date);
      }
    }

    final bills = <({String category, String? spentFor, int amount})>[];
    if (!past) {
      _addDues(at, lineOf, bills, span: span, today: today, current: current);
      _addCards(
        at,
        lines,
        byId,
        cash,
        before,
        span: span,
        today: today,
        current: current,
      );
      _addPledges(at, span: span, today: today, current: current);
      _addDebts(at, span: span, today: today, current: current);
      _addGoals(at, lines, span: span, today: today);
    }
    for (final e in entries) {
      if (planOf[e.record.id] != null &&
          e.expense > 0 &&
          span.contains(e.date.toLocal())) {
        bills.add((
          category: e.category,
          spentFor: e.spentFor,
          amount: e.expense,
        ));
      }
    }

    final budgetsNow = budgetsForTotal([
      for (final b in budgets)
        if (!b.oneTime && b.periodMonths == 1) b,
    ]);
    final everyday = everydayMoney(
      month: span,
      before: past ? const [] : before,
      entries: entries.where((e) => !claimed.contains(e.record.id)),
      fromCash: (e) => e.record.postings.any((p) => cash.contains(p.accountId)),
      budgets: budgetsNow,
      bills: bills,
    );

    final result = [
      ..._incomeLines(
        [
          for (final e in entries)
            if (e.income > 0 &&
                e.record.postings.any((p) => cash.contains(p.accountId)))
              e,
        ],
        past ? const [] : before,
        span: span,
        past: past,
      ),
      for (final MapEntry(key: id, value: line) in lines.entries)
        if (line.done > 0 || line.toCome > 0)
          MonthLine(
            key: id,
            part: line.part,
            kind: line.kind,
            title: line.title,
            usual: line.done + line.toCome,
            done: line.done,
            settled: past || (line.done > 0 && line.toCome == 0),
            changedTo: past ? null : plans.changed(key, id),
            day: line.next ?? line.doneOn,
            count: math.max(1, line.parts.length),
            estimated: line.estimated,
            category: line.category,
            accountId: line.accountId,
          ),
      if (budgetsNow.isNotEmpty)
        MonthLine(
          key: 'budgets',
          part: MonthPart.everyday,
          kind: MonthLineKind.budgets,
          title: budgetsNow.length == 1
              ? budgetsNow.single.title
              : 'From your ${budgetsNow.length} budgets',
          usual: everyday.budgets,
          done: everyday.budgetsSpent,
          settled: past,
          changedTo: past ? null : plans.changed(key, 'budgets'),
          count: budgetsNow.length,
        ),
      if (budgetsNow.isEmpty || everyday.other + everyday.otherSpent > 0)
        MonthLine(
          key: 'everyday',
          part: MonthPart.everyday,
          kind: MonthLineKind.everyday,
          title: budgetsNow.isEmpty ? 'Usual spending' : 'Other spending',
          usual: everyday.other,
          done: everyday.otherSpent,
          settled: past,
          changedTo: past ? null : plans.changed(key, 'everyday'),
          estimated: true,
        ),
    ];
    final order = {for (final (i, line) in result.indexed) line.key: i};
    result.sort((a, b) {
      if (a.part != b.part) return a.part.index.compareTo(b.part.index);
      final on = switch ((a.day, b.day)) {
        (final x?, final y?) => x.compareTo(y),
        (null, null) => 0,
        (null, _) => 1,
        _ => -1,
      };
      return on != 0 ? on : order[a.key]!.compareTo(order[b.key]!);
    });
    final warning = !current
        ? null
        : paymentShortfalls(asOf: now)
              .where((w) => !localDay(w.day).isAfter(span.last))
              .firstOrNull;
    return MonthPlanView(
      month: month,
      lines: result,
      past: past,
      current: current,
      planned: plans.finished[key],
      short: warning == null
          ? null
          : (
              account: byId[warning.item.account]?.name ?? 'Your account',
              payment: warning.item.title,
              amount: warning.shortage,
              day: warning.day,
            ),
    );
  }

  /// Marks the plan of [month] as finished, which stops its reminder and
  /// keeps its totals to compare with later.
  void finishMonthPlan(DateTime month) {
    final view = monthPlan(month);
    if (view == null || view.past) return;
    saveMonthPlans(monthPlans.withFinished(monthKey(view.month), view.totals));
  }

  /// Saves [next]. A plan that is already finished keeps its totals up to date.
  void changeMonthPlans(MonthPlans next, DateTime month) {
    saveMonthPlans(next);
    if (monthPlans.finished.containsKey(monthKey(month))) {
      finishMonthPlan(month);
    }
  }

  static _Line _cardLine(LedgerAccount card) => _Line(
    MonthPart.mustPay,
    MonthLineKind.card,
    '${card.name} bill',
    accountId: card.id,
  );

  static _Line _personLine(Debt debt) =>
      _Line(MonthPart.mustPay, MonthLineKind.person, 'Pay back ${debt.person}');

  /// Planned payments and card bills with a date in the month. In the current
  /// month, late ones still have to be paid too.
  void _addDues(
    _Line Function(String, _Line) at,
    (String, _Line)? Function(PlannerItem) lineOf,
    List<({String category, String? spentFor, int amount})> bills, {
    required StatSpan span,
    required DateTime today,
    required bool current,
  }) {
    final days = paymentDay(span.last).difference(paymentDay(today)).inDays;
    for (final due in duesWithin(days, now: today, unrecordedOnly: true)) {
      if (!current && localDay(due.date).isBefore(span.start)) continue;
      final amount = due.amount;
      if (amount == null) continue;
      if (due.card case final card?) {
        at(
          'card-${card.id}',
          _cardLine(card),
        ).due(amount, due.date, estimate: true);
        continue;
      }
      final plan = due.plan!;
      final statement = accounts
          .where((a) => a.id == plan.repaymentCardId)
          .firstOrNull;
      if (statement != null) {
        at('card-${statement.id}', _cardLine(statement)).due(amount, due.date);
        continue;
      }
      if (plan.destinationAccount.isEmpty) {
        bills.add((
          category: plan.note.trim().isEmpty ? 'Other' : plan.note.trim(),
          spentFor: plan.spentFor,
          amount: amount,
        ));
      }
      if (lineOf(plan) case (final key, final line)) {
        at(key, line)
          ..due(amount, due.date, estimate: due.estimated)
          ..parts.add(plan.id);
      }
    }
  }

  /// A bill that is not made yet will hold more than what is owed today, so
  /// a card is expected to cost at least what was usually paid to it.
  void _addCards(
    _Line Function(String, _Line) at,
    Map<String, _Line> lines,
    Map<String, LedgerAccount> byId,
    Set<String> cash,
    List<StatSpan> before, {
    required StatSpan span,
    required DateTime today,
    required bool current,
  }) {
    final paid = <String, int>{};
    for (final t in transactions) {
      if (t.kind != TransactionKind.transfer ||
          !before.any((s) => s.contains(t.date.toLocal())) ||
          !t.postings.any(
            (p) => p.amountPaise < 0 && cash.contains(p.accountId),
          )) {
        continue;
      }
      for (final p in t.postings) {
        if (p.amountPaise > 0 && byId[p.accountId]?.icon == 'card') {
          paid[p.accountId] = (paid[p.accountId] ?? 0) + p.amountPaise;
        }
      }
    }
    final billed = {
      for (final due in cardDuesOn(today))
        if (due.billed && span.contains(due.date)) due.card.id,
    };
    for (final card in activeAccounts.where((a) => a.icon == 'card')) {
      final usual = (paid[card.id] ?? 0) ~/ before.length;
      final line = lines['card-${card.id}'];
      final known = (line?.done ?? 0) + (line?.toCome ?? 0);
      if (usual <= known || billed.contains(card.id)) continue;
      // Paid this month and nothing more asked for.
      if (current && (line?.done ?? 0) > 0) continue;
      final due = card.cardDetails?.paymentDue;
      at('card-${card.id}', _cardLine(card)).due(
        usual - known,
        nextMonth(span.start, 0, due?.day ?? span.last.day),
        estimate: true,
      );
    }
  }

  /// A payoff schedule's payments, or the interest due at a renewal.
  void _addPledges(
    _Line Function(String, _Line) at, {
    required StatSpan span,
    required DateTime today,
    required bool current,
  }) {
    for (final loan in ownGoldLoans) {
      final owed = loan.balance(today);
      final total = owed.principal + owed.interest;
      if (total <= 0) continue;
      final renewal = localDay(loan.terms.last.renewal);
      final scheduled = switch (loan.schedule) {
        final plan? => _scheduledIn(plan, span),
        null => 0,
      };
      final paid = [
        for (final p in loan.payments)
          if (span.contains(p.date)) p.principal + p.interest,
      ].fold<int>(0, (sum, v) => sum + v);
      final late = current && renewal.isBefore(span.start);
      final asked = scheduled > 0
          ? math.min(scheduled - paid, total)
          : span.contains(renewal) || late
          ? loan.balance(renewal.isAfter(today) ? renewal : today).interest
          : 0;
      if (asked <= 0) continue;
      at(
          'pledges',
          _Line(MonthPart.mustPay, MonthLineKind.pledge, 'Gold loans'),
        )
        ..due(
          asked,
          scheduled > 0 || late ? span.last : renewal,
          estimate: scheduled == 0,
        )
        ..parts.add(loan.id);
    }
  }

  static int _scheduledIn(PayoffSchedule plan, StatSpan span) {
    var sum = 0;
    for (final e in plan.dated.entries) {
      if (span.contains(e.key)) sum += e.value;
    }
    final anchor = localDay(plan.anchor);
    if (plan.weekly) {
      for (
        var day = span.start;
        !day.isAfter(span.last);
        day = DateTime(day.year, day.month, day.day + 1)
      ) {
        if (!day.isBefore(anchor) && day.weekday == anchor.weekday) {
          sum += plan.amount;
        }
      }
    } else if (!nextMonth(span.start, 0, anchor.day).isBefore(anchor)) {
      sum += plan.amount;
    }
    return sum;
  }

  /// Money borrowed from people that is due back.
  void _addDebts(
    _Line Function(String, _Line) at, {
    required StatSpan span,
    required DateTime today,
    required bool current,
  }) {
    for (final debt in debts) {
      final on = debt.dueDate;
      if (on == null ||
          debt.isClosed ||
          debt.kind != DebtKind.borrowed ||
          debt.remainingPaise <= 0 ||
          localDay(on).isAfter(span.last) ||
          (!current && localDay(on).isBefore(span.start))) {
        continue;
      }
      final owed = debt.owedOn(on.isBefore(today) ? today : on);
      at('debt-${debt.id}', _personLine(debt)).due(owed, on);
    }
  }

  /// An even share of what each dated goal still needs. Goals with their own
  /// planned payment are counted by that payment.
  void _addGoals(
    _Line Function(String, _Line) at,
    Map<String, _Line> lines, {
    required StatSpan span,
    required DateTime today,
  }) {
    final planned = goalsWithPlans;
    for (final goal in goals) {
      final target = goal.targetDate;
      if (target == null ||
          goal.isGold ||
          !goal.active ||
          planned.contains(goal.id) ||
          localDay(target).isBefore(span.start)) {
        continue;
      }
      final key = 'goal-${goal.id}';
      final done = lines[key]?.done ?? 0;
      final months =
          (target.year - today.year) * 12 + target.month - today.month + 1;
      final share = (goal.remainingPaise + done + months - 1) ~/ months;
      if (share <= done) continue;
      at(
        key,
        _Line(MonthPart.setAside, MonthLineKind.goal, goal.title),
      ).due(share - done, span.last, estimate: true);
    }
  }

  /// The owner's own lines first take the income that matches them, and the
  /// usual income gets the rest.
  List<MonthLine> _incomeLines(
    List<CashEntry> entries,
    List<StatSpan> before, {
    required StatSpan span,
    required bool past,
  }) {
    final plans = monthPlans, key = monthKey(span.start);
    final left = [
      for (final e in entries)
        if (span.contains(e.date.toLocal())) e,
    ];
    final result = <MonthLine>[];
    // One month's lines are the more exact ones, so they match first.
    final own = [
      for (final i in plans.income.values)
        if (i.month == key) i,
      for (final i in plans.income.values)
        if (i.month == null) i,
    ];
    var every = 0;
    for (final income in own) {
      if (income.month == null) every += income.amount;
      final name = income.title.trim().toLowerCase();
      final match =
          left
              .where(
                (e) =>
                    e.record.title.trim().toLowerCase() == name ||
                    e.record.payeeName.toLowerCase() == name ||
                    e.category.trim().toLowerCase() == name,
              )
              .firstOrNull ??
          left
              .where(
                (e) => (e.income - income.amount).abs() * 20 <= income.amount,
              )
              .firstOrNull;
      left.remove(match);
      if (past && match == null) continue;
      result.add(
        MonthLine(
          key: 'income-${income.id}',
          part: MonthPart.moneyIn,
          kind: MonthLineKind.income,
          title: income.title,
          usual: income.amount,
          done: match?.income ?? 0,
          settled: past || match != null,
          changedTo: past ? null : plans.changed(key, 'income-${income.id}'),
          day: match == null
              ? nextMonth(span.start, 0, income.day)
              : localDay(match.date.toLocal()),
          incomeId: income.id,
        ),
      );
    }
    final usual = usualIncome(entries, before);
    // Income added by hand for every month is part of the usual income.
    final rest = usual == null ? 0 : usual.amount - every;
    final expected = usual != null && rest * 10 > usual.amount ? rest : 0;
    final received = left.fold<int>(0, (sum, e) => sum + e.income);
    final changed = past ? null : plans.changed(key, usualIncomeKey);
    if (expected > 0 || received > 0 || changed != null) {
      final asked = changed ?? expected;
      result.add(
        MonthLine(
          key: usualIncomeKey,
          part: MonthPart.moneyIn,
          kind: MonthLineKind.income,
          title:
              usual?.salary ??
                  (left.isNotEmpty &&
                      left.every((e) => e.category.toLowerCase() == 'salary'))
              ? 'Salary'
              : expected > 0
              ? 'Usual income'
              : 'Money received',
          usual: expected,
          done: received,
          // A few rupees less than usual is not still on its way.
          settled: past || (received > 0 && received * 10 >= asked * 9),
          changedTo: changed,
          day: received > 0
              ? localDay(
                  left
                      .reduce((a, b) => b.income > a.income ? b : a)
                      .date
                      .toLocal(),
                )
              : usual == null
              ? null
              : nextMonth(span.start, 0, usual.day),
          estimated: true,
        ),
      );
    }
    return result;
  }
}
