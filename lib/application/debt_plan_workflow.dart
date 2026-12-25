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
    int paidTo(String id) => [
      for (final t in thisMonth)
        if (t.postings.any(
          (p) => p.amountPaise < 0 && ownMoney.contains(p.accountId),
        ))
          for (final p in t.postings)
            if (p.accountId == id && p.amountPaise > 0) p.amountPaise,
    ].fold(0, (sum, p) => sum + p);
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
      DateTime? due,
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
        due: due,
        included: plan.included[id] ?? include,
      );
    }

    final all = <OwedDebt>[];
    for (final loan in goldLoans) {
      final balance = loan.balance(today);
      final schedule = loan.schedule;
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
          paid: loan.payments
              .where(
                (p) => p.date.year == today.year && p.date.month == today.month,
              )
              .fold(0, (sum, p) => sum + p.principal + p.interest),
          due: loan.terms.last.renewal,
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
      final months = due == null ? 0 : monthsBetween(today, paymentDay(due));
      all.add(
        debt(
          d.id,
          d.person,
          DebtSource.person,
          principal: d.isClosed ? 0 : d.remainingPaise,
          // Spread over the payment days up to the date it is due.
          known: due == null || paymentDay(due).isBefore(today)
              ? 0
              : (d.remainingPaise / (months + 1)).ceil(),
          paid: thisMonth
              .where((t) => (t.settlesDebtId ?? _repaymentDebtId(t)) == d.id)
              .fold(0, (sum, t) => sum + t.amountPaise),
          due: due,
        ),
      );
    }
    return all
        .where((d) => d.owed > 0 || (includePaid && d.paidThisMonth > 0))
        .toList();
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
