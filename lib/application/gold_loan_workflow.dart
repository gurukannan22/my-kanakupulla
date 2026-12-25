part of 'app_controller.dart';

typedef PaymentShortfall = ({
  PlannerItem item,
  DateTime day,
  int before,
  int shortage,
  int expectedIncome,
});

mixin _GoldLoanWorkflow on _BookState, _SavingsWorkflow, _PlanningWorkflow {
  bool _validTerms(PledgeTerms t) =>
      t.rateBps >= 0 &&
      t.rateBps <= 10000 &&
      t.fee >= 0 &&
      t.paidFee >= 0 &&
      !paymentDay(t.start).isAfter(paymentDay(DateTime.now())) &&
      !paymentDay(t.interestDue).isBefore(paymentDay(t.start)) &&
      !paymentDay(t.renewal).isBefore(paymentDay(t.start));

  /// [replacing] is a plain loan account, still without records, that this
  /// pledge takes over from.
  bool createGoldLoan(GoldLoan loan, {LedgerAccount? replacing}) {
    if (workspace != 'me' ||
        loan.opening <= 0 ||
        loan.unpaid < 0 ||
        loan.id.isEmpty ||
        loan.borrower.trim().isEmpty ||
        loan.lender.trim().isEmpty ||
        loan.terms.length != 1 ||
        !_validTerms(loan.terms.single) ||
        loan.terms.single.paidFee != 0 ||
        loan.payments.isNotEmpty ||
        loan.collected != null ||
        _goldLoans.containsKey(loan.id) ||
        accounts.any((a) => a.id == loan.id) ||
        (replacing != null && accountDeletionBlock(replacing) != null)) {
      return false;
    }
    if (replacing != null) _removeAccount(replacing);
    _repo.addAccount(
      LedgerAccount(
        id: loan.id,
        name: loan.title,
        ownerId: 'me',
        kind: AccountKind.liability,
        icon: 'loan',
        openingPaise: -loan.opening,
      ),
    );
    _goldLoans[loan.id] = loan;
    _notifyDurable();
    return true;
  }

  /// Corrects what was entered for a pledge. Payments and the fee paid at a
  /// renewal are records, so they stay as they are.
  bool editGoldLoan(GoldLoan loan, GoldLoan next) {
    final account = _repo
        .accountsFor('me')
        .where((a) => a.id == loan.id)
        .firstOrNull;
    final first = paymentDay(next.terms.first.start);
    if (workspace != 'me' ||
        account == null ||
        _goldLoans[loan.id] != loan ||
        next.id != loan.id ||
        next.opening <= 0 ||
        next.unpaid < 0 ||
        next.borrower.trim().isEmpty ||
        next.lender.trim().isEmpty ||
        paymentDay(next.startDate).isAfter(first) ||
        next.collected != loan.collected ||
        !_sameItems(next.payments, loan.payments) ||
        next.terms.length != loan.terms.length ||
        !next.terms.every(_validTerms)) {
      return false;
    }
    for (var i = 0; i < next.terms.length; i++) {
      if (next.terms[i].paidFee != loan.terms[i].paidFee ||
          next.terms[i].feeAccount != loan.terms[i].feeAccount ||
          (i > 0 &&
              (next.terms[i].start != loan.terms[i].start ||
                  !paymentDay(next.terms[i].start)
                      .isAfter(paymentDay(next.terms[i - 1].start))))) {
        return false;
      }
    }
    final repaid = next.payments.fold(0, (sum, p) => sum + p.principal);
    if (repaid > next.opening ||
        (next.collected != null && repaid != next.opening) ||
        next.payments.any((p) => paymentDay(p.date).isBefore(first))) {
      return false;
    }
    _goldLoans[loan.id] = next;
    _repo.updateAccount(
      LedgerAccount(
        id: account.id,
        name: next.title,
        kind: account.kind,
        ownerId: account.ownerId,
        visibility: account.visibility,
        openingPaise: -next.opening,
        icon: account.icon,
        colorValue: account.colorValue,
        cardDetails: account.cardDetails,
        bankDetails: account.bankDetails,
        archived: account.archived,
      ),
    );
    _notifyDurable();
    return true;
  }

  bool _sameItems(List<PledgePayment> a, List<PledgePayment> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

  /// Why a pledge has to stay, or null when it can be deleted.
  String? goldLoanDeletionBlock(GoldLoan loan) {
    final account = _repo
        .accountsFor('me')
        .where((a) => a.id == loan.id)
        .firstOrNull;
    if (workspace != 'me' || account == null || _goldLoans[loan.id] != loan) {
      return 'This pledge has changed. Reopen it to delete.';
    }
    if (loan.payments.isNotEmpty || loan.terms.any((t) => t.paidFee > 0)) {
      return 'This pledge has recorded payments, so its history is kept.';
    }
    return _linkedDeletionBlock(account);
  }

  bool deleteGoldLoan(GoldLoan loan) {
    if (goldLoanDeletionBlock(loan) != null) return false;
    _goldLoans.remove(loan.id);
    _removeAccount(_repo.accountsFor('me').singleWhere((a) => a.id == loan.id));
    _notifyDurable();
    return true;
  }

  bool renewGoldLoan(GoldLoan loan, PledgeTerms terms) {
    if (workspace != 'me' ||
        _goldLoans[loan.id] != loan ||
        !_validTerms(terms) ||
        !paymentDay(terms.start).isAfter(paymentDay(loan.terms.last.start)) ||
        loan.collected != null ||
        loan.balance(terms.start).principal <= 0 ||
        loan.payments.any(
          (p) => paymentDay(p.date).isAfter(paymentDay(terms.start)),
        )) {
      return false;
    }
    if (terms.paidFee > 0) {
      final from = activeAccounts
          .where((a) => a.id == terms.feeAccount && a.kind == AccountKind.asset)
          .firstOrNull;
      if (from == null) return false;
      final tx = LedgerTransaction(
        id: 'pledge-fee-${loan.id}-${terms.start.microsecondsSinceEpoch}',
        workspaceId: 'me',
        title: loan.title,
        date: terms.start,
        kind: TransactionKind.expense,
        category: 'Loan fees',
        accountLabel: from.name,
        status: RecordStatus.verified,
        postings: [
          Posting(from.id, -terms.paidFee),
          Posting('expense', terms.paidFee),
        ],
      );
      _repo.addTransaction(tx);
      audit('me', 'Gold pledge renewal fee', tx);
    }
    _goldLoans[loan.id] = loan.updated(renewal: terms);
    _notifyDurable();
    return true;
  }

  bool saveGoldSchedule(Iterable<String> ids, PayoffSchedule plan) {
    final selected = ids.toList();
    if (workspace != 'me' ||
        selected.isEmpty ||
        selected.any((id) => !_goldLoans.containsKey(id)) ||
        plan.amount < 0 ||
        (plan.amount == 0 && plan.dated.isEmpty) ||
        plan.dated.values.any((n) => n <= 0)) {
      return false;
    }
    for (final id in selected) {
      _goldLoans[id] = _goldLoans[id]!.updated(plan: plan);
    }
    _notifyDurable();
    return true;
  }

  bool collectGold(GoldLoan loan) {
    final balance = loan.balance(DateTime.now());
    if (workspace != 'me' ||
        _goldLoans[loan.id] != loan ||
        balance.principal + balance.interest != 0 ||
        loan.collected != null) {
      return false;
    }
    _goldLoans[loan.id] = loan.updated(collection: DateTime.now());
    _notifyDurable();
    return true;
  }

  List<LedgerTransaction> goldDebitMatches(
    String account,
    int amount,
    DateTime day,
  ) => workspace != 'me'
      ? const []
      : transactions
            .where(
              (t) =>
                  t.kind == TransactionKind.expense &&
                  t.amountPaise == amount &&
                  paymentDay(t.date) == paymentDay(day) &&
                  t.split == null &&
                  t.refundOf == null &&
                  t.foreignAmount == null &&
                  refundable(t) == amount &&
                  t.postings.length == 2 &&
                  t.postings.any(
                    (p) => p.accountId == account && p.amountPaise == -amount,
                  ) &&
                  t.postings.any(
                    (p) => p.accountId == 'expense' && p.amountPaise == amount,
                  ) &&
                  !_isPledgeRecord(t) &&
                  !_savings.paymentOccurrences.containsKey(t.id) &&
                  !_savings.goalByPurchase.containsKey(t.id) &&
                  !_debts.any((d) => d.id == 'rec-${t.id}'),
            )
            .toList();

  bool payGoldLoan(
    GoldLoan loan, {
    required String from,
    required String payer,
    required DateTime date,
    required int amount,
    required int interest,
    LedgerTransaction? match,
    bool separate = false,
    bool settled = false,
  }) {
    final day = paymentDay(date);
    final source = activeAccounts
        .where((a) => a.id == from && a.kind == AccountKind.asset)
        .firstOrNull;
    if (workspace != 'me' ||
        _goldLoans[loan.id] != loan ||
        loan.collected != null ||
        source == null ||
        payer.trim().isEmpty ||
        amount <= 0 ||
        interest < 0 ||
        interest > amount ||
        day.isAfter(paymentDay(DateTime.now())) ||
        day.isBefore(paymentDay(loan.terms.first.start))) {
      return false;
    }
    final principal = amount - interest;
    final balance = loan.balance(day);
    if (balance.principal + balance.interest <= 0 ||
        principal > balance.principal ||
        (settled &&
            (principal != balance.principal ||
                loan.payments.any((p) => paymentDay(p.date).isAfter(day)))) ||
        principal > loan.balance(DateTime.now()).principal) {
      return false;
    }
    final matches = goldDebitMatches(from, amount, date);
    if (match == null
        ? !separate && matches.isNotEmpty
        : !matches.contains(match)) {
      return false;
    }
    final id = 'pledge-pay-${DateTime.now().microsecondsSinceEpoch}';
    final receipt = PledgePayment(
      id,
      date,
      from,
      payer.trim(),
      principal,
      interest,
      matchId: match?.id,
      settled: settled,
    );
    final records = <LedgerTransaction>[];
    void leg(
      int value,
      String destination,
      TransactionKind kind,
      String category,
    ) {
      if (value == 0) return;
      records.add(
        LedgerTransaction(
          id: records.isEmpty && match != null ? match.id : '$id-$destination',
          workspaceId: 'me',
          title: loan.title,
          date: match?.date ?? date,
          kind: kind,
          category: category,
          accountLabel: source.name,
          status: RecordStatus.verified,
          labels: records.isEmpty && match != null ? match.labels : const [],
          postings: [Posting(from, -value), Posting(destination, value)],
        ),
      );
    }

    leg(principal, loan.id, TransactionKind.transfer, 'Repayment');
    leg(interest, 'expense', TransactionKind.expense, 'Interest');
    if (match != null) {
      audit('me', 'Before gold loan match', match);
      _repo.removeTransaction('me', match.id);
    }
    for (final record in records) {
      _repo.addTransaction(record);
      audit('me', 'Gold loan payment', record);
    }
    _goldLoans[loan.id] = loan.updated(payment: receipt);
    _notifyDurable();
    return true;
  }

  /// Payments in the next month that their account cannot cover.
  List<PaymentShortfall> paymentShortfalls({
    String? account,
    int extra = 0,
    DateTime? asOf,
  }) => [
    for (final p in _projectPayments(
      account: account,
      extra: extra,
      asOf: asOf,
    ))
      if (p.shortage > 0) p,
  ];

  /// The most of [wanted] that can be paid from [account] today while every
  /// payment planned from it in the next month stays covered.
  int coveredExtraPayment(String account, int wanted, {DateTime? asOf}) {
    final today = paymentDay(asOf ?? DateTime.now());
    final source = activeAccounts.where((a) => a.id == account).firstOrNull;
    if (source == null) return 0;
    var most = math.min(
      wanted,
      accountBalance(
        source,
        transactions.where((t) => !paymentDay(t.date).isAfter(today)),
      ),
    );
    for (final p in _projectPayments(account: account, asOf: asOf)) {
      most = math.min(most, -p.shortage);
    }
    return math.max(0, most);
  }

  /// A rolling month including unpaid overdue occurrences. Future ledger
  /// income is shown separately and never funds a commitment in advance.
  /// A negative shortage is what is left after the payment.
  List<PaymentShortfall> _projectPayments({
    String? account,
    int extra = 0,
    DateTime? asOf,
  }) {
    final today = paymentDay(asOf ?? DateTime.now()),
        end = today.add(const Duration(days: 30));
    final history = transactions;
    final balances = {
      for (final a in activeAccounts.where((a) => a.kind == AccountKind.asset))
        a.id:
            accountBalance(
              a,
              history.where((t) => !paymentDay(t.date).isAfter(today)),
            ) -
            (account == a.id ? extra : 0),
    };
    final events = <PlannerItem>[];
    final recorded = history.map((t) => t.id).toSet();
    final linked = _savings.paymentOccurrences.values.toSet();
    for (final item in items.where(
      (i) => i.type == PlanType.bill && i.amount > 0 && i.date != null,
    )) {
      var current = item;
      while (!current.done &&
          !paymentDay(current.date!).isAfter(end) &&
          !planPastMaturity(current)) {
        if (!recorded.contains(_PlanningWorkflow._occurrenceId(current)) &&
            !linked.contains(
              _PlanningWorkflow._occurrenceKey(current, current.date!),
            )) {
          events.add(current);
        }
        final next = current.advance();
        if (next.date == current.date) break;
        current = next;
      }
    }
    events.sort((a, b) {
      final byDay = paymentDay(a.date!).compareTo(paymentDay(b.date!));
      return byDay == 0 ? a.id.compareTo(b.id) : byDay;
    });
    final futureDebits =
        history
            .where(
              (t) =>
                  paymentDay(t.date).isAfter(today) &&
                  !paymentDay(t.date).isAfter(end),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    var debitIndex = 0;
    final projected = <PaymentShortfall>[];
    for (final event in events) {
      while (debitIndex < futureDebits.length &&
          !paymentDay(futureDebits[debitIndex].date)
              .isAfter(paymentDay(event.date!))) {
        for (final leg in futureDebits[debitIndex++].postings) {
          if (leg.amountPaise < 0 && balances.containsKey(leg.accountId)) {
            balances[leg.accountId] =
                balances[leg.accountId]! + leg.amountPaise;
          }
        }
      }
      final before = balances[event.account];
      if (before == null) continue;
      final after = before - event.amount;
      balances[event.account] = after;
      if (after >= 0 && balances.containsKey(event.destinationAccount)) {
        balances[event.destinationAccount] =
            balances[event.destinationAccount]! + event.amount;
      }
      if (account == null || account == event.account) {
        final due = paymentDay(event.date!);
        final expected = history
            .where(
              (t) =>
                  t.kind == TransactionKind.income &&
                  paymentDay(t.date).isAfter(today) &&
                  !paymentDay(t.date).isAfter(due),
            )
            .expand((t) => t.postings)
            .where((p) => p.accountId == event.account && p.amountPaise > 0)
            .fold(0, (s, p) => s + p.amountPaise);
        projected.add((
          item: event,
          day: due,
          before: before,
          shortage: -after,
          expectedIncome: expected,
        ));
      }
    }
    return projected;
  }
}
