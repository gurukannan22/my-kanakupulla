part of 'app_controller.dart';

typedef GoalContribution = ({LedgerTransaction transfer, GoalFunding link});

typedef DepositInstalment = ({LedgerTransaction record, int principalPaise});

typedef DepositProgress = ({
  EarlierInstalments? earlier,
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

  /// What was entered as already saved, before linked transfers and deposits.
  int enteredGoalSaving(Goal goal) =>
      [
        ..._repo.goalsFor(goal.workspaceId),
        if (goal.workspaceId == 'me') ..._savings.goldGoals.values,
      ].where((g) => g.id == goal.id).firstOrNull?.savedUnits ??
      0;

  /// Deletes [goal] and its links. Records, accounts and planned payments
  /// stay. Returns a way to put it back, or null when it is already gone.
  void Function()? deleteGoal(Goal goal) {
    final personal = goal.workspaceId == 'me';
    if (!personal && !linked) return null;
    final gold = personal ? _savings.goldGoals[goal.id] : null;
    final stored =
        gold ??
        _repo
            .goalsFor(goal.workspaceId)
            .where((g) => g.id == goal.id)
            .firstOrNull;
    if (stored == null) return null;
    Map<String, String> take(Map<String, String> links) {
      if (!personal) return const {};
      final taken = {
        for (final link in links.entries)
          if (link.value == goal.id) link.key: link.value,
      };
      links.removeWhere((key, _) => taken.containsKey(key));
      return taken;
    }

    final plans = take(_savings.goalByPlan);
    final deposits = take(_savings.goalByFundedDeposit);
    final purchases = take(_savings.goalByPurchase);
    final funding = {
      if (personal)
        for (final link in _savings.fundingByTransfer.entries)
          if (link.value.goalId == goal.id) link.key: link.value,
    };
    for (final MapEntry(key: record, value: link) in funding.entries) {
      _savings.fundingByTransfer.remove(record);
      // Keeps the payment marked as made, so its plan never asks again.
      _savings.paymentOccurrences.putIfAbsent(
        record,
        () => '${link.planId}@${link.dueDay}',
      );
    }
    if (gold != null) {
      _savings.goldGoals.remove(goal.id);
    } else {
      _repo.removeGoal(stored);
    }
    _notifyDurable();
    return () {
      if (_goalsFor(goal.workspaceId).any((g) => g.id == goal.id)) return;
      if (gold != null) {
        _savings.goldGoals[goal.id] = gold;
      } else {
        _repo.addGoal(stored);
      }
      _savings.goalByPlan.addAll(plans);
      _savings.goalByFundedDeposit.addAll(deposits);
      _savings.goalByPurchase.addAll(purchases);
      _savings.fundingByTransfer.addAll(funding);
      _notifyDurable();
    };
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

  /// What the planned payments linked to [goal] will add up to by [until], in
  /// paise. A deposit takes none from the day it matures.
  int plannedForGoal(Goal goal, DateTime until) {
    if (goal.workspaceId != 'me') return 0;
    final accounts = {for (final a in _repo.accountsFor('me')) a.id: a};
    final last = paymentDay(until);
    var total = 0;
    for (var item in _items.where((item) => goalForPlan(item) == goal.id)) {
      final account = accounts[item.destinationAccount];
      final ends = account == null ? null : accountMaturity(account);
      for (var i = 0; i < 1200 && !item.done; i++) {
        final date = item.date;
        if (date == null ||
            paymentDay(date).isAfter(last) ||
            (ends != null && !paymentDay(date).isBefore(paymentDay(ends)))) {
          break;
        }
        total += item.amount;
        item = item.advance();
      }
    }
    return total;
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

  List<LedgerAccount> investmentAccountsFor(String space) =>
      space != 'me' && (space != 'together' || !linked)
      ? const []
      : _repo
            .accountsFor(space)
            .where(
              (a) =>
                  a.isFinancialAccount &&
                  a.kind == AccountKind.asset &&
                  isInvestmentHolding(a),
            )
            .toList();

  int investmentTotalFor(String space) => netWorth(
    investmentAccountsFor(space),
    recordsToday(_repo.transactionsFor(space)),
  );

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
    final earlier = earlierInstalments(account);
    final rate = depositAnnualRate(account);
    var principal = account.openingPaise;
    var estimatedInterest = 0;
    if (earlier != null && rate != null) {
      for (final date in earlier.dates) {
        estimatedInterest += simpleDepositInterestPaise(
          earlier.amountPaise,
          rate,
          interestThrough.difference(date).inDays,
        );
      }
      // A balance above the instalments already holds credited interest.
      final credited = principal - earlier.totalPaise;
      if (earlier.count > 0 && credited > 0) {
        principal = earlier.totalPaise;
        estimatedInterest = math.max(estimatedInterest, credited);
      }
    }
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
      earlier: earlier,
      instalments: instalments,
      principalPaise: principal,
      interestPaise: rate == null ? null : estimatedInterest,
    );
  }

  /// The instalments of a recurring deposit paid before it was added here.
  EarlierInstalments? earlierInstalments(LedgerAccount account) =>
      account.termDepositType == TermDepositType.recurring &&
          account.visibility == Visibility.private
      ? _savings.earlierInstalments[account.id]
      : null;

  /// A guess for a deposit whose balance seems to hold instalments that are
  /// still listed as due, until the owner confirms or declines it.
  EarlierInstalments? suggestedEarlierInstalments(
    LedgerAccount account,
    DateTime today,
  ) {
    if (account.termDepositType != TermDepositType.recurring ||
        account.visibility != Visibility.private ||
        _savings.earlierInstalments.containsKey(account.id)) {
      return null;
    }
    final plan = investmentPayments(account)
        .where((item) => item.interval == 1)
        .firstOrNull;
    final first = plan?.date;
    if (plan == null ||
        first == null ||
        plan.amount <= 0 ||
        recurringDepositProgress(account, today).instalments.isNotEmpty) {
      return null;
    }
    final count = likelyPaidInstalments(
      first: first,
      amountPaise: plan.amount,
      balancePaise: account.openingPaise,
      today: today,
    );
    return count == 0
        ? null
        : EarlierInstalments(
            first: first,
            amountPaise: plan.amount,
            count: count,
          );
  }

  bool setEarlierInstalments(
    LedgerAccount account,
    EarlierInstalments earlier,
  ) {
    if (!_repo.accountsFor('me').any((a) => a.id == account.id) ||
        account.termDepositType != TermDepositType.recurring) {
      return false;
    }
    _storeEarlierInstalments(account, earlier);
    _notifyDurable();
    return true;
  }

  /// Keeps the monthly plan in step, so a paid instalment is not shown as due.
  @override
  void _storeEarlierInstalments(
    LedgerAccount account,
    EarlierInstalments earlier,
  ) {
    final before = _savings.earlierInstalments[account.id];
    _savings.earlierInstalments[account.id] = earlier;
    final index = _items.indexWhere(
      (item) =>
          item.workspace == 'me' &&
          item.isTransfer &&
          !item.done &&
          item.interval == 1 &&
          item.destinationAccount == account.id,
    );
    final date = index < 0 ? null : _items[index].date;
    if (date == null) return;
    if (before?.amountPaise != earlier.amountPaise) {
      _items[index] = PlannerItem.fromJson({
        ..._items[index].toJson(),
        'amount': earlier.amountPaise,
      });
    }
    if (before?.next == earlier.next) return;
    // Once the plan has moved on by a recorded payment, it only moves forward.
    final untouched = before == null
        ? recurringDepositProgress(account, DateTime.now()).instalments.isEmpty
        : paymentDay(date) == before.next;
    if (!untouched && !earlier.next.isAfter(paymentDay(date))) return;
    _items[index] = PlannerItem.fromJson({
      ..._items[index].toJson(),
      'date': earlier.next.toIso8601String(),
      'anchor': earlier.first.day,
    });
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
