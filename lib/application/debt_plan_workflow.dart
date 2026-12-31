part of 'app_controller.dart';

/// Money in an account that is not needed for a month.
typedef SpareMoney = ({LedgerAccount account, int amount});

mixin _DebtPlanWorkflow on _BookState, _SavingsWorkflow, _GoldLoanWorkflow {
  DebtPlan get debtPlan => _savings.debtPlan;

  bool saveDebtPlan(DebtPlan plan) {
    if (workspace != 'me' ||
        (plan.monthly != null && plan.monthly! <= 0) ||
        plan.rates.values.any((r) => r < 0 || r > 10000) ||
        plan.payments.values.any((p) => p < 0)) {
      return false;
    }
    _savings.debtPlan = plan;
    _notifyDurable();
    return true;
  }

  /// Everything the owner owes today, whether or not it is in the plan.
  /// With [includePaid], also keeps debts cleared this month for the budget.
  List<OwedDebt> owedDebts(DateTime asOf, {bool includePaid = false}) {
    if (workspace != 'me') return const [];
    final today = paymentDay(asOf), plan = debtPlan;
    final history = transactions;
    final later = [
      for (final t in history)
        if (paymentDay(t.date).isAfter(today)) t,
    ];
    final thisMonth = [
      for (final t in history)
        if (t.date.year == today.year &&
            t.date.month == today.month &&
            !paymentDay(t.date).isAfter(today))
          t,
    ];
    final ownMoney = {
      for (final a in accounts)
        if (a.kind == AccountKind.asset) a.id,
    };
    final cardDueById = {
      for (final c in cardDues(
        accounts.where((a) => a.kind == AccountKind.liability),
        history,
        today,
      ))
        c.card.id: c.date,
    };
    // Two-pass 1-to-1 matching handles same-day payments and reversals.
    // A reversal must be a transfer from the debt back to the same asset
    // account for the exact same amount on or after the payment day. Card
    // purchases post to 'expense', never to ownMoney, so they never cancel.
    int paidTo(String id) {
      final payments = <({DateTime day, String? asset, int amount})>[];
      final returns = <({DateTime day, String asset, int amount})>[];
      for (final t in thisMonth) {
        final day = paymentDay(t.date);
        final ownOut = t.postings
            .where((p) => p.amountPaise < 0 && ownMoney.contains(p.accountId))
            .toList();
        if (ownOut.isNotEmpty) {
          final asset = t.postings.length == 2 && ownOut.length == 1
              ? ownOut.single.accountId
              : null;
          for (final p in t.postings) {
            if (p.accountId == id && p.amountPaise > 0) {
              payments.add((day: day, asset: asset, amount: p.amountPaise));
            }
          }
          continue;
        }
        if (t.kind != TransactionKind.transfer || t.postings.length != 2) {
          continue;
        }
        final debtOut = t.postings
            .where((p) => p.accountId == id && p.amountPaise < 0)
            .firstOrNull;
        final ownIn = t.postings
            .where((p) => ownMoney.contains(p.accountId) && p.amountPaise > 0)
            .firstOrNull;
        if (debtOut != null &&
            ownIn != null &&
            ownIn.amountPaise == -debtOut.amountPaise) {
          returns.add((
            day: day,
            asset: ownIn.accountId,
            amount: ownIn.amountPaise,
          ));
        }
      }
      payments.sort((a, b) => a.day.compareTo(b.day));
      returns.sort((a, b) => a.day.compareTo(b.day));
      for (final r in returns) {
        final match = payments.indexWhere(
          (p) =>
              p.asset == r.asset &&
              p.amount == r.amount &&
              !r.day.isBefore(p.day),
        );
        if (match >= 0) payments.removeAt(match);
      }
      return payments.fold(0, (sum, p) => sum + p.amount);
    }

    int owedOn(LedgerAccount a) {
      final change = later
          .expand((t) => t.postings)
          .where((p) => p.accountId == a.id)
          .fold(0, (sum, p) => sum + p.amountPaise);
      return math.max(0, change - accountBalance(a, history));
    }

    int emi(String id) => items
        .where(
          (i) =>
              i.type == PlanType.bill &&
              !i.done &&
              i.repeats &&
              i.destinationAccount == id,
        )
        .fold(0, (sum, i) => sum + (i.yearlyCost / 12).round());

    DateTime? nextBillDue(String id) {
      DateTime? earliest;
      for (final i in items) {
        if (i.type != PlanType.bill ||
            i.done ||
            !i.repeats ||
            i.destinationAccount != id ||
            i.date == null) {
          continue;
        }
        final d = paymentDay(i.date!);
        if (earliest == null || d.isBefore(earliest)) earliest = d;
      }
      return earliest;
    }

    // Match planned dated payments against recorded pledge payments: exact day
    // first, then up to 3 days early (including across month end), nearest
    // pair first. Each payment is used once and only for the exact same
    // amount, so a paid dated payment stays outside paidThisMonth and is not
    // asked for again. Unrecorded dated payments for today or later stay in.
    ({int paid, Map<DateTime, int> dated}) pledgeSchedule(GoldLoan loan) {
      final recorded = [
        for (final p in loan.payments)
          if (!paymentDay(p.date).isAfter(today))
            (
              day: paymentDay(p.date),
              amount: p.principal + p.interest,
              thisMonth:
                  p.date.year == today.year && p.date.month == today.month,
            ),
      ];
      final usedPayment = List.filled(recorded.length, false);
      final planned = <({DateTime day, int amount})>[];
      if (loan.schedule case final schedule?) {
        final byDay = <DateTime, int>{};
        for (final e in schedule.dated.entries) {
          if (e.value <= 0) continue;
          final d = paymentDay(e.key);
          byDay[d] = (byDay[d] ?? 0) + e.value;
        }
        planned.addAll(
          [for (final e in byDay.entries) (day: e.key, amount: e.value)]
            ..sort((a, b) => a.day.compareTo(b.day)),
        );
      }
      final matchedPlanned = List.filled(planned.length, false);

      // Exact same day and amount first.
      for (var i = 0; i < planned.length; i++) {
        final plan = planned[i];
        final match = [
          for (var j = 0; j < recorded.length; j++)
            if (!usedPayment[j] &&
                recorded[j].day == plan.day &&
                recorded[j].amount == plan.amount)
              j,
        ].firstOrNull;
        if (match != null) {
          matchedPlanned[i] = true;
          usedPayment[match] = true;
        }
      }

      // Then up to 3 days early, nearest pair first.
      final pairs = <({int gap, int plan, int payment})>[];
      for (var i = 0; i < planned.length; i++) {
        if (matchedPlanned[i]) continue;
        final plan = planned[i];
        for (var j = 0; j < recorded.length; j++) {
          if (usedPayment[j] || recorded[j].amount != plan.amount) continue;
          final gap = plan.day.difference(recorded[j].day).inDays;
          if (gap >= 1 && gap <= 3) {
            pairs.add((gap: gap, plan: i, payment: j));
          }
        }
      }
      pairs.sort((a, b) {
        final byGap = a.gap.compareTo(b.gap);
        return byGap != 0
            ? byGap
            : planned[a.plan].day.compareTo(planned[b.plan].day);
      });
      for (final pair in pairs) {
        if (matchedPlanned[pair.plan] || usedPayment[pair.payment]) continue;
        matchedPlanned[pair.plan] = true;
        usedPayment[pair.payment] = true;
      }

      final remainingDated = <DateTime, int>{
        for (var i = 0; i < planned.length; i++)
          if (!matchedPlanned[i] && !planned[i].day.isBefore(today))
            planned[i].day: planned[i].amount,
      };
      final paid = [
        for (var j = 0; j < recorded.length; j++)
          if (!usedPayment[j] && recorded[j].thisMonth) recorded[j].amount,
      ].fold(0, (sum, amount) => sum + amount);
      return (paid: paid, dated: remainingDated);
    }

    OwedDebt debt(
      String id,
      String name,
      DebtSource source, {
      required int principal,
      int interest = 0,
      int? rate,
      int assumedRate = 0,
      int known = 0,
      int assumed = 0,
      int paid = 0,
      int renewalFee = 0,
      DateTime? due,
      Map<DateTime, int> dated = const {},
      bool overdue = false,
      bool include = true,
    }) {
      final setRate = rate ?? plan.rates[id];
      final payment = plan.payments[id] ?? (known > 0 ? known : null);
      return OwedDebt(
        id: id,
        name: name,
        source: source,
        principal: principal,
        interest: interest,
        rateBps: setRate ?? assumedRate,
        rateAssumed: setRate == null && assumedRate > 0,
        payment: payment ?? assumed,
        paymentAssumed: payment == null && assumed > 0,
        paidThisMonth: paid,
        renewalFee: renewalFee,
        due: due,
        dated: dated,
        overdue: overdue,
        included: plan.included[id] ?? include,
      );
    }

    final all = <OwedDebt>[];
    for (final loan in goldLoans) {
      final balance = loan.balance(today);
      final schedule = loan.schedule;
      final pledge = pledgeSchedule(loan);
      all.add(
        debt(
          loan.id,
          loan.title,
          DebtSource.pledge,
          principal: balance.principal,
          interest: balance.interest,
          rate: loan.terms.last.rateBps,
          known: schedule == null
              ? 0
              : schedule.weekly
              ? (schedule.amount * 52 / 12).round()
              : schedule.amount,
          paid: pledge.paid,
          renewalFee: loan.terms.last.fee,
          due: loan.terms.last.renewal,
          dated: pledge.dated,
        ),
      );
    }
    for (final a in accounts) {
      if (a.kind != AccountKind.liability || _goldLoans.containsKey(a.id)) {
        continue;
      }
      final owed = owedOn(a);
      final paid = paidTo(a.id);
      if (a.archived && (owed > 0 || !includePaid)) continue;
      if (a.icon == 'card' || a.cardDetails != null) {
        all.add(
          debt(
            a.id,
            a.name,
            DebtSource.card,
            principal: owed,
            assumedRate: assumedCardRateBps,
            known: emi(a.id),
            assumed: assumedCardMinimum(owed),
            paid: paid,
            due: cardDueById[a.id] ?? nextBillDue(a.id),
            include: _carriesBalance(a, owed == 0 ? paid : owed, today),
          ),
        );
      } else {
        all.add(
          debt(
            a.id,
            a.name,
            DebtSource.loan,
            principal: owed,
            assumedRate: assumedLoanRateBps(
              LoanType.fromLabel(a.bankDetails?.accountType),
            ),
            known: emi(a.id),
            paid: paid,
            due: nextBillDue(a.id),
          ),
        );
      }
    }
    for (final item in items) {
      if (item.type != PlanType.loan || item.done) continue;
      all.add(
        debt(
          item.id,
          item.title,
          DebtSource.entry,
          principal: item.amount,
          interest: math.max(0, item.basis),
          assumedRate: assumedLoanRateBps(null),
          due: item.date,
        ),
      );
    }
    for (final d in debts) {
      if (d.kind != DebtKind.borrowed || (d.isClosed && !includePaid)) continue;
      final due = d.dueDate;
      final overdue =
          !d.isClosed && due != null && paymentDay(due).isBefore(today);
      final months = due == null ? 0 : monthsBetween(today, paymentDay(due));
      final paid = thisMonth
          .where(
            (t) =>
                _debtPaidBy(t) == d.id &&
                t.postings.any(
                  (p) => p.amountPaise < 0 && ownMoney.contains(p.accountId),
                ),
          )
          .fold(0, (sum, t) => sum + t.amountPaise);
      final interest = d.interestDue(today);
      final remaining = d.isClosed ? 0 : d.remainingPaise + interest;
      all.add(
        debt(
          d.id,
          d.person,
          DebtSource.person,
          principal: remaining - interest,
          interest: interest,
          rate: d.interest?.yearlyBps,
          // Spread what was left at the start of the month over the payment
          // days up to due (all of it if overdue), so planDebts and
          // nextPaymentDue subtract paidThisMonth once.
          known: d.isClosed || due == null
              ? 0
              : overdue
              ? remaining + paid
              : ((remaining + paid) / (months + 1)).ceil(),
          paid: paid,
          due: due,
          overdue: overdue,
        ),
      );
    }
    return all
        .where((d) => d.owed > 0 || (includePaid && d.paidThisMonth > 0))
        .toList();
  }

  bool hasCostlyDebt(DateTime today) {
    final cards = {
      for (final a in activeAccounts)
        if (a.icon == 'card') a.id: a,
    };
    return owedDebts(today).any((d) {
      if (d.owed <= 0) return false;
      if (cards[d.id] case final card?) {
        return _carriesBalance(card, d.owed, today);
      }
      return (d.source == DebtSource.loan || d.source == DebtSource.pledge) &&
          !d.rateAssumed &&
          d.rateBps >= 1500;
    });
  }

  /// Purchases stay free of interest for up to 50 days. A card that owes more
  /// than it was used for since then is carrying an older balance.
  bool _carriesBalance(LedgerAccount card, int owed, DateTime today) {
    final since = today.subtract(const Duration(days: 50));
    final recent = transactions
        .where(
          (t) =>
              !paymentDay(t.date).isBefore(since) &&
              !paymentDay(t.date).isAfter(today),
        )
        .expand((t) => t.postings)
        .where((p) => p.accountId == card.id && p.amountPaise < 0)
        .fold(0, (sum, p) => sum - p.amountPaise);
    return owed > recent;
  }

  List<Flow> _finishedMonths(DateTime today) {
    final flows = flowsIn(cashEntries(transactions), [
      for (var back = 1; back <= 3; back++)
        StatSpan(
          DateTime(today.year, today.month - back),
          DateTime(today.year, today.month - back + 1, 0),
        ),
    ]);
    return [
      for (final f in flows)
        if (f.incomeCount > 0 && f.expenseCount > 0) f,
    ];
  }

  /// What usually remains of a month's income after spending, before loan
  /// principal, savings and investments. Null without two finished months.
  int? usualMonthlyLeft(DateTime today) {
    final months = _finishedMonths(today);
    if (months.length < 2) return null;
    final left = months.fold(0, (sum, m) => sum + m.income - m.expense);
    return (left / months.length).round();
  }

  /// The most one account can put towards a debt today while it still covers
  /// a usual month of spending and every payment planned from it in the next
  /// month. Null when that is too little to matter, or spending is not known.
  SpareMoney? spareMoney(DateTime today) {
    final months = _finishedMonths(today);
    if (workspace != 'me' || months.length < 2) return null;
    final spending =
        (months.fold(0, (sum, m) => sum + m.expense) / months.length).round();
    SpareMoney? best;
    for (final a in activeAccounts.where(
      (a) => isSpendable(a) && a.visibility == Visibility.private,
    )) {
      final held = accountBalance(a, transactions);
      if (held <= spending) continue;
      const step = 50000;
      final free =
          (coveredExtraPayment(a.id, held, asOf: today) - spending) ~/
          step *
          step;
      if (free >= 2 * step && free > (best?.amount ?? 0)) {
        best = (account: a, amount: free);
      }
    }
    return best;
  }
}
