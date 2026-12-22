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
        );
        return;
      }
    }
    _notifyDurable();
  }

  Iterable<LedgerAccount> repaymentAccounts(Debt debt) =>
      activeAccountsFor(debt.workspaceId).where(
        (account) =>
            account.kind == AccountKind.asset && !account.isInvestmentAccount ||
            debt.kind == DebtKind.borrowed &&
                account.icon == 'card' &&
                account.kind == AccountKind.liability,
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
          kind: TransactionKind.transfer,
          category: 'Debt repayment',
          accountLabel: acct.name,
          status: RecordStatus.verified,
          postings: [
            Posting(acct.id, isLent ? applied : -applied),
            Posting('equity', isLent ? -applied : applied),
          ],
        ),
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
          _repaymentDebtId(t) == debt.id;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  void deleteDebt(Debt debt) {
    _debts.removeWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    _notifyDurable();
  }
}
