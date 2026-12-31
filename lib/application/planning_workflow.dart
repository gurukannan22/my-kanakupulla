part of 'app_controller.dart';

enum _PlanRecordResult { unchanged, recovered, recorded }

mixin _PlanningWorkflow on _BookState, _SavingsWorkflow {
  void saveItem(PlannerItem item, {String? goalId}) {
    if (item.workspace != workspace) throw StateError('Workspace changed');
    if (item.isTransfer) {
      final accounts = activeAccountsFor(item.workspace);
      final source = accounts.where((a) => a.id == item.account).firstOrNull;
      final target = accounts
          .where((a) => a.id == item.destinationAccount)
          .firstOrNull;
      if (source == null ||
          target == null ||
          !acceptsPaymentSource(
            source,
            item.payment.preset,
            destination: target,
          ) ||
          (goalId?.isNotEmpty == true && source.kind != AccountKind.asset)) {
        throw StateError(
          'Choose an eligible payment account and a different destination.',
        );
      }
    }
    if (goalId != null) {
      if (goalId.isNotEmpty) {
        final goal = _goalsFor('me').where((g) => g.id == goalId).firstOrNull;
        final targetIsGold = _repo
            .accountsFor('me')
            .any((a) => a.id == item.destinationAccount && a.isGoldInvestment);
        if (!item.isTransfer ||
            item.workspace != 'me' ||
            item.autoPost ||
            goal == null ||
            (goal.isGold && !targetIsGold)) {
          throw StateError(
            'Choose a compatible personal goal and confirm each transfer.',
          );
        }
      }
      if (item.workspace == 'me') {
        if (goalId.isEmpty) {
          _savings.goalByPlan.remove(item.id);
        } else {
          _savings.goalByPlan[item.id] = goalId;
        }
      }
    }
    if (item.workspace == 'me') _rememberSpentFor(item.spentFor);
    restorePlanItem(item);
    _notifyDurable();
  }

  /// Load saved schedules even if their accounts now need correction.
  void restorePlanItem(PlannerItem item) {
    final isFixedDeposit =
        item.isTransfer &&
        _repo
            .accountsFor(item.workspace)
            .any(
              (a) =>
                  a.id == item.destinationAccount &&
                  a.termDepositType == TermDepositType.fixed,
            );
    _storeItem(
      isFixedDeposit || item.payment.preset == PaymentPreset.fd
          ? item.once()
          : item,
    );
  }

  void _storeItem(PlannerItem item) {
    if (item.workspace != workspace) throw StateError('Workspace changed');
    _items.removeWhere((i) => i.workspace == workspace && i.id == item.id);
    _items.add(item);
  }

  void removeItem(String id) {
    _items.removeWhere((i) => i.workspace == workspace && i.id == id);
    if (workspace == 'me') _savings.goalByPlan.remove(id);
    _notifyDurable();
  }

  /// Records made for [item], newest first: the ones it posted, the ones it was
  /// matched with, and others with the same name.
  List<LedgerTransaction> paymentsForPlan(PlannerItem item) {
    final key = titleKey(item.title);
    return _repo.transactionsFor(item.workspace).where((record) {
      if (record.id.startsWith('bill-${item.id}-')) return true;
      final occurrence = _savings.paymentOccurrences[record.id];
      if (occurrence != null) return occurrence.startsWith('${item.id}@');
      return record.kind == TransactionKind.expense &&
          record.refundOf == null &&
          key.length > 2 &&
          titleKey(record.matchName) == key;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  /// Stops or restarts a tracked plan. Its history stays.
  void setPlanStopped(PlannerItem item, {required bool stopped}) {
    if (!items.contains(item)) return;
    _storeItem(PlannerItem.fromJson({...item.toJson(), 'done': stopped}));
    _notifyDurable();
  }

  /// Moves a tracked plan forward without a ledger record, for a skipped
  /// renewal, a free one, or one paid outside this book.
  bool advancePlan(PlannerItem item, {DateTime? on}) {
    if (item.type != PlanType.bill ||
        item.done ||
        item.date == null ||
        !items.contains(item)) {
      return false;
    }
    _storeItem(item.advance(paidOn: on));
    _notifyDurable();
    return true;
  }

  DateTime? _dateAfterSkippedMonth(PlannerItem item, DateTime today) {
    final date = item.date;
    if (workspace != 'me' ||
        item.workspace != 'me' ||
        item.type != PlanType.bill ||
        item.done ||
        item.payment.dateUnknown ||
        date == null ||
        date.year != today.year ||
        date.month != today.month ||
        !_items.contains(item) ||
        occurrenceRecorded(item, date)) {
      return null;
    }
    final anchor = item.anchorDay == 0 ? date.day : item.anchorDay;
    DateTime next;
    if (item.payment.stock != null || !item.repeats) {
      next = nextMonth(date, 1, anchor);
    } else if (item.payment.everyDays > 0) {
      final daysLeft = DateTime.utc(
        today.year,
        today.month + 1,
      ).difference(paymentDay(date)).inDays;
      final every = item.payment.everyDays;
      next = DateTime(
        date.year,
        date.month,
        date.day + ((daysLeft + every - 1) ~/ every) * every,
      );
    } else {
      next = nextMonth(date, item.interval, anchor);
    }
    final end = item.payment.endDate;
    if ((end != null && paymentDay(next).isAfter(paymentDay(end))) ||
        planPastMaturity(
          PlannerItem.fromJson({
            ...item.toJson(),
            'date': next.toIso8601String(),
          }),
        )) {
      return null;
    }
    return next;
  }

  bool canSkipPlanThisMonth(PlannerItem item, DateTime today) =>
      _dateAfterSkippedMonth(item, today) != null;

  /// Moves just this month's scheduled payments, keeping the original terms
  /// and writing neither a payment nor a paid occurrence.
  void Function()? skipPlanThisMonth(PlannerItem item, {DateTime? today}) {
    final next = _dateAfterSkippedMonth(item, today ?? DateTime.now());
    if (next == null) return null;
    final updated = PlannerItem.fromJson({
      ...item.toJson(),
      'date': next.toIso8601String(),
      'anchor': item.anchorDay == 0 ? item.date!.day : item.anchorDay,
    });
    _storeItem(updated);
    _notifyDurable();
    return () {
      if (workspace != 'me' ||
          !_items.contains(updated) ||
          occurrenceRecorded(updated, next)) {
        return;
      }
      _storeItem(item);
      _notifyDurable();
    };
  }

  LedgerAccount? _valuationAccount(PlannerItem item) {
    final date = item.date;
    if (item.type != PlanType.investment ||
        (item.workspace != 'me' && (item.workspace != 'together' || !linked)) ||
        item.amount < 0 ||
        date == null ||
        paymentDay(date).isAfter(paymentDay(DateTime.now()))) {
      return null;
    }
    return activeAccountsFor(item.workspace)
        .where(
          (a) =>
              a.id == item.account && isInvestmentHolding(a) && !isMatured(a),
        )
        .firstOrNull;
  }

  /// Saves a new value and its optional balance change in one book revision.
  bool saveInvestmentValuation(
    PlannerItem item, {
    required bool updateBalance,
    GoldHolding? goldHolding,
  }) {
    final account = _valuationAccount(item);
    if (!item.tracksValuationApplication ||
        item.done ||
        account == null ||
        (goldHolding != null && !account.hasGoldWeight) ||
        itemsFor(item.workspace).any((existing) => existing.id == item.id)) {
      return false;
    }
    return _asOneChange(() {
      _items.add(item);
      if (goldHolding != null) _storeGoldHolding(account.id, goldHolding);
      _notifyDurable();
      return !updateBalance || _applyValuation(item);
    });
  }

  /// The open private accounts whose gold has a weight.
  List<LedgerAccount> get weighedGold => [
    for (final a in activeAccountsFor('me'))
      if (goldHolding(a) != null && !isMatured(a)) a,
  ];

  /// The ones whose balance today is not what [price] makes them worth. One
  /// whose weight is out of date waits for its new weight, because the old one
  /// would turn the latest purchase into a loss.
  List<LedgerAccount> goldToRevalue(GoldPrice price) {
    final today = DateTime.now(), records = _repo.transactionsFor('me');
    return [
      for (final a in weighedGold)
        if (accountBalanceOn(a, records, today) !=
                goldHolding(a)!.worthAt(price) &&
            !goldWeightOutdated(a))
          a,
    ];
  }

  /// Values every weighed holding at [price], as one change. Returns how many
  /// were updated.
  ///
  /// Each holding keeps one value a day, under the same ids on every phone, so
  /// a price that is read often leaves no trail and two phones never add up.
  int updateGoldValues(GoldPrice price) {
    final due = goldToRevalue(price);
    if (due.isEmpty) return 0;
    return _asOneChange(() {
      final now = DateTime.now();
      var updated = 0;
      for (final account in due) {
        final item = PlannerItem(
          id: 'valuation-gold-${account.id}-${savingsDay(now)}',
          workspace: 'me',
          type: PlanType.investment,
          account: account.id,
          title: account.name,
          date: now,
          amount: goldHolding(account)!.worthAt(price),
        );
        final index = _items.indexWhere(
          (i) => i.id == item.id && i.workspace == 'me',
        );
        if (index < 0) {
          if (saveInvestmentValuation(item, updateBalance: true)) updated++;
        } else {
          _replaceTodaysValue(account, item, index);
          updated++;
        }
      }
      return updated;
    });
  }

  void _replaceTodaysValue(LedgerAccount account, PlannerItem item, int index) {
    final records = _repo.transactionsFor('me'), id = 'value-${item.id}';
    final change = item.amount - accountBalanceOn(account, records, item.date!);
    final before = records.where((t) => t.id == id).firstOrNull;
    final difference =
        change +
        (before?.postings
                .where((p) => p.accountId == account.id)
                .fold<int>(0, (sum, p) => sum + p.amountPaise) ??
            0);
    if (before != null) _repo.removeTransaction('me', id);
    if (difference != 0) {
      addTransaction(
        _valuationPosting(
          account,
          workspace: 'me',
          title: item.title,
          date: item.date!,
          difference: difference,
          id: id,
        ),
      );
    }
    _shiftNextValuation(Posting(account.id, -change), item.date!);
    _items[index] = PlannerItem.fromJson({...item.toJson(), 'done': true});
    _notifyDurable();
  }

  bool canApplySavedValuation(PlannerItem item) {
    final account = _valuationAccount(item);
    if (account == null || !itemsFor(item.workspace).contains(item)) {
      return false;
    }
    final today = DateTime.now();
    final worth = investmentWorths(
      accounts: [account],
      transactions: _repo.transactionsFor(item.workspace),
      items: itemsFor(item.workspace),
      days: [today],
      today: today,
    ).single;
    return worth.waitingValues.contains(item);
  }

  bool applyValuation(PlannerItem item) {
    if (item.tracksValuationApplication && !canApplySavedValuation(item)) {
      return false;
    }
    return _applyValuation(item);
  }

  bool _applyValuation(PlannerItem item) {
    final account = _valuationAccount(item);
    if (account == null ||
        (item.tracksValuationApplication && item.done) ||
        !itemsFor(item.workspace).contains(item)) {
      return false;
    }
    final date = item.date!;
    final difference =
        item.amount -
        accountBalanceOn(account, _repo.transactionsFor(item.workspace), date);
    if (difference == 0 && !item.tracksValuationApplication) {
      return false;
    }
    return _asOneChange(() {
      if (difference != 0) {
        addTransaction(
          _valuationPosting(
            account,
            workspace: item.workspace,
            title: item.title,
            date: date,
            difference: difference,
            id: item.tracksValuationApplication ? 'value-${item.id}' : null,
          ),
        );
        _shiftNextValuation(
          Posting(account.id, -difference),
          date,
          workspaceId: item.workspace,
        );
      }
      if (item.tracksValuationApplication) {
        _items[_items.indexOf(item)] = PlannerItem.fromJson({
          ...item.toJson(),
          'done': true,
        });
        _notifyDurable();
      }
      return true;
    });
  }

  List<LedgerAccount> repaymentDestinations(PlanType type) => activeAccounts
      .where(
        (a) =>
            a.kind == AccountKind.liability &&
            (type != PlanType.card || a.icon == 'card'),
      )
      .toList();

  bool repay(PlannerItem item, int payment, String from, String to) {
    if (!items.contains(item) ||
        item.done ||
        ![PlanType.loan, PlanType.card].contains(item.type)) {
      return false;
    }
    final boundCardId = item.repaymentCardId;
    if (boundCardId != null && boundCardId != to) return false;
    if (!activeAccounts.any(
          (a) => a.id == from && a.kind == AccountKind.asset,
        ) ||
        !repaymentDestinations(item.type).any((a) => a.id == to)) {
      return false;
    }
    final interestDue = item.type == PlanType.loan && item.basis > 0
        ? item.basis
        : 0;
    if (payment <= 0 || payment > item.amount + interestDue) return false;
    final interest = payment.clamp(0, interestDue),
        principal = payment - interest;
    final id = DateTime.now().microsecondsSinceEpoch;
    void post(int p, String creditor, TransactionKind kind, String category) {
      if (p == 0) return;
      final tx = LedgerTransaction(
        id: 'payment-$id-$creditor',
        workspaceId: workspace,
        title: item.title,
        date: DateTime.now(),
        kind: kind,
        category: category,
        accountLabel: accounts.firstWhere((a) => a.id == from).name,
        status: RecordStatus.verified,
        postings: [Posting(from, -p), Posting(creditor, p)],
      );
      _repo.addTransaction(tx);
      audit(workspace, 'Repayment', tx);
    }

    post(interest, 'expense', TransactionKind.expense, 'Interest');
    post(principal, to, TransactionKind.transfer, 'Repayment');
    saveItem(
      PlannerItem.fromJson({
        ...item.toJson(),
        'amount': item.amount - principal,
        'basis': interestDue - interest,
        'done': payment == item.amount + interestDue,
        if (item.type == PlanType.card) 'destinationAccount': to,
      }),
    );
    return true;
  }

  void recordDueBills(DateTime today) {
    var changed = false;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final spaces = ['me', if (linked) 'together'];
    for (final space in spaces) {
      final due = _items
          .where(
            (i) =>
                i.workspace == space &&
                i.type == PlanType.bill &&
                i.autoPost &&
                goalForPlan(i) == null &&
                !i.payment.variableAmount,
          )
          .toList();
      for (final initial in due) {
        var current = initial;
        var steps = 0;
        while (!current.done &&
            current.date != null &&
            current.date!.isBefore(tomorrow) &&
            steps < 120) {
          steps++;
          final result = _recordPlanInSpace(current, space);
          if (result == _PlanRecordResult.unchanged) break;
          changed = true;
          current = _items.firstWhere(
            (i) => i.workspace == space && i.id == current.id,
            orElse: () => current.advance(),
          );
        }
      }
    }
    if (changed) _notifyDurable();
  }

  // A refill can fall due on a date it already had, after its count is
  // corrected. Its number keeps the two payments apart.
  static String _refillSuffix(PlannerItem item) =>
      item.payment.stock == null ? '' : '-r${item.payment.stock!.refills}';

  static String _occurrenceId(PlannerItem item, [DateTime? date]) =>
      'bill-${item.id}-${(date ?? item.date!).toIso8601String()}${_refillSuffix(item)}';

  static String _occurrenceKey(PlannerItem item, DateTime date) =>
      '${item.id}@${savingsDay(date)}${_refillSuffix(item)}';

  /// Whether the payment of [item] on [date] is already in the records, such
  /// as one recorded ahead of its day.
  bool occurrenceRecorded(PlannerItem item, DateTime date) {
    return _savings.paymentOccurrences.containsValue(
          _occurrenceKey(item, date),
        ) ||
        _repo
            .transactionsFor(item.workspace)
            .any((t) => t.id == _occurrenceId(item, date));
  }

  bool needsPlanConfirmation(PlannerItem item) =>
      item.type == PlanType.bill &&
      (goalForPlan(item) != null || item.payment.hasPlanConfirmationTerms);

  List<LedgerTransaction> plannedTransferMatches(
    PlannerItem item, {
    int? paidAmount,
  }) {
    if (!needsPlanConfirmation(item) ||
        item.date == null ||
        item.workspace != 'me') {
      return const [];
    }
    final amount = paidAmount ?? item.amount;
    final date = item.date!;
    final occurrence = _occurrenceId(item);
    final due = DateTime.utc(date.year, date.month, date.day);
    return _repo.transactionsFor(item.workspace).where((record) {
      final day = DateTime.utc(
        record.date.year,
        record.date.month,
        record.date.day,
      );
      if (_isPledgeRecord(record) ||
          record.id == occurrence ||
          _savings.fundingByTransfer.containsKey(record.id) ||
          _savings.paymentOccurrences.containsKey(record.id) ||
          record.amountPaise != amount ||
          day.difference(due).inDays.abs() > 7 ||
          savingsDay(record.date).compareTo(savingsDay(DateTime.now())) > 0) {
        return false;
      }
      if (!item.isTransfer) {
        return record.kind == TransactionKind.expense &&
            record.refundOf == null &&
            record.postings.length == 2 &&
            record.postings.any(
              (p) => p.accountId == item.account && p.amountPaise == -amount,
            );
      }
      return _isTransferBetween(
            record,
            item.account,
            item.destinationAccount,
          ) ||
          (record.id.startsWith('import-${item.account}-') &&
              record.kind == TransactionKind.expense &&
              record.refundOf == null &&
              record.split == null &&
              refundable(record) == record.amountPaise &&
              record.postings.length == 2 &&
              record.postings.any(
                (p) => p.accountId == item.account && p.amountPaise == -amount,
              ) &&
              record.postings.any(
                (p) => p.accountId == 'expense' && p.amountPaise == amount,
              )) ||
          _isImportedGoalCredit(record, item, amount);
    }).toList();
  }

  bool _isImportedGoalCredit(
    LedgerTransaction record,
    PlannerItem item,
    int amount,
  ) =>
      record.id.startsWith('import-${item.destinationAccount}-') &&
      record.kind == TransactionKind.income &&
      record.postings.length == 2 &&
      record.postings.any(
        (p) =>
            p.accountId == item.destinationAccount && p.amountPaise == amount,
      ) &&
      record.postings.any(
        (p) => p.accountId == 'income' && p.amountPaise == -amount,
      );

  List<LedgerTransaction> plannedTransferOtherSide(
    PlannerItem item,
    LedgerTransaction match, {
    int? paidAmount,
  }) => plannedTransferMatches(item, paidAmount: paidAmount)
      .where(
        (record) =>
            item.isTransfer &&
            savingsDay(record.date) == savingsDay(match.date) &&
            (_isImportedGoalCredit(match, item, paidAmount ?? item.amount)
                ? record.kind == TransactionKind.expense
                : _isImportedGoalCredit(
                    record,
                    item,
                    paidAmount ?? item.amount,
                  )),
      )
      .toList();

  bool recordPlan(
    PlannerItem item, {
    LedgerTransaction? match,
    LedgerTransaction? otherSide,
    DateTime? paidOn,
    int? paidAmount,
    int? goldMg,
    bool recordSeparately = false,
  }) {
    final result = _recordPlanInSpace(
      item,
      workspace,
      match: match,
      otherSide: otherSide,
      paidOn: paidOn,
      paidAmount: paidAmount,
      goldMg: goldMg,
      recordSeparately: recordSeparately,
    );
    if (result != _PlanRecordResult.unchanged) _notifyDurable();
    return result == _PlanRecordResult.recorded ||
        (needsPlanConfirmation(item) && result == _PlanRecordResult.recovered);
  }

  _PlanRecordResult _recordPlanInSpace(
    PlannerItem item,
    String space, {
    LedgerTransaction? match,
    LedgerTransaction? otherSide,
    DateTime? paidOn,
    int? paidAmount,
    int? goldMg,
    bool recordSeparately = false,
  }) {
    final current = _items
        .where((i) => i.workspace == space && i.id == item.id)
        .firstOrNull;
    final amount = paidAmount ?? item.amount;
    if (!identical(current, item) ||
        item.done ||
        item.payment.paymentsLeft == 0 ||
        amount <= 0 ||
        (paidAmount != null && !needsPlanConfirmation(item))) {
      return _PlanRecordResult.unchanged;
    }
    final spaceAccounts = activeAccountsFor(space);
    final account = spaceAccounts
        .where((a) => a.id == item.account)
        .firstOrNull;
    if (account == null) return _PlanRecordResult.unchanged;
    final destination = item.isTransfer
        ? spaceAccounts
              .where((a) => a.id == item.destinationAccount)
              .firstOrNull
        : null;
    if (item.isTransfer &&
        (space != 'me' ||
            destination == null ||
            !acceptsPaymentSource(
              account,
              item.payment.preset,
              destination: destination,
            ))) {
      return _PlanRecordResult.unchanged;
    }
    if (destination != null &&
        goalForFundedDeposit(destination) != null &&
        fundedFixedDepositPrincipal(destination) > 0) {
      return _PlanRecordResult.unchanged;
    }
    if (item.payment.preset == PaymentPreset.jewellery &&
        (destination?.icon != 'jewellery' ||
            destination?.kind != AccountKind.asset)) {
      return _PlanRecordResult.unchanged;
    }
    if (item.payment.preset == PaymentPreset.creditCardEmi &&
        (destination?.kind != AccountKind.liability ||
            destination?.icon != 'card')) {
      return _PlanRecordResult.unchanged;
    }
    if (item.payment.preset.transfer &&
        item.payment.preset != PaymentPreset.creditCardEmi &&
        destination?.kind != AccountKind.asset) {
      return _PlanRecordResult.unchanged;
    }
    final bill = item.type == PlanType.bill;
    if (!bill && item.type != PlanType.template) {
      return _PlanRecordResult.unchanged;
    }
    if (bill && item.date == null) return _PlanRecordResult.unchanged;
    final date = bill ? item.date! : DateTime.now();
    final actualDate = match?.date ?? paidOn ?? date;
    final goal = linkedGoalForPlan(item);
    final goalId = goalForPlan(item);
    if (goldMg != null && (goldMg <= 0 || goal?.isGold != true)) {
      return _PlanRecordResult.unchanged;
    }
    final confirmed = needsPlanConfirmation(item);
    final occurrence = bill ? _occurrenceKey(item, date) : '';
    final paymentEnd = item.payment.endDate;
    if ((confirmed &&
            paymentDay(actualDate).isAfter(paymentDay(DateTime.now()))) ||
        (paymentEnd != null &&
            paymentDay(date).isAfter(paymentDay(paymentEnd)))) {
      return _PlanRecordResult.unchanged;
    }
    final maturity = destination == null
        ? null
        : investmentPaymentEndDate(destination);
    if (maturity != null &&
        (savingsDay(date).compareTo(savingsDay(maturity)) > 0 ||
            savingsDay(actualDate).compareTo(savingsDay(maturity)) > 0)) {
      return _PlanRecordResult.unchanged;
    }
    if (goalId != null &&
        (account.kind != AccountKind.asset ||
            destination?.kind != AccountKind.asset ||
            goal == null ||
            (goal.isGold && destination?.isGoldInvestment != true) ||
            savingsDay(actualDate).compareTo(savingsDay(DateTime.now())) > 0)) {
      return _PlanRecordResult.unchanged;
    }
    final id = bill
        ? _occurrenceId(item)
        : 'template-${DateTime.now().microsecondsSinceEpoch}';
    void advance([DateTime? paid]) {
      var next =
          (destination?.termDepositType == TermDepositType.fixed ||
                      item.payment.preset == PaymentPreset.fd
                  ? item.once()
                  : item)
              .advance(paidOn: paid ?? actualDate);
      if (maturity != null &&
          savingsDay(next.date!).compareTo(savingsDay(maturity)) > 0) {
        next = PlannerItem.fromJson({
          ...next.toJson(),
          'date': date.toIso8601String(),
          'done': true,
        });
      }
      _items.removeWhere((i) => i.workspace == space && i.id == item.id);
      _items.add(next);
    }

    GoalFunding funding() => GoalFunding(
      goalId: goalId!,
      planId: item.id,
      dueDay: savingsDay(date),
      fromAccountId: account.id,
      toAccountId: destination!.id,
      goldMg: goldMg,
    );
    final recovered = _repo
        .transactionsFor(space)
        .where((t) => t.id == id)
        .firstOrNull;
    if (recovered != null) {
      if (bill) {
        if (goalId != null &&
            _isTransferBetween(recovered, account.id, destination!.id)) {
          _savings.fundingByTransfer.putIfAbsent(id, funding);
        }
        advance(recovered.date);
        // A restored schedule can lag the ledger. Advance it without reposting
        // the existing payment, and let catch-up continue with later dates.
        return _PlanRecordResult.recovered;
      }
      return _PlanRecordResult.unchanged;
    }
    if (goalId != null &&
        _savings.fundingByTransfer.values.any(
          (link) => link.planId == item.id && link.dueDay == savingsDay(date),
        )) {
      advance();
      return _PlanRecordResult.recovered;
    }
    if (confirmed &&
        space == 'me' &&
        _savings.paymentOccurrences.containsValue(occurrence)) {
      advance();
      return _PlanRecordResult.recovered;
    }
    final candidates = confirmed
        ? plannedTransferMatches(item, paidAmount: amount)
        : const <LedgerTransaction>[];
    if (match != null
        ? !candidates.contains(match)
        : !recordSeparately && candidates.isNotEmpty) {
      return _PlanRecordResult.unchanged;
    }
    if (otherSide != null &&
        (match == null ||
            !plannedTransferOtherSide(
              item,
              match,
              paidAmount: amount,
            ).contains(otherSide))) {
      return _PlanRecordResult.unchanged;
    }
    final record = LedgerTransaction(
      id: match?.id ?? id,
      workspaceId: space,
      title: match?.title ?? item.title,
      date: paidOn == null && match == null ? date : actualDate,
      kind: destination == null
          ? TransactionKind.expense
          : TransactionKind.transfer,
      category: destination == null
          ? (item.note.isEmpty ? 'Other' : item.note)
          : 'Transfer',
      accountLabel: destination == null
          ? account.name
          : '${account.name} → ${destination.name}',
      status: RecordStatus.verified,
      spentFor: space == 'me' && destination == null
          ? (match?.spentFor ?? item.spentFor)
          : null,
      payee: match?.payee,
      labels: match?.labels ?? const [],
      foreignAmount: match?.foreignAmount,
      postings: [
        Posting(account.id, -amount),
        Posting(destination?.id ?? 'expense', amount),
      ],
    );
    if (match == null ||
        (item.isTransfer && match.kind != TransactionKind.transfer)) {
      if (match != null) _repo.removeTransaction(space, match.id);
      _repo.addTransaction(record);
    }
    if (otherSide != null) {
      _repo.removeTransaction(space, otherSide.id);
      matchedImports.updateAll(
        (key, id) => id == otherSide.id ? record.id : id,
      );
      matchedImports[otherSide.id] = record.id;
      audit(space, 'Matched transfer statement entry', otherSide);
    }
    if (goalId != null) _savings.fundingByTransfer[record.id] = funding();
    if (confirmed && space == 'me') {
      _savings.paymentOccurrences[record.id] = occurrence;
    }
    if (bill && destination == null && item.linkedListId != null) {
      final self = this as AppController;
      final targetList = self.listById(item.linkedListId!);
      if (targetList != null && targetList.isSplit && !targetList.isLocked) {
        final members = self.membersForList(targetList.id);
        final me = members.where((m) => m.isMe).firstOrNull;
        final active = eligibleMembersForDate(members, record.date);
        final participants = active.isNotEmpty
            ? active
            : members.where((m) => !m.archived && !m.isKitty).toList();
        if (participants.isNotEmpty) {
          final dayKey = savingsDay(date);
          self.addSplitEntry(
            listId: targetList.id,
            title: item.title,
            date: record.date,
            category: item.note.isEmpty ? 'Other' : item.note,
            payerMemberId: me?.id,
            originalMinor: record.amountPaise,
            currencyCode: 'INR',
            overrideAmountPaise: record.amountPaise,
            mode: SplitMode.equal,
            participants: participants,
            linkedTransactionId: space == 'me' ? record.id : null,
            linkedPlannerItemId: item.id,
            occurrenceKey: dayKey,
            deterministicId: 'plan-${item.id}-$dayKey',
          );
        }
      }
    }
    audit(
      space,
      match != null
          ? (item.isTransfer
                ? 'Matched planned transfer'
                : 'Matched planned payment')
          : destination != null
          ? 'Transfer recorded'
          : bill
          ? 'Bill recorded'
          : 'Template used',
      record,
    );
    if (bill) advance();
    return _PlanRecordResult.recorded;
  }

  List<LedgerTransaction> jewelleryTopUpMatches(
    LedgerAccount source,
    DateTime date,
    int amount,
  ) => _repo
      .transactionsFor('me')
      .where(
        (record) =>
            record.kind == TransactionKind.expense &&
            record.refundOf == null &&
            record.split == null &&
            record.postings.length == 2 &&
            paymentDay(record.date) == paymentDay(date) &&
            record.postings.any(
              (p) => p.accountId == source.id && p.amountPaise == -amount,
            ) &&
            record.postings.any(
              (p) => p.accountId == 'expense' && p.amountPaise == amount,
            ) &&
            !_savings.paymentOccurrences.containsKey(record.id),
      )
      .toList();

  bool redeemJewelleryAdvance(
    LedgerAccount advance, {
    required int applied,
    required DateTime date,
    LedgerAccount? paidFrom,
    int topUp = 0,
    LedgerTransaction? match,
    bool recordTopUpSeparately = false,
  }) {
    final accounts = activeAccountsFor('me');
    if (workspace != 'me' ||
        !accounts.contains(advance) ||
        advance.icon != 'jewellery' ||
        advance.kind != AccountKind.asset ||
        applied <= 0 ||
        topUp < 0 ||
        paymentDay(date).isAfter(paymentDay(DateTime.now()))) {
      return false;
    }
    if (topUp > 0 &&
        (paidFrom == null ||
            !accounts.contains(paidFrom) ||
            paidFrom.id == advance.id ||
            paidFrom.kind != AccountKind.asset ||
            paidFrom.icon == 'jewellery')) {
      return false;
    }
    final available = accountBalance(advance, transactions);
    final balanceOnPurchase = accountBalance(
      advance,
      transactions.where((t) => !paymentDay(t.date).isAfter(paymentDay(date))),
    );
    if (applied > available || applied > balanceOnPurchase) return false;
    final matches = topUp > 0
        ? jewelleryTopUpMatches(paidFrom!, date, topUp)
        : const <LedgerTransaction>[];
    if (match != null
        ? !matches.contains(match)
        : !recordTopUpSeparately && matches.isNotEmpty) {
      return false;
    }
    final purchase = LedgerTransaction(
      id: 'jewellery-${DateTime.now().microsecondsSinceEpoch}',
      workspaceId: 'me',
      title: '${advance.name} redemption',
      date: date,
      kind: TransactionKind.expense,
      category: 'Jewellery',
      accountLabel: advance.name,
      status: RecordStatus.verified,
      postings: [Posting(advance.id, -applied), Posting('expense', applied)],
    );
    _repo.addTransaction(purchase);
    audit('me', 'Jewellery advance redeemed', purchase);
    if (topUp > 0) {
      final extra =
          match?.revised(
            category: 'Jewellery',
            status: RecordStatus.verified,
          ) ??
          LedgerTransaction(
            id: '${purchase.id}-top-up',
            workspaceId: 'me',
            title: '${advance.name} purchase · Extra paid',
            date: date,
            kind: TransactionKind.expense,
            category: 'Jewellery',
            accountLabel: paidFrom!.name,
            status: RecordStatus.verified,
            postings: [Posting(paidFrom.id, -topUp), Posting('expense', topUp)],
          );
      if (match != null) _repo.removeTransaction('me', match.id);
      _repo.addTransaction(extra);
      _savings.paymentOccurrences[extra.id] = purchase.id;
      audit('me', 'Jewellery purchase top-up', extra);
    }
    _notifyDurable();
    return true;
  }
}
