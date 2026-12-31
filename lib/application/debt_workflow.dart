part of 'app_controller.dart';

mixin _DebtWorkflow on _BookState {
  bool hasDebtForRecord(LedgerTransaction record) => _debts.any(
    (debt) =>
        debt.workspaceId == record.workspaceId && debt.id == 'rec-${record.id}',
  );

  /// Links an existing ledger record without posting new money movements.
  /// Restore uses [addDebt] separately, even if the original record is gone.
  bool addDebtFromRecord(Debt debt, LedgerTransaction record) {
    if (debt.id != 'rec-${record.id}' ||
        debt.workspaceId != record.workspaceId ||
        record.workspaceId != workspace ||
        (workspace == 'together' && !linked) ||
        hasDebtForRecord(record) ||
        !transactions.any((entry) => entry.id == record.id)) {
      return false;
    }
    addDebt(debt);
    return true;
  }

  void addDebt(Debt debt, {bool postToAccount = false}) {
    if (debt.workspaceId == 'together' && !linked) return;
    if (postToAccount &&
        debt.accountId != null &&
        !activeAccountsFor(debt.workspaceId)
            .any((a) => a.id == debt.accountId)) {
      return;
    }
    _debts.removeWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    _debts.add(debt);
    if (postToAccount && debt.accountId != null) {
      final acct = _repo
          .accountsFor(debt.workspaceId)
          .where((a) => a.id == debt.accountId)
          .firstOrNull;
      if (acct != null) {
        final isLent = debt.kind == DebtKind.lent;
        addTransaction(
          LedgerTransaction(
            id: 'debt-${debt.id}',
            workspaceId: debt.workspaceId,
            title: isLent
                ? 'Lent to ${debt.person}'
                : 'Borrowed from ${debt.person}',
            date: debt.date,
            kind: TransactionKind.transfer,
            category: 'Debt',
            accountLabel: acct.name,
            status: RecordStatus.verified,
            postings: [
              Posting(acct.id, isLent ? -debt.amountPaise : debt.amountPaise),
              Posting('equity', isLent ? debt.amountPaise : -debt.amountPaise),
            ],
          ),
          categoryChosen: true,
        );
        return;
      }
    }
    _notifyDurable();
  }

  /// The record posted when [debt] was added, if it is still kept.
  LedgerTransaction? postedDebtRecord(Debt debt) => _repo
      .transactionsFor(debt.workspaceId)
      .where((t) => t.id == 'debt-${debt.id}')
      .firstOrNull;

  /// Saves changed details of a debt. Only what changed is carried to the
  /// record posted with it; a record the debt was made from is left alone.
  bool editDebt(
    Debt debt, {
    required String person,
    required int amountPaise,
    required DateTime date,
    required DateTime? dueDate,
    required String note,
    required String? accountId,
  }) {
    final index = _debts.indexWhere((d) => identical(d, debt));
    if (index < 0 ||
        (debt.workspaceId == 'together' && !linked) ||
        person.isEmpty ||
        amountPaise <= 0 ||
        amountPaise < debt.repaidPaise) {
      return false;
    }
    final lent = debt.kind == DebtKind.lent;
    final fromRecord = debt.id.startsWith('rec-');
    final moved = accountId != debt.accountId;
    final account = _repo
        .accountsFor(debt.workspaceId)
        .where((a) => a.id == accountId)
        .firstOrNull;
    if (moved && accountId != null && account == null) return false;
    final posted = fromRecord ? null : postedDebtRecord(debt);
    final resized = amountPaise != debt.amountPaise;
    final paid = debt.repaidPaise == amountPaise;
    final status = debt.status == DebtStatus.forgiven
        ? DebtStatus.forgiven
        : paid
        ? DebtStatus.repaid
        : DebtStatus.active;
    final next = Debt(
      id: debt.id,
      workspaceId: debt.workspaceId,
      kind: debt.kind,
      person: person,
      amountPaise: amountPaise,
      repaidPaise: debt.repaidPaise,
      date: date,
      dueDate: dueDate,
      closedDate: status == DebtStatus.active
          ? null
          : debt.closedDate ?? DateTime.now(),
      note: note,
      accountId: accountId,
      status: status,
    );
    String title(String name) => lent ? 'Lent to $name' : 'Borrowed from $name';
    if (posted != null && moved && account == null) {
      revise(posted, null);
    } else if (posted != null &&
        (resized || moved || date != debt.date || person != debt.person)) {
      final amount = resized ? amountPaise : posted.amountPaise;
      revise(
        posted,
        LedgerTransaction(
          id: posted.id,
          workspaceId: posted.workspaceId,
          title: posted.title == title(debt.person)
              ? title(person)
              : posted.title,
          date: date != debt.date ? date : posted.date,
          kind: posted.kind,
          category: posted.category,
          accountLabel: moved ? account!.name : posted.accountLabel,
          status: posted.status,
          visibility: posted.visibility,
          split: posted.split,
          foreignAmount: posted.foreignAmount,
          linkedListId: posted.linkedListId,
          linkedListEntryId: posted.linkedListEntryId,
          payee: posted.payee,
          labels: posted.labels,
          postings: moved || resized
              ? [
                  Posting(
                    moved
                        ? account!.id
                        : posted.postings
                              .firstWhere((p) => p.accountId != 'equity')
                              .accountId,
                    lent ? -amount : amount,
                  ),
                  Posting('equity', lent ? amount : -amount),
                ]
              : posted.postings,
        ),
      );
    } else if (posted == null && !fromRecord && moved && account != null) {
      addDebt(next, postToAccount: true);
      return _debts.contains(next);
    }
    _debts[index] = next;
    _notifyDurable();
    return true;
  }

  Iterable<LedgerAccount> repaymentAccounts(Debt debt) => paymentAccountsFor(
    debt.workspaceId,
    paying: debt.kind == DebtKind.borrowed,
  );

  bool repayDebt(
    Debt debt,
    int amountPaise, {
    String? accountId,
    DateTime? paidOn,
  }) {
    final now = DateTime.now();
    final selected = paidOn ?? now;
    final day = DateTime(selected.year, selected.month, selected.day);
    if (day.isAfter(now)) return false;
    if (amountPaise <= 0) return false;
    final idx = _debts.indexWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    if (idx < 0 || !identical(_debts[idx], debt) || debt.isClosed) return false;
    if (amountPaise > debt.remainingPaise) return false;
    final acct = accountId == null
        ? null
        : repaymentAccounts(debt).where((a) => a.id == accountId).firstOrNull;
    if (accountId != null && acct == null) return false;
    final applied = amountPaise;
    final nextRepaid = debt.repaidPaise + applied;
    final done = nextRepaid >= debt.amountPaise;
    _debts[idx] = debt.copyWith(
      repaidPaise: nextRepaid,
      status: done ? DebtStatus.repaid : DebtStatus.active,
      closedDate: done ? day : null,
    );
    if (acct != null) {
      final isLent = debt.kind == DebtKind.lent;
      addTransaction(
        LedgerTransaction(
          id: 'debt-repay-${debt.id}-${DateTime.now().microsecondsSinceEpoch}',
          workspaceId: debt.workspaceId,
          title: isLent
              ? 'Repaid by ${debt.person}'
              : 'Repaid to ${debt.person}',
          date: day,
          kind: isLent ? TransactionKind.repayment : TransactionKind.transfer,
          category: 'Debt repayment',
          accountLabel: acct.name,
          status: RecordStatus.verified,
          settlesDebtId: isLent ? debt.id : null,
          postings: [
            Posting(acct.id, isLent ? applied : -applied),
            Posting('equity', isLent ? -applied : applied),
          ],
        ),
        categoryChosen: true,
      );
      return true;
    }
    _notifyDurable();
    return true;
  }

  void forgiveDebt(Debt debt) {
    final idx = _debts.indexWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    if (idx < 0 || debt.isClosed) return;
    _debts[idx] = debt.copyWith(
      status: DebtStatus.forgiven,
      closedDate: DateTime.now(),
    );
    _notifyDurable();
  }

  /// Moves a repaid or forgiven debt back to the active list.
  void reopenDebt(Debt debt) {
    final idx = _debts.indexWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    if (idx < 0 || !debt.isClosed) return;
    _debts[idx] = Debt(
      id: debt.id,
      workspaceId: debt.workspaceId,
      kind: debt.kind,
      person: debt.person,
      amountPaise: debt.amountPaise,
      repaidPaise: debt.repaidPaise,
      date: debt.date,
      dueDate: debt.dueDate,
      note: debt.note,
      accountId: debt.accountId,
    );
    _notifyDurable();
  }

  /// Records that belong to a debt: the record it was made from (or the
  /// one posted when it was added) and every repayment posted against it.
  List<LedgerTransaction> recordsForDebt(Debt debt) {
    final source = debt.id.startsWith('rec-') ? debt.id.substring(4) : null;
    return _repo.transactionsFor(debt.workspaceId).where((t) {
      return t.id == 'debt-${debt.id}' ||
          t.id == source ||
          t.settlesDebtId == debt.id ||
          _repaymentDebtId(t) == debt.id;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  /// The debt that was added together with [record], if it is still kept.
  Debt? debtMadeWith(LedgerTransaction record) => _debts
      .where(
        (d) =>
            d.workspaceId == record.workspaceId &&
            (d.id == 'rec-${record.id}' || record.id == 'debt-${d.id}'),
      )
      .firstOrNull;

  /// The debt [record] paid back, when it is one of its repayments.
  Debt? debtRepaidBy(LedgerTransaction record) {
    final id = record.settlesDebtId ?? _repaymentDebtId(record);
    return id == null
        ? null
        : _debts
              .where((d) => d.id == id && d.workspaceId == record.workspaceId)
              .firstOrNull;
  }

  void deleteDebt(Debt debt) {
    _debts.removeWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    _notifyDurable();
  }

  /// Whether [debt] is open with at least [amountPaise] left to pay. A record
  /// that pays more could not be taken back out of the debt later.
  bool canRepay(Debt debt, int amountPaise) =>
      !debt.isClosed && amountPaise <= debt.remainingPaise;

  /// The part of a debt marked as repaid that no record accounts for.
  int _repaidWithoutRecord(Debt debt) => _repo
      .transactionsFor(debt.workspaceId)
      .where((t) => (t.settlesDebtId ?? _repaymentDebtId(t)) == debt.id)
      .fold(debt.repaidPaise, (left, t) => left - t.amountPaise);

  /// Open `DebtKind.lent` rows that an inflow of [amountPaise] could pay back
  /// (with optional [title] person hint).
  List<Debt> lentDebtCandidatesForInflow(
    int amountPaise, {
    String? title,
    String space = 'me',
  }) => [
    for (final debt in _lentDebtsLike(amountPaise, title: title, space: space))
      if (canRepay(debt, amountPaise)) debt,
  ];

  List<Debt> _lentDebtsLike(
    int amountPaise, {
    String? title,
    required String space,
  }) {
    if (amountPaise <= 0) return const [];
    final lowerTitle = (title ?? '').trim().toLowerCase();
    final result = <Debt>[];
    for (final debt in _debts) {
      if (debt.workspaceId != space || debt.kind != DebtKind.lent) continue;
      final person = debt.person.trim().toLowerCase();
      final nameMatch =
          person.isNotEmpty &&
          lowerTitle.isNotEmpty &&
          lowerTitle.contains(person) &&
          debt.amountPaise >= amountPaise;
      final exactOpen = !debt.isClosed && debt.remainingPaise == amountPaise;
      if (nameMatch || exactOpen) result.add(debt);
    }
    result.sort((a, b) {
      final aExact = !a.isClosed && a.remainingPaise == amountPaise ? 0 : 1;
      final bExact = !b.isClosed && b.remainingPaise == amountPaise ? 0 : 1;
      return aExact != bExact
          ? aExact.compareTo(bExact)
          : b.date.compareTo(a.date);
    });
    return result;
  }

  /// Returns lent debts likely matching a legacy ambiguous transfer or income
  /// transaction that is pending review.
  List<Debt> lentDebtCandidatesForTransaction(LedgerTransaction tx) {
    if (tx.kind != TransactionKind.income &&
        !(tx.kind == TransactionKind.transfer &&
            tx.id.startsWith('debt-repay-'))) {
      return const [];
    }
    return [
      for (final debt in _lentDebtsLike(
        tx.amountPaise,
        title: '${tx.title} ${tx.payeeName}',
        space: tx.workspaceId,
      ))
        // A closed debt can already count this record.
        if (canRepay(debt, tx.amountPaise) ||
            debt.isClosed && _repaidWithoutRecord(debt) >= tx.amountPaise)
          debt,
    ];
  }

  /// Migration 3 (idempotent): converts deterministic `debt-repay-<debtId>-*`
  /// repayments on `DebtKind.lent` from `Transfer` to `Repayment` with
  /// `settlesDebtId`, leaves `DebtKind.borrowed` as `Transfer`, and marks
  /// ambiguous legacy `debt-repay-<ts>` / matching unlinked `Income` rows as
  /// `RecordStatus.needsReview` without deleting or rewriting amounts.
  bool migrateLegacyDebtRepayments() {
    if (debtRepaymentsMigratedV1) return false;
    debtRepaymentsMigratedV1 = true;
    var converted = 0;
    var needsReviewCount = 0;

    for (final space in const ['me', 'together']) {
      final snapshot = _repo.transactionsFor(space).toList();
      for (final tx in snapshot) {
        if (tx.kind == TransactionKind.transfer) {
          final debtId = _repaymentDebtId(tx);
          if (debtId != null) {
            final debt = _debts
                .where((d) => d.id == debtId && d.workspaceId == space)
                .firstOrNull;
            if (debt != null && debt.kind == DebtKind.lent) {
              _repo.removeTransaction(space, tx.id);
              _repo.addTransaction(
                tx.revised(
                  kind: TransactionKind.repayment,
                  settlesDebtId: debt.id,
                ),
              );
              converted++;
            }
          } else if (tx.id.startsWith('debt-repay-') &&
              tx.status != RecordStatus.needsReview) {
            _repo.removeTransaction(space, tx.id);
            _repo.addTransaction(tx.revised(status: RecordStatus.needsReview));
            needsReviewCount++;
          }
        } else if (tx.kind == TransactionKind.income &&
            tx.status != RecordStatus.needsReview &&
            lentDebtCandidatesForTransaction(tx).isNotEmpty) {
          _repo.removeTransaction(space, tx.id);
          _repo.addTransaction(tx.revised(status: RecordStatus.needsReview));
          needsReviewCount++;
        }
      }
    }

    if (converted > 0 || needsReviewCount > 0) {
      debtRepaymentMigrationNotice = (
        converted: converted,
        needsReview: needsReviewCount,
        dismissed: false,
      );
    }
    return true;
  }

  /// Resolves a flagged `Income` or legacy ambiguous `debt-repay-*` row as a
  /// `TransactionKind.repayment` linked to [debt].
  bool resolveTransactionAsDebtRepayment(
    LedgerTransaction tx,
    Debt debt, {
    bool? updateDebtProgress,
  }) {
    if (debt.kind != DebtKind.lent ||
        tx.workspaceId != debt.workspaceId ||
        !_repo.transactionsFor(tx.workspaceId).contains(tx) ||
        (tx.kind != TransactionKind.income &&
            tx.kind != TransactionKind.transfer)) {
      return false;
    }
    final shouldAdvanceDebt =
        !debt.isClosed &&
        (updateDebtProgress ?? (tx.kind == TransactionKind.income));
    if (shouldAdvanceDebt && !canRepay(debt, tx.amountPaise)) return false;
    final assetPosting = tx.postings
        .where((p) => p.accountId != 'income' && p.accountId != 'equity')
        .firstOrNull;
    if (assetPosting == null || assetPosting.amountPaise <= 0) return false;
    final replacement = tx.revised(
      kind: TransactionKind.repayment,
      category: 'Debt repayment',
      status: RecordStatus.verified,
      settlesDebtId: debt.id,
      postings: [
        Posting(assetPosting.accountId, tx.amountPaise),
        Posting('equity', -tx.amountPaise),
      ],
    );
    revise(tx, replacement);
    if (shouldAdvanceDebt) {
      applyDebtRepaymentProgress(
        debt.id,
        tx.amountPaise,
        space: debt.workspaceId,
        date: tx.date,
      );
    }
    return true;
  }

  bool applyDebtRepaymentProgress(
    String debtId,
    int amountPaise, {
    String space = 'me',
    DateTime? date,
  }) {
    if (amountPaise <= 0) return false;
    final idx = _debts.indexWhere(
      (d) => d.id == debtId && d.workspaceId == space,
    );
    if (idx < 0 || !canRepay(_debts[idx], amountPaise)) return false;
    final debt = _debts[idx];
    final nextRepaid = debt.repaidPaise + amountPaise;
    final done = nextRepaid >= debt.amountPaise;
    _debts[idx] = debt.copyWith(
      repaidPaise: nextRepaid,
      status: done ? DebtStatus.repaid : DebtStatus.active,
      closedDate: done ? (date ?? DateTime.now()) : null,
    );
    _notifyDurable();
    return true;
  }

  void dismissDebtMigrationNotice() {
    final current = debtRepaymentMigrationNotice;
    if (current == null || current.dismissed) return;
    debtRepaymentMigrationNotice = (
      converted: current.converted,
      needsReview: current.needsReview,
      dismissed: true,
    );
    _notifyDurable();
  }
}
