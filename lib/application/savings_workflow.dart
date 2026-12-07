part of 'app_controller.dart';

typedef GoalContribution = ({LedgerTransaction transfer, GoalFunding link});

typedef DepositInstalment = ({LedgerTransaction record, int principalPaise});

typedef DepositProgress = ({
  List<DepositInstalment> instalments,
  int principalPaise,
  int? interestPaise,
});

mixin _SavingsWorkflow on _BookState {
  @override
  List<Goal> _goalsFor(String space) {
    final goals = [
      ..._repo.goalsFor(space),
      if (space == 'me') ..._savings.goldGoals.values,
    ];
    if (space != 'me' ||
        (_savings.fundingByTransfer.isEmpty &&
            _savings.goalByFundedDeposit.isEmpty)) {
      return goals;
    }
    final deposits = _repo.accountsFor('me');
    final byGoal = <String, List<GoalContribution>>{};
    for (final contribution in _contributions()) {
      (byGoal[contribution.link.goalId] ??= []).add(contribution);
    }
    return [
      for (final goal in goals)
        _withFunding(
          goal,
          byGoal[goal.id] ?? const [],
          deposits.where((account) => goalForFundedDeposit(account) == goal.id),
        ),
    ];
  }

  @override
  Goal? _editableGoal(Goal requested) {
    final current = allGoals
        .where(
          (g) => g.id == requested.id && g.workspaceId == requested.workspaceId,
        )
        .firstOrNull;
    if (current == null ||
        current.savedUnits != requested.savedUnits ||
        current.completed != requested.completed ||
        current.paused != requested.paused) {
      return null;
    }
    if (current.isGold) return _savings.goldGoals[current.id];
    return _repo
        .goalsFor(requested.workspaceId)
        .where((g) => g.id == requested.id)
        .firstOrNull;
  }

  Goal _withFunding(
    Goal goal,
    List<GoalContribution> contributions,
    Iterable<LedgerAccount> fundedDeposits,
  ) {
    if (contributions.isEmpty && fundedDeposits.isEmpty) return goal;
    var total = goal.savedUnits;
    for (final account in fundedDeposits) {
      final counted = contributions
          .where((item) => item.link.toAccountId == account.id)
          .fold(0, (sum, item) => sum + item.transfer.amountPaise);
      final principal = fundedFixedDepositPrincipal(account);
      if (principal > counted) total += principal - counted;
    }
    var reached = goal.reachedDate;
    for (final contribution in contributions.reversed) {
      total += goal.isGold
          ? contribution.link.goldMg ?? 0
          : contribution.transfer.amountPaise;
      if (total >= goal.targetUnits) reached ??= contribution.transfer.date;
    }
    return goal.withProgress(saved: total, reachedDate: reached);
  }

  List<GoalContribution> _contributions() =>
      [
        for (final transfer in _repo.transactionsFor('me'))
          if (_savings.fundingByTransfer[transfer.id] case final link?)
            if (_isTransferBetween(
              transfer,
              link.fromAccountId,
              link.toAccountId,
            ))
              (transfer: transfer, link: link),
      ]..sort((a, b) {
        final byDate = b.transfer.date.compareTo(a.transfer.date);
        return byDate != 0 ? byDate : b.transfer.id.compareTo(a.transfer.id);
      });

  List<GoalContribution> goalContributions(Goal goal) =>
      goal.workspaceId == 'me'
      ? _contributions().where((c) => c.link.goalId == goal.id).toList()
      : const [];

  Goal? linkedGoalForPlan(PlannerItem item) {
    final id = goalForPlan(item);
    return id == null
        ? null
        : _goalsFor('me').where((goal) => goal.id == id).firstOrNull;
  }

  String? goalForPlan(PlannerItem item) =>
      item.workspace == 'me' && item.isTransfer
      ? _savings.goalByPlan[item.id]
      : null;

  String? goalForFundedDeposit(LedgerAccount account) =>
      account.termDepositType == TermDepositType.fixed &&
          account.visibility == Visibility.private
      ? _savings.goalByFundedDeposit[account.id]
      : null;

  int fundedFixedDepositPrincipal(LedgerAccount account) {
    if (account.termDepositType != TermDepositType.fixed ||
        account.visibility != Visibility.private) {
      return 0;
    }
    final sourceIds = _repo
        .accountsFor('me')
        .where((source) => source.isFinancialAccount && source.id != account.id)
        .map((source) => source.id)
        .toSet();
    final today = paymentDay(DateTime.now());
    return _repo.transactionsFor('me').fold(account.openingPaise, (
      sum,
      record,
    ) {
      if (paymentDay(record.date).isAfter(today) ||
          !sourceIds.any(
            (from) => _isTransferBetween(record, from, account.id),
          )) {
        return sum;
      }
      return sum + record.amountPaise;
    });
  }

  bool linkFundedDeposit(
    LedgerAccount account,
    Goal goal, {
    required int expectedPrincipal,
    required List<PlannerItem> expectedPayments,
  }) {
    if (!_repo.accountsFor('me').contains(account) ||
        account.archived ||
        expectedPrincipal <= 0 ||
        fundedFixedDepositPrincipal(account) != expectedPrincipal ||
        goal.workspaceId != 'me' ||
        goal.isGold ||
        !goal.active ||
        _editableGoal(goal) == null) {
      return false;
    }
    final linked = goalForFundedDeposit(account);
    final payments = investmentPayments(account);
    if ((linked != null && linked != goal.id) ||
        payments.length != expectedPayments.length ||
        !payments.every(expectedPayments.contains) ||
        payments.any(
          (item) => goalForPlan(item) != null && goalForPlan(item) != goal.id,
        ) ||
        _contributions().any(
          (entry) =>
              entry.link.toAccountId == account.id &&
              entry.link.goalId != goal.id,
        )) {
      return false;
    }
    _savings.goalByFundedDeposit[account.id] = goal.id;
    for (final item in payments) {
      _items.remove(item);
      _items.add(item.once().advance());
    }
    _notifyDurable();
    return true;
  }

  List<LedgerTransaction> goalPurchases(Goal goal) => goal.workspaceId == 'me'
      ? _repo
            .transactionsFor('me')
            .where(
              (t) =>
                  t.kind == TransactionKind.expense &&
                  t.refundOf == null &&
                  _savings.goalByPurchase[t.id] == goal.id,
            )
            .toList()
      : const [];

  List<LedgerTransaction> availableGoalPurchases(Goal goal) {
    if (goal.workspaceId != 'me' || goal.isGold || !goal.completed) {
      return const [];
    }
    return _repo
        .transactionsFor('me')
        .where(
          (t) =>
              t.kind == TransactionKind.expense &&
              t.refundOf == null &&
              t.status == RecordStatus.verified &&
              !_savings.goalByPurchase.containsKey(t.id),
        )
        .toList();
  }

  bool linkGoalPurchase(Goal goal, LedgerTransaction purchase) {
    if (_editableGoal(goal) == null ||
        !availableGoalPurchases(goal).contains(purchase)) {
      return false;
    }
    _savings.goalByPurchase[purchase.id] = goal.id;
    _notifyDurable();
    return true;
  }

  void unlinkGoalPurchase(Goal goal, LedgerTransaction purchase) {
    if (goal.workspaceId != 'me' ||
        _savings.goalByPurchase[purchase.id] != goal.id) {
      return;
    }
    _savings.goalByPurchase.remove(purchase.id);
    _notifyDurable();
  }

  int goalPurchasedPaise(Goal goal) =>
      goalPurchases(goal)
          .fold(0, (total, record) => total + refundable(record));

  DateTime? accountMaturity(LedgerAccount account) =>
      account.visibility == Visibility.private &&
          account.kind == AccountKind.asset &&
          !account.isGoldInvestment
      ? _savings.maturityByAccount[account.id]
      : null;

  @override
  bool isInvestmentHolding(LedgerAccount account) =>
      account.isInvestmentAccount || accountMaturity(account) != null;

  DateTime? investmentPaymentEndDate(LedgerAccount account) =>
      offlineGoldPlanDetails(account)?.maturity ?? accountMaturity(account);

  List<PlannerItem> investmentPayments(LedgerAccount account) =>
      _items
          .where(
            (item) =>
                item.workspace == 'me' &&
                item.isTransfer &&
                item.destinationAccount == account.id &&
                !item.done &&
                !planPastMaturity(item),
          )
          .toList()
        ..sort(
          (a, b) =>
              (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)),
        );

  bool planPastMaturity(PlannerItem item) {
    if (!item.isTransfer || item.date == null) return false;
    final account = _repo
        .accountsFor(item.workspace)
        .where((a) => a.id == item.destinationAccount)
        .firstOrNull;
    final maturity = account == null ? null : investmentPaymentEndDate(account);
    return maturity != null &&
        savingsDay(item.date!).compareTo(savingsDay(maturity)) > 0;
  }

  bool isMatured(LedgerAccount account, {DateTime? on}) {
    final maturity = accountMaturity(account);
    return maturity != null &&
        savingsDay(maturity).compareTo(savingsDay(on ?? DateTime.now())) <= 0;
  }

  int? depositAnnualRate(LedgerAccount account) =>
      account.termDepositType != null &&
          account.visibility == Visibility.private
      ? _savings.annualRateByAccount[account.id]
      : null;

  @override
  bool _hasDepositPayout(LedgerAccount account) =>
      depositPayout(account) != null;

  DepositProgress recurringDepositProgress(
    LedgerAccount account,
    DateTime today,
  ) {
    final through = paymentDay(today);
    final maturity = accountMaturity(account);
    final interestThrough =
        maturity != null && paymentDay(maturity).isBefore(through)
        ? paymentDay(maturity)
        : through;
    final accounts = _repo.accountsFor('me');
    final sources = {
      for (final source in accounts)
        if (source.kind == AccountKind.asset && source.id != account.id)
          source.id,
    };
    final instalments = <DepositInstalment>[];
    var principal = account.openingPaise;
    final rate = depositAnnualRate(account);
    var estimatedInterest = 0;
    for (final record in _repo.transactionsFor('me')) {
      if (account.termDepositType != TermDepositType.recurring ||
          account.visibility != Visibility.private ||
          record.kind != TransactionKind.transfer ||
          record.status != RecordStatus.verified ||
          record.postings.length != 2 ||
          paymentDay(record.date).isAfter(through) ||
          !record.postings.any(
            (p) => p.amountPaise < 0 && sources.contains(p.accountId),
          )) {
        continue;
      }
      final deposit = record.postings
          .where((p) => p.accountId == account.id && p.amountPaise > 0)
          .firstOrNull;
      if (deposit == null) continue;
      instalments.add((record: record, principalPaise: deposit.amountPaise));
      principal += deposit.amountPaise;
      if (rate != null) {
        estimatedInterest += simpleDepositInterestPaise(
          deposit.amountPaise,
          rate,
          interestThrough.difference(paymentDay(record.date)).inDays,
        );
      }
    }
    return (
      instalments: instalments,
      principalPaise: principal,
      interestPaise: rate == null ? null : estimatedInterest,
    );
  }

  /// A full payout is a real transfer of the remaining deposit balance to an
  /// asset account. A zero balance alone is insufficient evidence of payout.
  LedgerTransaction? depositPayout(LedgerAccount account) {
    if (!isMatured(account)) return null;
    final records = _repo.transactionsFor('me');
    if (accountBalance(account, records) != 0) return null;
    final maturityDay = savingsDay(accountMaturity(account)!);
    final today = savingsDay(DateTime.now());
    final assets = _repo
        .accountsFor('me')
        .where((a) => a.kind == AccountKind.asset && a.id != account.id);
    return records.where((t) {
      final day = savingsDay(t.date);
      return day.compareTo(maturityDay) >= 0 &&
          day.compareTo(today) <= 0 &&
          t.kind == TransactionKind.transfer &&
          t.status == RecordStatus.verified &&
          t.postings.any(
            (p) => p.accountId == account.id && p.amountPaise < 0,
          ) &&
          t.postings.where((p) => p.amountPaise > 0).length == 1 &&
          t.postings.where((p) => p.accountId != 'income').length == 2 &&
          assets.any(
            (a) =>
                t.postings.any((p) => p.accountId == a.id && p.amountPaise > 0),
          );
    }).firstOrNull;
  }

  int depositContributedPaise(LedgerAccount account) => _repo
      .transactionsFor('me')
      .where(
        (t) =>
            t.kind == TransactionKind.transfer &&
            t.status == RecordStatus.verified &&
            t.postings.length == 2 &&
            !t.postings.any((p) => p.accountId == 'equity'),
      )
      .fold(
        account.openingPaise,
        (sum, t) =>
            sum +
            t.postings
                .where((p) => p.accountId == account.id && p.amountPaise > 0)
                .fold(0, (amount, posting) => amount + posting.amountPaise),
      );

  List<LedgerTransaction> depositPayoutMatches(
    LedgerAccount destination,
    DateTime date,
    int amount,
  ) => _repo
      .transactionsFor('me')
      .where(
        (t) =>
            savingsDay(t.date) == savingsDay(date) &&
            t.kind == TransactionKind.income &&
            t.postings.length == 2 &&
            t.postings.any(
              (p) => p.accountId == destination.id && p.amountPaise == amount,
            ) &&
            t.postings.any(
              (p) => p.accountId == 'income' && p.amountPaise == -amount,
            ),
      )
      .toList();

  bool recordDepositPayout(
    LedgerAccount deposit,
    LedgerAccount destination, {
    required int receivedPaise,
    required DateTime date,
    LedgerTransaction? match,
  }) {
    final accounts = _repo.accountsFor('me');
    if (!accounts.contains(deposit) ||
        !accounts.contains(destination) ||
        !isMatured(deposit, on: date) ||
        destination.archived ||
        destination.kind != AccountKind.asset ||
        deposit.id == destination.id ||
        accountMaturity(destination) != null ||
        savingsDay(date).compareTo(savingsDay(DateTime.now())) > 0) {
      return false;
    }

    final records = _repo.transactionsFor('me');
    final principal = accountBalance(deposit, records);
    if (principal <= 0 ||
        receivedPaise < principal ||
        records.any(
          (t) =>
              savingsDay(t.date).compareTo(savingsDay(date)) > 0 &&
              t.postings.any((p) => p.accountId == deposit.id),
        )) {
      return false;
    }
    final candidates = depositPayoutMatches(destination, date, receivedPaise);
    if (match != null ? !candidates.contains(match) : candidates.isNotEmpty) {
      return false;
    }
    if (records.any(
      (t) =>
          t != match &&
          savingsDay(t.date) == savingsDay(date) &&
          t.kind == TransactionKind.transfer &&
          t.postings.any(
            (p) =>
                p.accountId == destination.id && p.amountPaise == receivedPaise,
          ),
    )) {
      return false;
    }

    final id =
        match?.id ?? 'deposit-payout-${DateTime.now().microsecondsSinceEpoch}';
    final interest = receivedPaise - principal;
    final payout = LedgerTransaction(
      id: id,
      workspaceId: 'me',
      title: '${deposit.name} payout',
      date: date,
      kind: TransactionKind.transfer,
      category: 'Deposit payout',
      accountLabel: '${deposit.name} → ${destination.name}',
      status: RecordStatus.verified,
      labels: match?.labels ?? const [],
      postings: [
        Posting(deposit.id, -principal),
        Posting(destination.id, receivedPaise),
        if (interest > 0) Posting('income', -interest),
      ],
    );
    if (match != null) _repo.removeTransaction('me', match.id);
    _repo.addTransaction(payout);
    audit('me', 'Deposit payout', payout);
    _notifyDurable();
    return true;
  }

  bool _isTransferBetween(LedgerTransaction record, String from, String to) =>
      record.kind == TransactionKind.transfer &&
      record.status == RecordStatus.verified &&
      record.postings.length == 2 &&
      record.postings.any((p) => p.accountId == from && p.amountPaise < 0) &&
      record.postings.any((p) => p.accountId == to && p.amountPaise > 0);
}
